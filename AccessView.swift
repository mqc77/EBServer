import SwiftUI

struct AccessView: View {
  let server: Server
  @ViewState var state: Access?
  @ViewState var directory = ""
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
          a.mode == .trusted
            ? "允许本机 MCP 客户端直接查询、读取有限日志并执行指定容器运维任务。对话确认由 Agent 负责。只连接可信客户端。"
            : a.mode == .strict
              ? "每次请求均需确认，不复用授权。"
              : a.mode == .smart
                ? "基础查询免确认。日志按容器或服务授权 30 分钟，其他操作逐次确认。" : "基础查询和各服务日志分别申请限时授权。其他操作逐次确认。"
        ).foregroundStyle(.secondary)
        if a.mode == .trusted {
          HStack {
            TextField("可信 Compose 目录", text: $directory, prompt: Text("留空禁用更新任务"))
            Button("保存") {
              change {
                $0.deployDirectory = directory.isEmpty ? nil : directory
                $0.revoke()
              }
            }.disabled(
              (!directory.isEmpty && !ServerTask.validDirectory(directory))
                || directory == (a.deployDirectory ?? ""))
          }.onAppear { directory = a.deployDirectory ?? "" }
          Text("仅允许 /opt、/srv 或 /usr/local/docker 下的可信项目，目录内须有 docker-compose.yml。").font(.caption)
            .foregroundStyle(.secondary)
        }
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
          Button(a.mode == .trusted ? "停止后续任务并切换到严格模式" : "撤销全部临时授权") {
            change {
              if $0.mode == .trusted { $0.mode = .strict }
              $0.revoke()
            }
          }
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
