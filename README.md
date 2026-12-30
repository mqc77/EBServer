<p align="center"><img src="assets/logo.png" width="136" alt="EBServer"></p>
<h1 align="center">EBServer</h1>
<p align="center">A native macOS SSH manager for people and AI agents.</p>
<p align="center"><a href="https://github.com/mqc77/EBServer/releases/latest">下载 macOS 通用版</a> · <a href="#quick-start">Quick start</a> · <a href="SECURITY.md">安全说明</a> · MIT</p>

在 Mac 上保存一次 SSH 连接，就能在图形界面、终端和支持 MCP 的 AI 客户端里用同一个代号访问它。比如把测试机命名为 `lab`，然后让 AI “检查 lab 是否能连接，运行 uptime”。

| 入口 | 可以做什么 |
| --- | --- |
| SwiftUI 应用 | 搜索、新增和编辑服务器，测试 SSH 连接，批量加密迁移 |
| 命令行 | 列出代号、测试连接、执行非交互命令 |
| MCP | 列出代号和名称、测试连接、按服务器分级授权 |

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
3. “通过 server_exec 在 lab 上运行 date -u，禁止改用 Shell。” 核对 Mac 上的目标账号和命令，批准后检查退出码与结果。

工具未出现时检查客户端的 MCP 状态及可执行文件路径。列表为空时确认客户端与图形界面指向同一安装版本。连接失败时先在应用中测试并核对网络、主机指纹和密码认证。远程容器或云端 Agent 无法直接使用这个本机路径。

可将以下约定加入个人 Agent 指令。它是操作约定，无法限制具备本机 Shell 权限的进程。

> 服务器访问只使用 EBServer MCP。先列出代号，目标不明确时先询问。不得读取凭据文件、打印环境变量或绕过拒绝。涉及生产变更时先说明影响和回滚方式，获得确认后再申请执行。

客户端参考文档见 [Codex](https://developers.openai.com/codex/mcp/)、[Claude Code](https://code.claude.com/docs/en/mcp) 和 [VS Code](https://code.visualstudio.com/docs/copilot/customization/mcp-servers)。

| MCP 工具 | 参数 | 行为 |
| --- | --- | --- |
| server_list | 无 | 只返回名称和代号 |
| server_test | id | 通过 SSH 执行 true 验证登录 |
| server_task | id, action, target, directory | 仅信任 Agent 模式下的固定运维流程 |
| server_exec | id, command | 按本机策略执行，单行最多 500 字节，返回前 32 KiB |

**请逐条核对命令。** 输出会传给 AI 客户端，内置过滤仅隐藏常见敏感行，不能保证完整脱敏。CLI 与 MCP 使用相同授权策略。

## 每台服务器的授权设置

在服务器详情的「远程命令授权」中选择模式。**新安装默认智能模式，已有选择保留**，所有连接到本机同一版本的客户端和 CLI 共享授权。需要保持逐次询问时，先选择严格模式，再连接客户端。

| 模式 | 基础查询及连接测试 | 指定容器或服务的日志 |
| --- | --- | --- |
| 信任 Agent | 自动允许，另含部分诊断和目录查询 | 限定格式自动允许 |
| 智能 | 自动允许 | 首次可选仅一次或 30 分钟 |
| 严格 | 每次确认 | 每次确认 |
| 临时授权 | 首次确认后可限时复用 | 每个服务单独确认，可选 5、15、30 分钟 |

- 基础查询按整条命令匹配，例如 `uptime`、`df -h /`、`free -h`、`docker ps` 和 `docker stats --no-stream`。容器列表省略启动参数。
- 日志限时授权仅匹配 `docker logs --tail 100 web` 或 `docker compose logs --tail 100 web` 形式，范围为 1–200 行。两种命令分别授权。不会自动续期，切换模式、修改时长或编辑服务器会撤销旧授权。点击「撤销全部临时授权」可阻止后续复用，已启动的任务不会被终止。
- 其他命令逐次确认。常见删除、权限更改等高风险命令单独警示。常见敏感输入（如读取 .env）直接拒绝。关键词不能识别所有 shell 行为。不要批准不明命令，日志仍可能包含敏感信息。
- MCP、CLI 和客户端自身审批是不同层次。客户端批准不替代生产变更授权。仅使用可信客户端，远端账号应按最小权限配置。升级或重签可能触发系统钥匙串授权。重启已有 MCP 会话后新版生效。

### 信任 Agent 与一次性任务

只对可信客户端启用。EBServer 无法核实用户是否已在聊天中确认。**同一账户下能启动该 MCP 的客户端均可直接调用任务**。先让 Agent 说明目标、影响和回滚方式，获得明确同意后再执行。客户端自身是否弹窗由其配置决定。不能接受这种信任范围时请用严格或智能模式。

- `server_exec` 支持基础查询、限定的日志和诊断命令，例如 `date -u`、`ss -lnt`、`ps -eo pid,comm,%cpu,%mem`、`ls /var/log`、`ls -l /opt/demo`。任意拼接命令、写文件及批量删除不享受免确认。
- `server_task` 只接受下表中的固定流程。每次调用仅处理一台服务器的一个目标，不创建可复用授权。任务只能通过 MCP 发起。切换到严格模式可停止后续步骤，已发送的命令可能仍在执行。失败时先核实远端状态，禁止自动重试。
- 可信 Compose 目录必须在服务器详情中保存，位于 /opt、/srv 或 /usr/local/docker 下，使用 docker-compose.yml。保存的目录覆盖该项目的所有服务，切出信任模式后暂停使用，切回时保留原路径。只选择维护者可写的目录，先确认编排文件、镜像来源、服务依赖和启动行为。涉及自动迁移、权限变更或删除数据时不得使用批量任务。

| action | target | directory | 固定步骤 |
| --- | --- | --- | --- |
| start / stop / restart | 完整容器名 | 空字符串 | 核对名称、执行操作、检查运行状态 |
| compose_update | 单个已运行的服务名 | 已保存的可信绝对目录 | 备份编排文件和旧镜像 ID、拉取镜像、更新单个服务、检查运行状态 |

例如，用户确认后可让 Agent 发送以下参数给 server_task。

```json
{"id":"lab","action":"restart","target":"demo-web","directory":""}
```

Compose 备份写入项目下独立的 .eb-backup.* 目录，不含数据卷、环境文件或镜像本体。检查 Running 不能证明新版本已生效或业务健康，请另行验证。任务建议给客户端配置 600 秒工具超时；单步 SSH 超时仍然有效。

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

Install the universal DMG on macOS 14 or newer, or build with Xcode Command Line Tools. The downloadable app is ad hoc signed and has not been notarized. Verify your SSH host fingerprint in Terminal, then add a password-based connection in the Chinese-language app. Use its alias with the CLI or register the stdio MCP server using the command above. MCP and CLI share a per-server policy. Smart mode automatically permits fixed diagnostic commands. Strict mode prompts every time. Temporary grants are scoped and revocable. Trusted Agent mode lets local MCP clients run fixed maintenance workflows without a second prompt. Chat consent is enforced by the agent, not the app. Output filtering is best effort.

## 本地构建与验证

```sh
./script/build.sh
./script/roundtrip.sh
./script/access.sh
./script/check.sh
open build/EBServer.app
# 打包通用 DMG 和 SHA256SUMS
./script/package.sh
```

测试使用合成数据，不需要真实服务器。欢迎提交 Issue 或 PR，请先移除日志、截图和配置中的连接信息。
