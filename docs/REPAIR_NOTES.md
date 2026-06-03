# Repair Notes

[English](./REPAIR_NOTES.md) | [简体中文](./REPAIR_NOTES.zh-CN.md)

This note records the actual repair that fixed the Windows Codex update issue on 2026-06-04.

## Symptom

After a Codex/Codex++ update, Settings showed:

- Browser: plugin unavailable
- Computer Use: plugin unavailable

`codex plugin list` did not provide a fully reliable signal for Computer Use on the current build: it could still show `computer-use@openai-bundled` as `not installed` even when the settings UI and runtime were usable.

## Actual Root Cause

The global `~/.codex/config.toml` lost the `[mcp_servers.node_repl]` block after an update/config rewrite.

Browser and Computer Use both depend on the Node REPL runtime:

- Browser loads `scripts/browser-client.mjs`
- Chrome loads `scripts/browser-client.mjs`
- Computer Use loads `scripts/computer-use-client.mjs`
- These clients need trusted SHA256 hashes
- Browser backends need `BROWSER_USE_AVAILABLE_BACKENDS = "chrome,iab"`

There was also a partial bundled-plugin cache:

```text
~\.codex\plugins\cache\openai-bundled\plugin-install-*
~\.codex\plugins\cache\openai-bundled\chrome\<version>
```

The Chrome version directory had been missing `.codex-plugin\plugin.json` before repair.

## Actual Fix

1. Back up `~\.codex\config.toml`.
2. Move stale `plugin-install-*` directories to backup.
3. Repair incomplete Chrome cache by copying the complete `latest` contents back into the version directory.
4. Restore `[mcp_servers.node_repl]` in `config.toml`.
5. Recompute SHA256 hashes for current plugin clients:
   - Browser `browser-client.mjs`
   - Chrome `browser-client.mjs`
   - Computer Use `computer-use-client.mjs`
6. Resolve clients from either `~\.codex\plugins\cache` or the bundled marketplace source under `~\.codex\.tmp\bundled-marketplaces`.
7. Ensure built-in plugin enable blocks are present in `config.toml`:
   - `browser@openai-bundled`
   - `chrome@openai-bundled`
   - `computer-use@openai-bundled`
8. Reinstall or re-register missing curated plugins when possible:
   - `github@openai-curated`
   - `notion@openai-curated`
9. Restart Codex/Codex++.

## Validation

```powershell
codex doctor
codex plugin list
```

Expected:

- `codex doctor` shows at least `MCP servers 2`
- `codex doctor` reports config parse ok
- `browser@openai-bundled` is `installed, enabled`
- `chrome@openai-bundled` is `installed, enabled`
- Browser and Computer Use settings/runtime are usable

Runtime validation used during the real fix:

- Browser runtime successfully listed `Chrome` and `Codex In-app Browser`.
- Computer Use runtime successfully returned Windows apps from `sky.list_apps()`.

## Decision Rule

For this class of failure, use runtime repair first. Escalate to heavier MSIX/ASAR/Fast Mode patching only if:

- `node_repl` is present and correct,
- plugin clients resolve,
- hashes are current,
- Codex was fully restarted,
- and the settings/runtime still reports the plugin as unavailable.
