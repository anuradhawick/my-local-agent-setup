#!/usr/bin/env python3
"""Sync Pi JSONL sessions into ECC Control Pane's SQLite DB and run the web UI."""

import argparse
import glob
import json
import os
import signal
import sqlite3
import subprocess
import sys
import threading
import time
from datetime import datetime, timezone
from pathlib import Path

REPO_DIR = Path(__file__).resolve().parent.parent
SESSIONS_DIR = REPO_DIR / "data" / "pi-sessions"
DEFAULT_DB = REPO_DIR / "data" / "ecc2.db"
CONTROL_PANE_BIN = REPO_DIR / "node_modules" / ".bin" / "ecc-control-pane"

SCHEMA_SQL = """
CREATE TABLE IF NOT EXISTS sessions (
    id TEXT PRIMARY KEY,
    task TEXT,
    project TEXT,
    task_group TEXT,
    agent_type TEXT,
    harness TEXT,
    detected_harnesses_json TEXT,
    working_dir TEXT,
    state TEXT,
    pid INTEGER,
    worktree_path TEXT,
    worktree_branch TEXT,
    worktree_base TEXT,
    input_tokens INTEGER,
    output_tokens INTEGER,
    tokens_used INTEGER,
    tool_calls INTEGER,
    files_changed INTEGER,
    duration_secs REAL,
    cost_usd REAL,
    created_at TEXT,
    updated_at TEXT,
    last_heartbeat_at TEXT
);
"""


