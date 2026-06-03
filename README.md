# Codex Windows Computer Use Repair

[English](./README.md) | [简体中文](./README.zh-CN.md)

Lightweight repair workflow for a real Codex Desktop on Windows update failure where Browser, Chrome, or Computer Use becomes unavailable after an app update.

This project is intentionally narrow. It does not patch MSIX packages, edit ASAR files, modify WindowsApps, or enable Fast Mode. The verified failure fixed here was caused by runtime/config state loss after update, especially a missing `node_repl` MCP configuration.

For the Chinese version of this guide, see [README.zh-CN.md](./README.zh-CN.md).

## Symptoms

Use this when Codex Desktop on Windows shows one or more of:

- Settings > Browser: `plugin unavailable`
- Settings > Computer Use: `plugin unavailable`
- Browser/Chrome controls disappear after a Codex update
- `codex doctor` shows only one MCP server or no `node_repl` server
- `~\.codex\config.toml` no longer contains `[mcp_servers.node_repl]`

## Actual Root Cause Observed

On the repaired machine, a Codex/Codex++ update rewrote the global config and removed the `node_repl` MCP block.

Browser and Computer Use both depend on the Node REPL runtime:

- Browser/Chrome load `scripts/browser-client.mjs`
- Computer Use loads `scripts/computer-use-client.mjs`
- The runtime needs trusted client SHA256 hashes
- Browser backends need `BROWSER_USE_AVAILABLE_BACKENDS = "chrome,iab"`

There was also stale bundled plugin cache state under `~\.codex\plugins\cache\openai-bundled`, including `plugin-install-*` directories and an incomplete Chrome version directory.

## Quick Start

Run from PowerShell:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\repair-codex-windows-runtime.ps1
```

Dry-run verification:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\repair-codex-windows-runtime.ps1 -VerifyOnly
```

After repair, fully restart Codex/Codex++ so the settings UI reloads capability state.

## What The Script Repairs

- Backs up `~\.codex\config.toml`
- Restores `[mcp_servers.node_repl]` using current local Codex runtime binaries
- Computes trusted SHA256 hashes for:
  - `browser/scripts/browser-client.mjs`
  - `chrome/scripts/browser-client.mjs`
  - `computer-use/scripts/computer-use-client.mjs`
- Resolves plugin clients from installed cache or current marketplace source
- Ensures `browser@openai-bundled`, `chrome@openai-bundled`, and `computer-use@openai-bundled` are enabled in `config.toml`
- Ensures `BROWSER_USE_AVAILABLE_BACKENDS = "chrome,iab"`
- Moves stale `plugin-install-*` directories out of bundled plugin cache
- Repairs an incomplete Chrome cache version from `latest` when possible
- Attempts to re-register `github@openai-curated` and `notion@openai-curated`, but does not fail the main runtime repair if plugin add hits cache permission errors

## Validation

```powershell
codex doctor
codex plugin list
```

Expected:

- `codex doctor` reports config parse ok
- `codex doctor` reports `MCP servers 2` or more
- `browser@openai-bundled` and `chrome@openai-bundled` are installed/enabled
- Browser and Computer Use settings/runtime are usable after restart

Important nuance: on current Windows builds, `codex plugin list` can still show `computer-use@openai-bundled` as `not installed` while the Computer Use runtime and settings UI are usable. Treat actual settings/runtime usability as the deciding signal.

Detailed repair notes are available in [docs/REPAIR_NOTES.md](./docs/REPAIR_NOTES.md) and [docs/REPAIR_NOTES.zh-CN.md](./docs/REPAIR_NOTES.zh-CN.md).

## When Not To Use This

Use a heavier patch workflow only when there is independent evidence of a Desktop gate or package patch issue, for example:

- Fast Mode or `service_tier=priority` patch disappeared
- MSIX/ASAR patches are known to have been overwritten
- Computer Use is blocked by organization or region gates
- Chinese UI/i18n restoration is needed
- Goal or Desktop UI gates disappeared

For Browser/Computer Use `plugin unavailable` after update, run this runtime repair first.

## Repository Layout

```text
.
|-- agents/
|   `-- openai.yaml
|-- docs/
|   `-- REPAIR_NOTES.md
|-- scripts/
|   `-- repair-codex-windows-runtime.ps1
|-- SKILL.md
`-- README.md
```

## License

MIT
