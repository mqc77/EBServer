import Foundation
import Security

struct Problem: LocalizedError {
  let msg: String
  init(_ msg: String) { self.msg = msg }
  var errorDescription: String? { msg }
}
struct Server: Equatable, Codable, Identifiable, Sendable {
  var id = "", name = "", host = "", port = "22", user = "", password = ""
  func validate() throws {
    guard id.range(of: "^[a-z][a-z0-9_-]{0,39}$", options: .regularExpression) != nil,
      !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      host.range(of: "^[A-Za-z0-9][A-Za-z0-9.-]*$", options: .regularExpression) != nil,
      user.range(of: "^[A-Za-z0-9_][A-Za-z0-9_.-]*$", options: .regularExpression) != nil,
      UInt16(port) ?? 0 > 0, !password.isEmpty,
      ![name, password, host, user, id, port].contains(where: {
        $0.rangeOfCharacter(from: .controlCharacters) != nil
      })
    else { throw Problem("请检查名称、英文代号、主机名或 IPv4、SSH 端口、用户和密码。") }
  }
}
enum Vault {
  static let service = "io.github.mqc77.ebserver.ssh"
  static func query(_ id: String? = nil) -> [String: Any] {
    var q: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service, kSecAttrSynchronizable as String: false,
    ]
    if let id { q[kSecAttrAccount as String] = id }
    return q
  }
  static func check(_ s: OSStatus) throws {
    if s != errSecSuccess { throw Problem(s == errSecDuplicateItem ? "代号已存在" : "钥匙串操作失败（\(s)）") }
  }
  static func list() throws -> [Server] {
    var q = query()
    var out: CFTypeRef?
    q[kSecReturnAttributes as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitAll
    let status = SecItemCopyMatching(q as CFDictionary, &out)
    if status == errSecItemNotFound { return [] }
    try check(status)
    return (out as? [[String: Any]] ?? []).compactMap { row -> Server? in
      guard let id = row[kSecAttrAccount as String] as? String else { return nil }
      return Server(id: id, name: row[kSecAttrLabel as String] as? String ?? id)
    }.sorted { $0.id < $1.id }
  }
  static func read(_ id: String) throws -> Server {
    var q = query(id)
    var out: CFTypeRef?
    q[kSecReturnData as String] = true
    try check(SecItemCopyMatching(q as CFDictionary, &out))
    guard let data = out as? Data, let item = try? JSONDecoder().decode(Server.self, from: data),
      item.id == id
    else { throw Problem("配置读取失败") }
    try item.validate()
    return item
  }
  static func save(_ s: Server, edit: Bool = false) throws {
    try s.validate()
    let values: [String: Any] = [
      kSecAttrLabel as String: s.name, kSecValueData as String: try JSONEncoder().encode(s),
    ]
    let q = query(s.id)
    _ = try Access.transaction(s) { $0.revoke() }
    try check(
      edit
        ? SecItemUpdate(q as CFDictionary, values as CFDictionary)
        : SecItemAdd(q.merging(values) { _, b in b } as CFDictionary, nil))
  }
  static func remove(_ id: String) throws {
    let s = try read(id)
    _ = try Access.transaction(s) {
      $0.revoke()
      $0.mode = .strict
      $0.deployDirectory = nil
    }
    try check(SecItemDelete(query(id) as CFDictionary))
  }
}
