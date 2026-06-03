# Codex Windows Computer Use Repair

[English](./README.md) | [简体中文](./README.zh-CN.md)

这是一个面向 Windows 上 Codex Desktop 真实更新故障的轻量修复方案，适用于 Browser、Chrome 或 Computer Use 在应用更新后变成不可用的情况。

这个项目刻意保持收敛。它不做 MSIX 补丁、不修改 ASAR、不改 WindowsApps，也不启用 Fast Mode。这次已经验证的根因是更新后运行时/配置状态丢失，尤其是 `node_repl` MCP 配置被删掉。

## 适用症状

当 Codex Desktop on Windows 出现以下任一现象时使用：

- 设置 > Browser 显示 `plugin unavailable`
- 设置 > Computer Use 显示 `plugin unavailable`
- Codex 更新后 Browser/Chrome 控制能力消失
- `codex doctor` 只显示一个 MCP server，或者没有 `node_repl` server
- `~\.codex\config.toml` 里不再包含 `[mcp_servers.node_repl]`

## 已验证的实际根因

在这次修好的机器上，Codex/Codex++ 更新重写了全局配置，并删除了 `node_repl` MCP 配置块。

Browser 和 Computer Use 都依赖 Node REPL 运行时：

- Browser/Chrome 会加载 `scripts/browser-client.mjs`
- Computer Use 会加载 `scripts/computer-use-client.mjs`
- 运行时需要可信客户端 SHA256 哈希
- Browser 后端还需要 `BROWSER_USE_AVAILABLE_BACKENDS = "chrome,iab"`

同时，`~\.codex\plugins\cache\openai-bundled` 下还存在陈旧的 bundled 插件缓存，包括 `plugin-install-*` 目录和一个不完整的 Chrome 版本目录。

## 快速开始

在 PowerShell 中运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\repair-codex-windows-runtime.ps1
```

仅做干跑验证：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\repair-codex-windows-runtime.ps1 -VerifyOnly
```

修复后必须完整重启 Codex/Codex++，因为设置页会缓存能力状态。

## 脚本会修什么

- 备份 `~\.codex\config.toml`
- 用当前本机 Codex 运行时二进制恢复 `[mcp_servers.node_repl]`
- 重新计算以下客户端文件的可信 SHA256：
  - `browser/scripts/browser-client.mjs`
  - `chrome/scripts/browser-client.mjs`
  - `computer-use/scripts/computer-use-client.mjs`
- 从已安装缓存或当前 marketplace 源解析插件客户端
- 确保 `config.toml` 中启用了：
  - `browser@openai-bundled`
  - `chrome@openai-bundled`
  - `computer-use@openai-bundled`
- 确保 `BROWSER_USE_AVAILABLE_BACKENDS = "chrome,iab"`
- 将 bundled 插件缓存中的陈旧 `plugin-install-*` 目录移走
- 在可能的情况下，用 `latest` 修复一个不完整的 Chrome 缓存版本目录
- 尝试重新注册 `github@openai-curated` 和 `notion@openai-curated`，但如果 `plugin add` 因缓存权限失败，不会让主修复流程失败

## 验证

```powershell
codex doctor
codex plugin list
```

预期结果：

- `codex doctor` 报告 config parse ok
- `codex doctor` 报告 `MCP servers 2` 或更多
- `browser@openai-bundled` 和 `chrome@openai-bundled` 为 installed/enabled
- 重启后 Browser 与 Computer Use 的设置页/运行时恢复可用

一个需要特别注意的细节是：在当前 Windows 构建上，即使 Computer Use 的设置页和运行时已经可用，`codex plugin list` 仍可能把 `computer-use@openai-bundled` 显示为 `not installed`。这时应以实际设置页/运行时是否可用作为最终判定。

详细修复记录见 [docs/REPAIR_NOTES.zh-CN.md](./docs/REPAIR_NOTES.zh-CN.md)，英文版见 [docs/REPAIR_NOTES.md](./docs/REPAIR_NOTES.md)。

## 什么时候不该用它

只有在有独立证据表明是 Desktop gate 或安装包补丁问题时，才应该改用更重的补丁流程，例如：

- Fast Mode 或 `service_tier=priority` 补丁丢失
- 已知 MSIX/ASAR 补丁被更新覆盖
- Computer Use 被组织或地区 gate 拦住
- 需要恢复中文 UI/i18n
- Goal 或 Desktop UI gate 消失

对于更新后 Browser/Computer Use 显示 `plugin unavailable` 这一类问题，先跑这个运行时修复。

## 仓库结构

```text
.
|-- agents/
|   `-- openai.yaml
|-- docs/
|   |-- REPAIR_NOTES.md
|   `-- REPAIR_NOTES.zh-CN.md
|-- scripts/
|   `-- repair-codex-windows-runtime.ps1
|-- SKILL.md
|-- README.md
`-- README.zh-CN.md
```

## License

MIT
