# My Local Agent Setup

![My Local Agent Setup](./assets/my-local-agent-setup.png)

Self-contained local agentic AI development setup tuned for **2× RTX 3090 (NVLink, 48 GB VRAM)**.
Everything (configs, launchers, MCP servers, sessions, and models) lives inside this repo. 

This is fully vibe coded and bears no responsibility on any adverse outcome!

## Stack

- **Inference:** Repo-contained [Ollama](https://ollama.com/) (`v0.40.25` under `./data/ollama-bin`, `127.0.0.1:11434`, 256K context, Flash Attention, `q8_0` KV cache)
  - `qwen4:35b-a3b` — default agentic MoE coder + engram + MTP (~37.0 GB disk, 256K context, ~140 tok/s)
  - `qwen3.8:27b` — lightweight dense coding secondary (~17.7 GB disk, 256K context, ~126 tok/s)
- **Agent Harnesses:**
  - [Pi](https://pi.dev/) (`@earendil-works/pi-coding-agent`) — default minimal terminal agent with native `direct`/`deferred` MCP exposure and built-in subagents (`scout`, `planner`, `worker`, `reviewer` + `/implement`, `/scout-and-plan`, `/implement-and-review`)
  - [OpenCode](https://opencode.ai/) (`v2.6.5` repo-local under `./data/opencode-bin`) — TUI & web UI wired to the same local models, ECC, and MCP servers
- **Agent Operating Layer:** [affaan-m/ecc](https://github.com/affaan-m/ecc) (`ecc-universal`, core profile + curated TDD/review/security skills)
- **MCP Servers:**
  - **CodeGraph** ([colbymchenry/codegraph](https://github.com/colbymchenry/codegraph)) — local AST & call-graph index (`direct` in Pi) so moderate-context local LLMs find symbols & callers without reading entire files
  - **Context7** (`@upstash/context7-mcp`) — up-to-date library/framework docs (`deferred` in Pi)
  - **DeepWiki** (`https://mcp.deepwiki.com/mcp`) — live GitHub repo architecture & docs (`deferred` in Pi)
  - **Fetch** (`mcp-fetch-server`) — live web docs & release notes as markdown (`deferred` in Pi)
  - **Web Search** (`duckduckgo-mcp-server`) — zero-key DuckDuckGo web search (`deferred` in Pi)
  - **Browser** (`@playwright/mcp` using system Chrome headless) — JS pages, clicking, screenshots, and local app QA (`deferred` in Pi)
  - **Computer Use** ([agent-sh/computer-use-linux](https://github.com/agent-sh/computer-use-linux), `@agent-sh/computer-use-linux`) — native Linux GNOME Wayland/X11 desktop control with semantic AT-SPI2 accessibility trees, bounded screenshots, window targeting, and mouse/keyboard input (`deferred` in Pi)

## Quick Start

```bash
# 1. Install repo-local tools, ECC core, and verify MCP connections
just setup

# 2. Start repo-contained Ollama and pull both coding models (~55 GB total)
just models

# 3. Index a project with CodeGraph (run once per target repo)
just index /path/to/your-project

# 4. Launch an agent against your project
just pi /path/to/your-project
# or
just opencode /path/to/your-project
```

## Common Commands

Run `just` with no arguments to list all recipes.

| Command | Action |
| :--- | :--- |
| `just start` / `just stop` / `just status` | Manage repo-contained Ollama server (`just logs`, `just upgrade-ollama`, `just upgrade-opencode`) |
| `just pi [dir] [args...]` | Launch Pi with ECC extension (`/ecc-doctor`, hooks, rules, skills) and auto-started Ollama (`Ctrl+P` switches models) |
| `just opencode [dir] [args...]` | Launch OpenCode TUI (auto-starts Ollama) with the same local models, ECC, and MCPs |
| `just web [port] [host]` | Start OpenCode v2 web/API service (default `127.0.0.1:4096`, or pass `0.0.0.0` for LAN), apply `OPENCODE_SERVER_PASSWORD`, and print a pairing link (`just web-password`, `just pair`, `just web-stop`) |
| `just ts-setup` / `just ts-on` / `just pair-ts` | Set up Tailscale SSH + private Tailnet HTTPS (`https://<host>.<tailnet>.ts.net`) for remote phone/laptop access (`just ts-status`, `just ts-off`, `just ts-monitor-on`, `just upgrade-tailscale`) |
| `just index [dir]` | Build/update `.codegraph/` AST index in target repo (`--local-only`, keeps target repo git-clean) |
| `just monitor [port]` | Launch ECC Control Pane web UI (`http://127.0.0.1:8765`) live-synced with `just pi` sessions |
| `just sessions` / `just export-session [file]` | List saved Pi sessions or export one to `data/session-report.html` |
| `just gpu` | Launch live dual-GPU monitor (`nvtop`) |
| `just verify` | Run GPU/NVLink, Ollama, tool-calling, MCP, and CodeGraph checks |
| `just computer-use-setup` / `just computer-use-doctor` | Enable GNOME AT-SPI2 accessibility + Shell window-targeting extension (no sudo) and inspect desktop readiness |
| `just gpu-tuning` | *(Optional, sudo)* Enable persistence mode + 300W cap on both 3090s |
| `just gpu-unlock` | *(Optional, sudo + reboot)* Clone & prepare [Zagitta/gpu-unlock](https://github.com/Zagitta/gpu-unlock) |
| `just strata` | *(Optional, ~120 GB disk)* Clone `q8atnight/strata-dual-3090` for 125B MoE (`Qwen3.8-Flash-Next`) |

## Layout

```text
local-agent/
├── justfile                  # Entrypoint recipes (`just` to list)
├── .env.example              # Model, GPU, context, and optional API key settings
├── rakazo-env.example        # Rakazo local-model overrides for the gitignored rakazo/.env
├── bin/
│   ├── agent-pi              # Repo-contained Pi launcher
│   ├── agent-opencode        # Repo-contained OpenCode launcher
│   └── codegraph             # Repo-local CodeGraph CLI
├── config/
│   ├── pi/                   # Pi models.json, settings.json, mcp.json, AGENTS.md
│   └── opencode/             # OpenCode opencode.json (+ ECC core installed by make setup)
├── scripts/
│   ├── setup.sh              # Idempotent installer
│   ├── ollama.sh             # Repo-contained Ollama daemon (avoids system service conflicts)
│   ├── verify.sh             # End-to-end verification & tool-calling smoke test
│   ├── gpu-tuning.sh         # Optional power cap & persistence mode
│   ├── gpu-unlock.sh         # Optional Zagitta/gpu-unlock helper
│   ├── install-strata.sh     # Optional Strata dual-3090 upgrade helper
│   ├── install-opencode.sh   # Repo-local OpenCode v2 downloader
│   ├── monitor.py            # Pi -> ECC Control Pane bridge
│   └── tailscale.sh          # Private Tailscale HTTPS serve + Tailscale SSH helper
└── data/                     # Gitignored runtime state (Ollama models, logs, Pi sessions)
```

## Remote Access (Tailscale HTTPS + SSH)

Access OpenCode Web and your terminal from anywhere on your private Tailnet (no public internet exposure):

1. Enable **MagicDNS** and **HTTPS Certificates** once in [Tailscale Admin Console → DNS](https://login.tailscale.com/admin/dns).
2. Run one-time setup (installs Tailscale, enables Tailscale SSH, grants user operator permissions):
   ```bash
   just ts-setup
   ```
3. Expose OpenCode over private HTTPS and print a pairing link / QR code:
   ```bash
   just ts-on
   ```
4. From your phone or laptop (connected to Tailscale):
   - **SSH:** `ssh <user>@<hostname>` (no keys to copy) → run `just pair-ts`, `just pi`, `just gpu`, or `just restart`.
   - **Web UI:** open the `https://<host>.<tailnet>.ts.net/auth/connect/...` link (or log in with `opencode` + `OPENCODE_SERVER_PASSWORD`).

## Notes

- **Configuration:** Copy `.env.example` to `.env` (done automatically by `just setup`) to change models, context length, or add an optional `CONTEXT7_API_KEY` for higher docs rate limits.
- **Rakazo local-model tuning:** `rakazo-env.example` is the tracked reference for the overrides merged into the gitignored `rakazo/.env` — notably the 32K output budget and 256K context window that stop thinking models (qwen4:35b-a3b thinks by default) from failing runs with "The model hit its output limit before writing a response." After a fresh rakazo clone, merge that block into `rakazo/.env` and restart (`just rakazo-restart`).
- **Switching to Strata later:** Run `just stop` first so Ollama releases both GPUs before starting Strata.
- **Note on system `ollama.service`:** This repo runs its own user-level Ollama daemon under `./data/ollama/models` so it does not require `sudo` or conflict with the system systemd unit.

## Troubleshooting

- **Rakazo web shows "Could not load" when opening Settings:** Vite's dep-optimizer cache went stale (dep requests 504 with `Outdated Optimize Dep`). Fix from the repo root:
  ```bash
  rm -rf rakazo/apps/web/node_modules/.vite && just rakazo-restart
  ```
  Then hard-refresh the browser tab (`Ctrl+Shift+R`). `just rakazo-update` wipes this cache automatically after every pull, so this only bites after an in-place restart.
