# Local Coding Agent Guidelines (ECC + CodeGraph + MCP)

You are running on a local coding model with a 256K context window. Keep context lean and edits verifiable:

1. **Navigate with CodeGraph first**: Before opening large files or running broad greps, use `codegraph_explore` (from the `codegraph` MCP server) to locate symbols, callers, callees, and impact graphs. Read only the relevant slices.
2. **Verify current APIs & browse via MCP**: Do not guess library APIs or recent syntax. Use `tool_search` to load `context7` (library docs), `deepwiki` (GitHub repos), `web-search` (DuckDuckGo), `fetch` (live URLs as markdown), `browser` (headless Chrome via Playwright for web pages and UI QA), or `computer-use` (native Linux desktop control via AT-SPI2 trees, screenshots, window targeting, and input — prefer `browser` for web pages).
3. **ECC Engineering Discipline**:
   - State a brief, concrete plan before multi-file edits.
   - Make minimal, focused diffs; avoid unrelated refactors.
   - Run tests, linters, or targeted verification commands after edits.
   - Check edge cases, error handling, and security (no hardcoded secrets, validate untrusted inputs).
