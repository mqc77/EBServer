import SwiftUI

@main struct EBServer: App {
  init() {
    let a = CommandLine.arguments
    if a.count > 1 && !a[1].hasPrefix("-psn") {
      do {
        switch a[1] {
        case "selftest": try Transfer.check()
        case "mcp": MCP.run()
        case "list": for s in try Vault.list() { print(s.id, s.name) }
        case "test" where a.count == 3:
          let server = try Vault.read(a[2])
          _ = try Approval.request(server, nil)
          _ = try SSH.start(server, command: nil)
          print("连接成功")
        case "exec" where a.count == 4:
          let server = try Vault.read(a[2])
          let cmd = try Approval.request(server, a[3])
          if case .logs = Operation.classify(cmd) {
            let (status, output) = try RemoteResult.execute(server, cmd)
            print(output)
            exit(status)
          }
          exit(try SSH.start(server, command: cmd))
        default: throw Problem("eb-server mcp | list | test 代号 | exec 代号 '远端命令'")
        }
        exit(0)
      } catch {
        FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
        exit(1)
      }
    }
  }
  var body: some Scene {
    Window("服务器管理", id: "main") { ContentView().frame(minWidth: 720, minHeight: 470) }.defaultSize(
      width: 810, height: 530)
  }
}
