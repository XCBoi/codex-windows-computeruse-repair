# Repair Notes

[English](./REPAIR_NOTES.md) | [简体中文](./REPAIR_NOTES.zh-CN.md)

这份说明记录了 2026-06-04 实际修好 Windows Codex 更新问题的那次修复。

## 现象

Codex/Codex++ 更新后，设置页显示：

- Browser: plugin unavailable
- Computer Use: plugin unavailable

对于当前构建，`codex plugin list` 不是判断 Computer Use 是否可用的绝对依据：即使设置页和运行时已经恢复可用，它仍可能把 `computer-use@openai-bundled` 显示为 `not installed`。

## 实际根因

全局 `~/.codex/config.toml` 在更新/配置重写后丢失了 `[mcp_servers.node_repl]` 配置块。

Browser 和 Computer Use 都依赖 Node REPL 运行时：

- Browser 加载 `scripts/browser-client.mjs`
- Chrome 加载 `scripts/browser-client.mjs`
- Computer Use 加载 `scripts/computer-use-client.mjs`
- 这些客户端都需要可信 SHA256 哈希
- Browser 后端还依赖 `BROWSER_USE_AVAILABLE_BACKENDS = "chrome,iab"`

另外还存在一个不完整的 bundled 插件缓存：

```text
~\.codex\plugins\cache\openai-bundled\plugin-install-*
~\.codex\plugins\cache\openai-bundled\chrome\<version>
```

修复前，Chrome 版本目录缺失 `.codex-plugin\plugin.json`。

## 实际修复内容

1. 备份 `~\.codex\config.toml`。
2. 将陈旧的 `plugin-install-*` 目录移到备份目录。
3. 通过把 `latest` 的完整内容复制回版本目录，修复不完整的 Chrome 缓存。
4. 在 `config.toml` 中恢复 `[mcp_servers.node_repl]`。
5. 重新计算当前插件客户端文件的 SHA256：
   - Browser `browser-client.mjs`
   - Chrome `browser-client.mjs`
   - Computer Use `computer-use-client.mjs`
6. 从 `~\.codex\plugins\cache` 或 `~\.codex\.tmp\bundled-marketplaces` 下的 bundled marketplace 源解析这些客户端文件。
7. 确保 `config.toml` 中存在以下内置插件启用块：
   - `browser@openai-bundled`
   - `chrome@openai-bundled`
   - `computer-use@openai-bundled`
8. 在可能的情况下重新安装或重新注册缺失的 curated 插件：
   - `github@openai-curated`
   - `notion@openai-curated`
9. 重启 Codex/Codex++。

## 验证

```powershell
codex doctor
codex plugin list
```

预期结果：

- `codex doctor` 至少显示 `MCP servers 2`
- `codex doctor` 报告 config parse ok
- `browser@openai-bundled` 为 `installed, enabled`
- `chrome@openai-bundled` 为 `installed, enabled`
- Browser 与 Computer Use 的设置页/运行时恢复可用

实际修复时用过的运行时验证包括：

- Browser 运行时成功列出了 `Chrome` 和 `Codex In-app Browser`
- Computer Use 运行时成功从 `sky.list_apps()` 返回 Windows 应用列表

## 判断规则

遇到这类故障时，优先做运行时修复。只有在下面这些条件都满足后仍失败，才升级到更重的 MSIX/ASAR/Fast Mode 补丁路径：

- `node_repl` 已恢复且内容正确
- 插件客户端文件能够解析
- 可信哈希是最新的
- Codex 已完整重启
- 设置页/运行时依旧报告插件不可用