def parse_iso(ts: str | None) -> float | None:
    if not ts:
        return None
    try:
        return datetime.fromisoformat(ts.replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None


def extract_text(content) -> str:
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        parts = []
        for item in content:
            if isinstance(item, dict) and item.get("type") == "text":
                parts.append(str(item.get("text", "")))
        return " ".join(parts)
    return ""


def pi_process_active() -> bool:
    try:
        res = subprocess.run(
            ["pgrep", "-f", "pi-coding-agent/dist/bundle/cli.js"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        return res.returncode == 0
    except OSError:
        return False


def parse_pi_session(path: Path, any_pi_running: bool) -> dict | None:
    session_id = path.stem
    cwd = "."
    model = "ollama"
    task = ""
    created_at = ""
    updated_at = ""
    input_tokens = 0
    output_tokens = 0
    tokens_used = 0
    tool_calls = 0
    edited_files: set[str] = set()

    try:
        with path.open("r", encoding="utf-8", errors="replace") as fh:
            for raw in fh:
                raw = raw.strip()
                if not raw:
                    continue
                try:
                    entry = json.loads(raw)
                except json.JSONDecodeError:
                    continue

                ts = entry.get("timestamp")
                if ts:
                    if not created_at:
                        created_at = ts
                    updated_at = ts

                etype = entry.get("type")
                if etype == "session":
                    session_id = str(entry.get("id") or session_id)
                    cwd = str(entry.get("cwd") or cwd)
                elif etype == "model_change":
                    model = str(entry.get("modelId") or model)
                elif etype == "message":
                    msg = entry.get("message") or {}
                    role = msg.get("role")
                    if role == "user" and not task:
                        text = " ".join(extract_text(msg.get("content")).split())
                        if text:
                            task = text[:140]
                    elif role == "assistant":
                        usage = msg.get("usage") or {}
                        input_tokens += int(usage.get("input") or 0) + int(usage.get("cacheRead") or 0)
                        output_tokens += int(usage.get("output") or 0)
                        tokens_used += int(usage.get("totalTokens") or 0)
                        for block in msg.get("content") or []:
                            if isinstance(block, dict) and block.get("type") == "toolCall":
                                tool_calls += 1
                                name = str(block.get("name") or "")
                                args = block.get("arguments") or {}
                                if name in ("edit", "write") and isinstance(args, dict):
                                    fpath = args.get("path")
                                    if fpath:
                                        edited_files.add(str(fpath))
    except OSError:
        return None

    mtime = path.stat().st_mtime
    age_secs = max(0.0, time.time() - mtime)
    if any_pi_running and age_secs < 90:
        state = "running"
    elif any_pi_running and age_secs < 600:
        state = "idle"
    else:
        state = "completed"

    t0 = parse_iso(created_at)
    t1 = parse_iso(updated_at)
    duration = round(max(0.0, (t1 - t0) if (t0 is not None and t1 is not None) else 0.0), 1)
    now_iso = datetime.now(timezone.utc).isoformat()
    created_at = created_at or now_iso
    updated_at = updated_at or now_iso
    project = Path(cwd).name if cwd and cwd != "." else "local-agent"

    return {
        "id": session_id,
        "task": task or "(interactive session)",
        "project": project,
        "task_group": "pi",
        "agent_type": model,
        "harness": "pi",
        "detected_harnesses_json": json.dumps(["pi"]),
        "working_dir": cwd,
        "state": state,
        "pid": None,
        "worktree_path": None,
        "worktree_branch": None,
        "worktree_base": None,
        "input_tokens": input_tokens,
        "output_tokens": output_tokens,
        "tokens_used": tokens_used,
        "tool_calls": tool_calls,
        "files_changed": len(edited_files),
        "duration_secs": duration,
        "cost_usd": 0.0,
        "created_at": created_at,
        "updated_at": updated_at,
        "last_heartbeat_at": updated_at,
    }


def sync_once(db_path: Path, sessions_dir: Path) -> int:
    db_path.parent.mkdir(parents=True, exist_ok=True)
    sessions_dir.mkdir(parents=True, exist_ok=True)

    any_pi = pi_process_active()
    files = sorted(Path(p) for p in glob.glob(str(sessions_dir / "*.jsonl")))
    rows = []
    for f in files:
        rec = parse_pi_session(f, any_pi)
        if rec:
            rows.append(rec)

    conn = sqlite3.connect(str(db_path))
    try:
        conn.execute(SCHEMA_SQL)
        cols = list(rows[0].keys()) if rows else []
        if rows:
            placeholders = ", ".join(["?"] * len(cols))
            col_list = ", ".join(cols)
            conn.executemany(
                f"INSERT OR REPLACE INTO sessions ({col_list}) VALUES ({placeholders})",
                [[r[c] for c in cols] for r in rows],
            )
        conn.commit()
    finally:
        conn.close()
    return len(rows)


def main() -> int:
    parser = argparse.ArgumentParser(description="Sync Pi sessions and launch ECC Control Pane")
    parser.add_argument("--db", default=str(DEFAULT_DB), help="SQLite DB path for ECC Control Pane")
    parser.add_argument("--port", type=int, default=8765, help="Port for ECC Control Pane")
    parser.add_argument("--host", default="127.0.0.1", help="Bind host")
    parser.add_argument("--interval", type=float, default=2.0, help="Sync interval in seconds")
    parser.add_argument("--once", action="store_true", help="Sync once and exit (do not start web server)")
    parser.add_argument("--no-open", action="store_true", help="Do not open browser automatically")
    args = parser.parse_args()

    db_path = Path(args.db).expanduser().resolve()
    count = sync_once(db_path, SESSIONS_DIR)
    print(f"[monitor] synced {count} Pi session(s) -> {db_path}", flush=True)
    if args.once:
        return 0

    stop_event = threading.Event()

    def sync_loop():
        while not stop_event.wait(args.interval):
            try:
                sync_once(db_path, SESSIONS_DIR)
            except Exception as exc:
                print(f"[monitor] sync warning: {exc}", file=sys.stderr, flush=True)

    thread = threading.Thread(target=sync_loop, daemon=True)
    thread.start()

    cmd = [
        str(CONTROL_PANE_BIN),
        "--host",
        args.host,
        "--port",
        str(args.port),
        "--db",
        str(db_path),
        "--read-only",
    ]
    if args.no_open:
        cmd.append("--no-open")

    proc = subprocess.Popen(cmd, cwd=str(REPO_DIR))

    def handle_sig(signum, _frame):
        stop_event.set()
        proc.terminate()

    signal.signal(signal.SIGINT, handle_sig)
    signal.signal(signal.SIGTERM, handle_sig)

    try:
        return proc.wait()
    finally:
        stop_event.set()


if __name__ == "__main__":
    raise SystemExit(main())
