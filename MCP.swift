import AppKit

enum MCP {
  typealias Object = [String: Any]
  static func send(_ obj: Object) {
    guard let data = try? JSONSerialization.data(withJSONObject: obj) else { return }
    FileHandle.standardOutput.write(data + Data([10]))
  }
  static func tool(_ name: String, _ text: String, _ keys: [String]) -> Object {
    let props = Dictionary(uniqueKeysWithValues: keys.map { ($0, ["type": "string"]) })
    return [
      "name": name, "description": text,
      "inputSchema": [
        "type": "object", "properties": props, "required": keys, "additionalProperties": false,
      ] as Object,
    ]
  }
  @MainActor static func run() {
    var taskTool = tool(
      "server_task",
      "仅在信任 Agent 模式使用。必须先在对话中说明目标、影响和回滚方案并获得用户明确确认。单个容器 start/restart/stop 时 directory 填空字符串。compose_update 填已配置的可信部署目录绝对路径和单个服务名，依次备份编排文件及镜像 ID、拉取、更新和核对运行状态。不得用于迁移、权限变更或可能自动执行这些操作的服务。先核对镜像和启动行为，失败禁止自动重试。",
      ["id", "action", "target", "directory"])
    var schema = taskTool["inputSchema"] as! Object
    var props = schema["properties"] as! Object
    props["action"] =
      ["type": "string", "enum": ["start", "restart", "stop", "compose_update"]] as Object
    schema["properties"] = props
    taskTool["inputSchema"] = schema
    let tools = [
      taskTool,
      tool("server_list", "列出本机服务器名称和代号，不返回连接凭据。", []),
      tool("server_test", "按代号测试 SSH 连接。", ["id"]),
      tool(
        "server_exec",
        "按本机策略执行单条 SSH 命令。智能模式支持 uptime、free -h、df -h、docker ps、docker stats --no-stream 等精确查询。日志用 docker logs --tail 100 容器名。仅用于已授权操作，禁止读取凭据。输出可能含敏感数据。",
        ["id", "command"]),
    ]
    while let line = readLine() {
      guard let req = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? Object,
        let id = req["id"]
      else { continue }
      func fail(_ code: Int) {
        send([
          "jsonrpc": "2.0", "id": id,
          "error": ["code": code, "message": "Invalid request"] as Object,
        ])
      }
      var result: Object = [:]
      let params = req["params"] as? Object ?? [:]
      switch req["method"] as? String {
      case "initialize":
        let version = params["protocolVersion"] as? String ?? ""
        result = [
          "protocolVersion": ["2024-11-05", "2025-03-26", "2025-06-18", "2025-11-25"].contains(
            version) ? version : "2025-06-18", "capabilities": ["tools": Object()],
          "serverInfo": ["name": "eb-server", "version": "1.4.0"],
        ]
      case "ping": break
      case "tools/list": result = ["tools": tools]
      case "tools/call":
        do {
          let args = params["arguments"] as? [String: String] ?? [:]
          var text = ""
          switch params["name"] as? String {
          case "server_list":
            text = try String(
              decoding: JSONSerialization.data(
                withJSONObject: Vault.list().map { ["id": $0.id, "name": $0.name] }), as: UTF8.self)
          case "server_test":
            guard let key = args["id"] else { throw Problem("缺少代号") }
            let server = try Vault.read(key)
            _ = try Approval.request(server, nil)
            _ = try SSH.start(server, command: nil)
            text = "连接成功"
          case "server_task":
            guard let key = args["id"], let action = args["action"], let target = args["target"],
              let directory = args["directory"], args.count == 4
            else { throw Problem("需要 id、action、target 和 directory") }
            let task = try ServerTask(action: action, target: target, directory: directory)
            let s = try Vault.read(key)
            text = try task.run(
              initial: Access.transaction(s),
              check: {
                guard try Vault.read(key) == s else { throw Problem("连接已变更") }
                return try Access.transaction(s)
              }, perform: { try RemoteResult.execute(s, $0) })
          case "server_exec":
            guard let key = args["id"], let cmd = args["command"], !cmd.isEmpty,
              cmd.utf8.count <= 500,
              cmd.allSatisfy({
                !$0.isNewline
                  && !$0.unicodeScalars.contains(where: {
                    CharacterSet.controlCharacters.contains($0)
                  })
              })
            else { throw Problem("仅支持单行命令，最多 500 字节") }
            let s = try Vault.read(key)
            let authorized = try Approval.request(s, cmd)
            let (status, output) = try RemoteResult.execute(s, authorized)
            text = "退出码 \(status)\n" + output
          default:
            fail(-32602)
            continue
          }
          result = ["content": [["type": "text", "text": text]]]
        } catch {
          result = [
            "isError": true, "content": [["type": "text", "text": error.localizedDescription]],
          ]
        }
      default:
        fail(-32601)
        continue
      }
      send(["jsonrpc": "2.0", "id": id, "result": result])
    }
  }
}
