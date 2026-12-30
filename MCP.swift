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
    let tools = [
      tool("server_list", "列出本机服务器名称和代号，不返回连接凭据。", []),
      tool("server_test", "按代号测试 SSH 连接。", ["id"]),
      tool("server_exec", "向本机用户申请执行单条 SSH 命令。仅用于已授权操作，禁止读取凭据。输出可能含敏感数据。", ["id", "command"]),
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
          "serverInfo": ["name": "eb-server", "version": "1.2.0"],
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
            _ = try SSH.run(key)
            text = "连接成功"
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
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            app.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "允许 AI 在「\(s.name)」执行远程命令？"
            alert.informativeText =
              "\(s.user)@\(s.host):\(s.port)\n\n\(cmd)\n\n输出将返回 AI。请确认完整命令和数据范围。"
            alert.addButton(withTitle: "拒绝")
            alert.addButton(withTitle: "仅允许这一次")
            guard alert.runModal() == .alertSecondButtonReturn else { throw Problem("本机未批准") }
            var data = Data()
            var truncated = false
            let status = try SSH.start(s, command: cmd) { d in
              let room = 32768 - data.count
              data.append(d.prefix(room))
              if d.count > room { truncated = true }
            }
            text =
              "退出码 \(status)\n" + String(decoding: data, as: UTF8.self)
              + (truncated ? "\n输出已截断" : "")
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
