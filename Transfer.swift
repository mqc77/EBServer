import CommonCrypto
import CryptoKit
import SwiftUI

enum Transfer {
  static let header = Data("EBS1".utf8)
  static func key(_ phrase: String, _ salt: Data) throws -> SymmetricKey {
    var bytes = [UInt8](repeating: 0, count: 32)
    let status = salt.withUnsafeBytes { ptr in
      CCKeyDerivationPBKDF(
        CCPBKDFAlgorithm(kCCPBKDF2), phrase, phrase.utf8.count,
        ptr.bindMemory(to: UInt8.self).baseAddress, 16,
        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600000, &bytes, 32)
    }
    guard status == 0 else { throw Problem("密钥生成失败") }
    return SymmetricKey(data: bytes)
  }
  static func seal(_ items: [Server], _ phrase: String) throws -> Data {
    guard !items.isEmpty, phrase.count >= 12 else { throw Problem("至少需要一台服务器和 12 位口令。") }
    let salt = SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
    let box = try AES.GCM.seal(
      JSONEncoder().encode(items), using: key(phrase, salt), authenticating: header)
    guard let combined = box.combined else { throw Problem("加密失败") }
    return header + salt + combined
  }
  static func decode(_ data: Data, _ phrase: String) throws -> [Server] {
    guard data.count > 48, data.starts(with: header),
      let box = try? AES.GCM.SealedBox(combined: data.dropFirst(20)),
      let plain = try? AES.GCM.open(
        box, using: key(phrase, data.subdata(in: 4..<20)), authenticating: header),
      let items = try? JSONDecoder().decode([Server].self, from: plain), !items.isEmpty,
      Set(items.map(\.id)).count == items.count
    else { throw Problem("口令错误或文件损坏") }
    try items.forEach { try $0.validate() }
    return items
  }
  static func all() throws -> [Server] { try Vault.list().map { try Vault.read($0.id) } }
  static func export(_ url: URL, _ phrase: String) throws {
    let items = try all()
    let data = try seal(items, phrase)
    guard try decode(data, phrase) == items else { throw Problem("导出校验失败") }
    try data.write(to: url, options: .atomic)
  }
  static func restore(_ url: URL, _ phrase: String) throws -> String {
    let items = try decode(Data(contentsOf: url), phrase)
    let existing = Set(try Vault.list().map(\.id))
    var n = 0
    for s in items where !existing.contains(s.id) {
      try Vault.save(s)
      n += 1
      guard try Vault.read(s.id) == s else { throw Problem("回读校验失败") }
    }
    return "已导入 \(n) 台，跳过已有代号 \(items.count-n) 台。"
  }
  static func check() throws {
    let sample = [
      Server(id: "mock", name: "样例", host: "localhost", user: "demo", password: "sample")
    ]
    let p = UUID().uuidString
    var data = try seal(sample, p)
    guard try decode(data, p) == sample, (try? decode(data, p + "x")) == nil else {
      throw Problem("验证失败")
    }
    data[data.count - 1] ^= 1
    guard (try? decode(data, p)) == nil else { throw Problem("篡改验证失败") }
    print("往返、错误口令、篡改验证通过")
  }
}
struct TransferView: View {
  let exporting: Bool
  let refresh: () -> Void
  @Environment(\.dismiss) var dismiss
  @ViewState var phrase = ""
  @ViewState var again = ""
  @ViewState var error = ""
  @ViewState var success = false
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(exporting ? "导出全部连接" : "导入加密连接包").font(.title2.bold())
      if !success {
        Text(exporting ? "包含全部 SSH 地址、账号和密码。请单独保管口令。" : "使用原导出口令解密。已存在的代号会跳过，主机指纹需在新 Mac 单独核实。")
          .foregroundStyle(.secondary)
        SecureField("迁移口令（至少 12 位）", text: $phrase)
        if exporting { SecureField("确认迁移口令", text: $again) }
      }
      Text(error).foregroundStyle(success ? Color.primary : Color.red)
      HStack {
        Spacer()
        Button(success ? "完成" : "取消") { dismiss() }.keyboardShortcut(.cancelAction)
        if !success {
          Button("选择文件…") { choose() }.keyboardShortcut(.defaultAction).disabled(
            phrase.count < 12 || (exporting && phrase != again))
        }
      }
    }.padding(24).frame(width: 440)
  }
  func choose() {
    do {
      if exporting {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Servers.ebvault"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try Transfer.export(url, phrase)
        error = "已加密导出并回读验证。"
      } else {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        error = try Transfer.restore(url, phrase)
        refresh()
      }
      phrase = ""
      again = ""
      success = true
    } catch { self.error = error.localizedDescription }
  }
}
