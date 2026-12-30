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

## 让 Coding Agent 使用 EBServer

先在应用中添加一台测试机，代号设为 `lab`，确认“测试连接”成功。以下示例假设应用已放入 /Applications。若位置不同，点击“迁移与 AI → 复制 MCP 配置”获取实际路径。Agent 通过 stdio 启动本机进程，无需开放端口或在项目里填写 SSH 密码。客户端需要在能访问该 Mac 登录钥匙串和桌面弹窗的用户会话中运行。

### Codex

```sh
codex mcp add eb-server -- /Applications/EBServer.app/Contents/MacOS/EBServer mcp
codex mcp get eb-server
```

### Claude Code

```sh
claude mcp add --scope user --transport stdio eb-server -- /Applications/EBServer.app/Contents/MacOS/EBServer mcp
claude mcp get eb-server
```

### 支持 mcpServers 的客户端

把下面的 eb-server 条目合并进客户端的用户级配置，保留其他服务。VS Code 的 mcp.json 使用顶层 `servers`，在 eb-server 内添加 `"type": "stdio"`。

```json
{
  "mcpServers": {
    "eb-server": {
      "command": "/Applications/EBServer.app/Contents/MacOS/EBServer",
      "args": ["mcp"]
    }
  }
}
```

### 验证调用

重新加载 MCP 或新建会话，依次发送以下指令。把 lab 换成自己的代号。

1. “只调用 EBServer 的 server_list，列出可用服务器，不读取本地文件。” 应只返回名称和代号。
2. “调用 server_test 测试 lab，不执行其他操作。” 预期返回连接成功。
3. “通过 server_exec 在 lab 上运行 uptime，禁止改用 Shell。” 核对 Mac 上的目标账号和命令，批准后检查退出码与结果。

工具未出现时检查客户端的 MCP 状态及可执行文件路径。列表为空时确认客户端与图形界面指向同一安装版本。连接失败时先在应用中测试并核对网络、主机指纹和密码认证。远程容器或云端 Agent 无法直接使用这个本机路径。

可将以下约定加入个人 Agent 指令。它是操作约定，无法限制具备本机 Shell 权限的进程。

> 服务器访问只使用 EBServer MCP。先列出代号，目标不明确时先询问。不得读取凭据文件、打印环境变量或绕过拒绝。涉及生产变更时先说明影响和回滚方式，获得确认后再申请执行。

客户端参考文档见 [Codex](https://developers.openai.com/codex/mcp/)、[Claude Code](https://code.claude.com/docs/en/mcp) 和 [VS Code](https://code.visualstudio.com/docs/copilot/customization/mcp-servers)。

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
