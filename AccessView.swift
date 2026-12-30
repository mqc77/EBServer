import SwiftUI

struct AccessView: View {
  let server: Server
  @ViewState var state: Access?
  @ViewState var failure = ""
  var body: some View {
    Section("远程命令授权 · MCP 与 CLI") {
      if let a = state {
        Picker(
          "授权模式",
          selection: Binding(
            get: { a.mode },
            set: { mode in
              change {
                $0.mode = mode
                $0.minutes = 30
                $0.revoke()
              }
            })
        ) {
          ForEach(Access.Mode.allCases, id: \.self) { mode in Text(mode.rawValue).tag(mode) }
        }.pickerStyle(.segmented)
        Text(
          a.mode == .strict
            ? "每次请求均需确认，不复用授权。"
            : a.mode == .smart
              ? "基础查询免确认。日志按容器或服务授权 30 分钟，其他操作逐次确认。" : "基础查询和各服务日志分别申请限时授权。其他操作逐次确认。"
        ).foregroundStyle(.secondary)
        if a.mode == .temporary {
          Picker(
            "有效期",
            selection: Binding(
              get: { a.minutes },
              set: { m in
                change {
                  $0.minutes = m
                  $0.revoke()
                }
              })
          ) {
            ForEach([5, 15, 30], id: \.self) { Text("\($0) 分钟").tag($0) }
          }
        }
        if a.mode != .strict {
          ForEach(a.grants.keys.sorted(), id: \.self) { k in
            if let end = a.grants[k], end > Date() {
              LabeledContent(k == "metrics" ? "基础查询" : k) {
                Text(end, style: .time)
                Text("到期")
              }
            }
          }
          Button("撤销全部临时授权") { change { $0.revoke() } }
        }
      }
      if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
    }.task(id: server.id) {
      while !Task.isCancelled {
        change { _ in }
        try? await Task.sleep(for: .seconds(3))
      }
    }
  }
  func change(_ f: (inout Access) -> Void) {
    do {
      var next = try Access.transaction(server, f)
      next.grants = next.grants.filter { $0.value > Date() }
      if state != next { state = next }
      failure = ""
    } catch {
      state = nil
      failure = error.localizedDescription
    }
  }
}
