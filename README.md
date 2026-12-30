<p align="center"><img src="assets/logo.png" width="136" alt="EBServer"></p>
<h1 align="center">EBServer</h1>
<p align="center">A native macOS SSH manager for people and AI agents.</p>
<p align="center"><a href="https://github.com/mqc77/EBServer/releases/latest">下载 macOS 通用版</a> · <a href="#quick-start">Quick start</a> · <a href="SECURITY.md">安全说明</a> · MIT</p>

在 Mac 上保存一次 SSH 连接，就能在图形界面、终端和支持 MCP 的 AI 客户端里用同一个代号访问它。比如把测试机命名为 `lab`，然后让 AI “检查 lab 是否能连接，确认后运行 uptime”。

| 入口 | 可以做什么 |
| --- | --- |
| SwiftUI 应用 | 搜索、新增和编辑服务器，测试 SSH 连接，批量加密迁移 |
| 命令行 | 列出代号、测试连接、执行非交互命令 |
| MCP | 列出代号和名称、测试连接、逐次确认远程命令 |

## 开始使用

1. 从 [Releases](https://github.com/mqc77/EBServer/releases/latest) 下载 DMG 和 SHA256SUMS，在下载目录执行 `shasum -a 256 -c SHA256SUMS`。将 EBServer 拖入“应用程序”。当前构建使用临时签名，未经 Apple 公证，系统可能阻止首次打开。也可以从源码构建。
2. 在终端用 `ssh -p 22 user@host.example` 连接自己的主机，先向管理员核对主机指纹。EBServer 严格检查已知主机，不自动信任新指纹。
3. 左下角点击“新增服务器”，填写名称、代号、主机、端口、用户名和密码。保存后点击“测试连接”。

适用于 macOS 14+，支持 Apple 芯片和 Intel，需要系统提供 /usr/bin/ssh 和 /usr/bin/expect。当前界面为简体中文，支持 IPv4 或域名和密码认证。使用独立 SSH 参数，不加载个人 SSH 配置，不支持跳板机或交互式终端。

## 接入 AI

点击“迁移与 AI → 复制 MCP 配置”，将 eb-server 项合并到客户端现有的 mcpServers。Codex CLI 可直接运行以下命令，然后新建会话。

```sh
codex mcp add eb-server -- /Applications/EBServer.app/Contents/MacOS/EBServer mcp
```

| MCP 工具 | 参数 | 行为 |
| --- | --- | --- |
| server_list | 无 | 只返回名称和代号 |
| server_test | id | 通过 SSH 执行 true 验证登录 |
| server_exec | id, command | 本机弹窗确认后执行，单行最多 500 字节，返回前 32 KiB |

**请逐条核对命令。** 输出会传给 AI 客户端，工具不会自动删除输出中的敏感信息。拥有本机 Shell 权限的程序可以直接使用 CLI，CLI 不经过 MCP 确认框。

## 在终端使用

```sh
EB=/Applications/EBServer.app/Contents/MacOS/EBServer
"$EB" list
"$EB" test lab
"$EB" exec lab 'uptime'
```

## 换一台 Mac

在“迁移与 AI”中导出全部连接，设置至少 12 位的独立强口令。将 .ebvault 和口令分开传递。新 Mac 选择“导入加密连接包”，已存在的代号会跳过。请在新设备单独验证 SSH 主机指纹。升级或重新签名前建议先导出备份。

## Quick start

Install the universal DMG on macOS 14 or newer, or build with Xcode Command Line Tools. The downloadable app is ad hoc signed and has not been notarized. Verify your SSH host fingerprint in Terminal, then add a password-based connection in the Chinese-language app. Use its alias with the CLI or register the stdio MCP server using the command above. MCP command execution requires local approval. CLI execution does not. Command output is returned without redaction.

## 本地构建与验证

```sh
./script/build.sh
./script/roundtrip.sh
./script/check.sh
open build/EBServer.app
# 打包通用 DMG 和 SHA256SUMS
./script/package.sh
```

测试使用合成数据，不需要真实服务器。欢迎提交 Issue 或 PR，请先移除日志、截图和配置中的连接信息。
