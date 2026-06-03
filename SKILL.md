---
name: codex-windows-computeruse-repair
description: Repair the actual Windows Codex Desktop update failure where Browser or Computer Use shows "plugin unavailable" after an update because node_repl MCP config disappeared, bundled plugin cache is incomplete, or enabled plugins need to be re-registered. Use for Browser, Chrome, Computer Use, node_repl, openai-bundled, openai-primary-runtime, github/notion plugin state, and post-update Codex runtime checks on Windows.
---

# Codex Windows Computer Use Repair

Use this skill when Codex Desktop on Windows was updated and the settings pages show:

- Browser / in-app browser plugin unavailable
- Computer Use plugin unavailable
- Chrome or Browser tools missing even though `codex plugin list` says installed
- `github@openai-curated` or `notion@openai-curated` disappeared after an update

This skill is based on the verified 2026-06-04 repair on a Windows Codex Desktop machine. The root cause was not MSIX patch loss. The actual fix was restoring the `node_repl` MCP runtime config and cleaning a partial bundled-plugin cache.

## Scope

Do this lightweight runtime repair first. Do not run MSIX repack, ASAR patching, Fast Mode patching, or WindowsApps edits for this symptom unless this workflow fails and there is independent evidence of a Desktop gate problem.

## Workflow

1. Verify plugin and config state:

```powershell
codex plugin list
codex doctor
Get-Content $env:USERPROFILE\.codex\config.toml
```

2. Check for the specific failure:

- Settings UI says Browser or Computer Use plugin unavailable.
- `codex doctor` shows only one MCP server, or `config.toml` is missing `[mcp_servers.node_repl]`.

3. Run the bundled repair script:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.codex\skills\codex-windows-computeruse-repair\scripts\repair-codex-windows-runtime.ps1"
```

4. Restart all Codex/Codex++ processes after repair. The settings page caches capability state and may not update until restart.

## What The Script Repairs

- Backs up `~\.codex\config.toml`.
- Restores `[mcp_servers.node_repl]` using current local Codex runtime binaries.
- Computes and writes trusted SHA256 hashes for:
  - `browser/scripts/browser-client.mjs`
  - `chrome/scripts/browser-client.mjs`
  - `computer-use/scripts/computer-use-client.mjs`
- Resolves plugin clients from either installed cache or the current bundled marketplace source because recent Codex updates may use the marketplace source directly.
- Ensures these built-in plugin blocks are enabled in `config.toml`:
  - `browser@openai-bundled`
  - `chrome@openai-bundled`
  - `computer-use@openai-bundled`
- Ensures `BROWSER_USE_AVAILABLE_BACKENDS = "chrome,iab"`.
- Moves stale `plugin-install-*` directories out of `~\.codex\plugins\cache\openai-bundled`.
- Repairs incomplete `chrome@openai-bundled` cache when the version directory is missing `.codex-plugin\plugin.json` but `latest` is complete.
- Re-registers `github@openai-curated` and `notion@openai-curated` by default if the marketplace is available. Plugin-add failures are logged but do not fail the runtime repair.

## Validation

After the script and restart:

```powershell
codex doctor
codex plugin list
```

Expected:

- `codex doctor` shows `MCP servers 2` or more.
- `browser@openai-bundled` and `chrome@openai-bundled` are `installed, enabled`.
- `computer-use@openai-bundled` has a resolvable runtime client and the Settings UI no longer says Computer Use plugin unavailable. On current Windows builds, `codex plugin list` can still show `computer-use@openai-bundled` as `not installed` while the Computer Use settings/runtime are usable.
- `github@openai-curated` and `notion@openai-curated` are installed/enabled if requested.

If available in the current session, verify Browser and Computer Use runtime through Node REPL. Treat `nodeRepl.nativePipe === false` after restart as a host/session-level blocker.
