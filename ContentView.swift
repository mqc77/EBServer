import SwiftUI

struct ContentView: View {
  enum Migration: String, Identifiable {
    case backup, restore
    var id: String { rawValue }
  }
  @ViewState var migration: Migration?
  @ViewState var rows = [Server]()
  @ViewState var selected: String?
  @ViewState var draft = Server()
  @ViewState var original = Server()
  @ViewState var editing = false
  @ViewState var removing = false
  @ViewState var error = ""
  @ViewState var testing = false
  @ViewState var result = ""
  @ViewState var search = ""
  var body: some View {
    NavigationSplitView {
      List(selection: $selected) {
        ForEach(
          rows.filter {
            search.isEmpty || ($0.name + $0.id).localizedCaseInsensitiveContains(search)
          }
        ) { s in
          Label {
            VStack(alignment: .leading) {
              Text(s.name).font(.headline)
              Text(s.id).foregroundStyle(.secondary)
            }
          } icon: {
            Image(systemName: "server.rack")
          }.padding(.vertical, 5).tag(s.id)
        }
      }.searchable(text: $search, prompt: "名称或代号")
        .safeAreaInset(edge: .bottom) {
          HStack {
            Button("新增服务器", systemImage: "plus") {
              draft = Server()
              editing = true
            }
            Spacer()
            Text("\(rows.count) 台").foregroundStyle(.secondary)
          }.buttonStyle(.plain).padding()
        }
        .navigationSplitViewColumnWidth(min: 200, ideal: 220)
    } detail: {
      if selected != nil && original.id == selected {
        Form {
          Section {
            LabeledContent("代号", value: original.id)
            LabeledContent("主机", value: original.host)
            LabeledContent("SSH 端口", value: original.port)
            LabeledContent("用户名", value: original.user)
            LabeledContent("密码") {
              Label("已存入本机钥匙串", systemImage: "lock.fill").foregroundStyle(.secondary)
            }
          }
          Section {
            HStack {
              Button("测试连接") { test() }.buttonStyle(.borderedProminent).disabled(testing)
              if testing { ProgressView().controlSize(.small) }
              Text(result).foregroundStyle(.secondary)
              Spacer()
              Button("编辑") {
                draft = original
                editing = true
              }
              Button("删除", role: .destructive) { removing = true }
            }
          }
          AccessView(server: original).id(original.id)
          Section("命令行") {
            HStack {
              Text("eb-server test " + original.id).font(.body.monospaced()).textSelection(.enabled)
              Spacer()
              Button("复制", systemImage: "doc.on.doc") {
                let p = NSPasteboard.general
                p.clearContents()
                p.setString("eb-server test " + original.id, forType: .string)
              }.labelStyle(.iconOnly)
            }
          }
        }.formStyle(.grouped).navigationTitle(original.name)
      } else {
        ContentUnavailableView("选择或新增服务器", systemImage: "server.rack")
      }
    }
    .toolbar {
      Menu("迁移与 AI", systemImage: "arrow.left.arrow.right") {
        Button("导出全部连接…") {
          migration = .backup
        }
        Button("导入加密连接包…") {
          migration = .restore
        }
        Divider()
        Button("复制 MCP 配置") {
          let p = NSPasteboard.general
          p.clearContents()
          let cfg = [
            "mcpServers": [
              "eb-server": ["command": Bundle.main.executablePath!, "args": ["mcp"]]
                as [String: Any]
            ]
          ]
          if let d = try? JSONSerialization.data(withJSONObject: cfg, options: .prettyPrinted) {
            p.setString(String(decoding: d, as: UTF8.self), forType: .string)
          }
        }
      }.labelStyle(.titleAndIcon)
    }
    .sheet(item: $migration) { mode in TransferView(exporting: mode == .backup) { reload(selected) }
    }
    .onAppear {
      NSApp.activate(ignoringOtherApps: true)
      reload(nil)
    }
    .onChange(of: selected) { _, _ in load() }
    .sheet(isPresented: $editing) {
      Editor(item: $draft, original: original) { id in
        editing = false
        search = ""
        reload(id)
      }
    }
    .alert("删除本机配置和钥匙串密码？", isPresented: $removing) {
      Button("取消", role: .cancel) {}
      Button("删除", role: .destructive) {
        do {
          try Vault.remove(original.id)
          reload(nil)
        } catch { self.error = error.localizedDescription }
      }
    } message: {
      Text("仅移除「" + original.name + "」，远端服务器不受影响。")
    }
    .alert("操作失败", isPresented: Binding(get: { !error.isEmpty }, set: { _ in error = "" })) {
      Button("好") {}
    } message: {
      Text(error)
    }
  }
  func reload(_ id: String?) {
    do {
      rows = try Vault.list()
      selected = id ?? rows.first?.id
      load()
    } catch { self.error = error.localizedDescription }
  }
  func load() {
    result = ""
    original = Server()
    if let selected {
      do {
        original = try Vault.read(selected)
        original.password = ""
      } catch { self.error = error.localizedDescription }
    }
  }
  func test() {
    let id = original.id
    testing = true
    result = ""
    Task {
      let msg = await Task.detached {
        do {
          _ = try SSH.run(id)
          return "连接成功"
        } catch { return error.localizedDescription }
      }.value
      testing = false
      if selected == id { result = msg }
    }
  }
}
struct Editor: View {
  @Binding var item: Server
  let original: Server
  let done: (String) -> Void
  @Environment(\.dismiss) var dismiss
  @ViewState var error = ""
  @ViewState var adding = false
  var body: some View {
    VStack(alignment: .leading) {
      Text(adding ? "新增服务器" : "编辑服务器").font(.title2.bold())
      Form {
        TextField("名称", text: $item.name)
        TextField("英文代号", text: $item.id, prompt: Text("例如 office")).disabled(!adding)
        TextField("主机", text: $item.host, prompt: Text("域名或 IPv4"))
        TextField("SSH 端口", text: $item.port)
        TextField("用户名", text: $item.user)
        SecureField("密码", text: $item.password, prompt: Text(adding ? "存入本机钥匙串" : "留空保留原密码"))
      }.padding(.vertical)
      Text(error).foregroundStyle(.red)
      HStack {
        Spacer()
        Button("取消") {
          item.password = ""
          dismiss()
        }.keyboardShortcut(.cancelAction)
        Button("保存") {
          do {
            var s = item
            if !adding && s.password.isEmpty {
              guard s.host == original.host && s.port == original.port && s.user == original.user
              else { throw Problem("连接目标变更，请重新输入密码。") }
              s.password = try Vault.read(s.id).password
            }
            try Vault.save(s, edit: !adding)
            item.password = ""
            done(s.id)
          } catch { self.error = error.localizedDescription }
        }.keyboardShortcut(.defaultAction)
      }
    }.padding(24).frame(width: 430).onAppear { adding = item.id.isEmpty }.onDisappear {
      item.password = ""
    }
  }
}
typealias ViewState<Value> = SwiftUI.State<Value>
