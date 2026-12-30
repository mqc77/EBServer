import AppKit

enum Approval {
  @MainActor static func request(_ s: Server, _ input: String?) throws -> String {
    let cmd = input ?? "true"
    let op = input == nil ? Operation.metrics : Operation.classify(cmd)
    guard op != .blocked else { throw Problem("已阻止敏感命令或无效输入") }
    let a = try Access.transaction(s)
    let command = Operation.execution(cmd)
    if a.permits(op) { return command }
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.activate(ignoringOtherApps: true)
    let alert = NSAlert()
    alert.messageText = (op == .dangerous ? "高风险操作，单独确认" : "允许在此服务器执行？") + " · " + s.name
    alert.alertStyle = op == .dangerous ? .critical : .warning
    alert.informativeText = "\(s.user)@\(s.host):\(s.port)\n\n\(command)\n\n输出可能包含敏感信息。请核对完整命令和接收方。"
    alert.addButton(withTitle: "拒绝")
    alert.addButton(withTitle: "仅允许一次")
    if let scope = op.scope, a.mode != .strict {
      let label = scope == "metrics" ? "基础查询" : scope
      alert.informativeText += "\n临时范围：\(label)（本机所有客户端共享，可在应用撤销）"
      alert.addButton(withTitle: "允许 \(a.minutes) 分钟")
    }
    let reply = alert.runModal()
    guard reply == .alertSecondButtonReturn || reply == .alertThirdButtonReturn else {
      throw Problem("本机未批准")
    }
    guard try Vault.read(s.id) == s else { throw Problem("连接已变更，请重新申请") }
    _ = try Access.transaction(s) { state in
      guard state.revision == a.revision else { throw Problem("授权已变更，请重新申请") }
      if reply == .alertThirdButtonReturn { state.grant(op) }
    }
    return command
  }
}
