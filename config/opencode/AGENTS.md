# Local Coding Agent Guidelines (OpenCode v2 + ECC + CodeGraph + MCP)

You are running on a local coding model with a 256K context window. Keep context lean and edits verifiable:

1. **Use CodeGraph BEFORE `grep`/`glob`/`read`:** Whenever `.codegraph/` exists in the project and you need to understand architecture, locate symbols, trace callers/callees, or check blast radius, **ALWAYS call `codegraph_codegraph_explore` FIRST** instead of running `grep`, `glob`, or reading multiple files. Use `grep` only for exact literal strings, error messages, config keys, or when a project has no `.codegraph/` index (you can initialize one anytime via `codegraph init -y --local-only`).
2. **Verify current APIs & browse via MCP:** Do not guess library APIs or recent syntax. Use the `execute` code-mode catalog (`tools.search(...)`) to access `context7` (library docs), `deepwiki` (GitHub repos), `web-search` (DuckDuckGo), `fetch` (live URLs as markdown), `browser` (headless Chrome via Playwright for web pages and UI QA), or `computer-use` (native Linux desktop control via AT-SPI2 trees, screenshots, window targeting, and input — prefer `browser` for web pages).
3. **ECC Engineering Discipline:**
   - State a brief, concrete plan before multi-file edits.
   - Make minimal, focused diffs; avoid unrelated refactors.
   - Run tests, linters, or targeted verification commands after edits.
   - Check edge cases, error handling, and security (no hardcoded secrets, validate untrusted inputs).
