import CryptoKit
import Foundation

enum Operation: Equatable {
  case metrics, diagnostic
  case logs(String)
  case manual, dangerous, blocked
  static let metricsCommands: Set<String> = [
    "uptime", "free", "free -h", "free -m", "df", "df -h", "df -h /", "df -hT", "nproc", "uname -r",
    "vmstat", "cat /proc/loadavg", "cat /proc/meminfo",
    "docker ps", "docker ps -a", "docker stats --no-stream", "docker system df",
    "docker compose ps",
  ]
  static func classify(_ command: String) -> Self {
    guard !command.isEmpty, command.utf8.count <= 500,
      !command.unicodeScalars.contains(where: {
        CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0)
          || $0.properties.generalCategory == .format
      })
    else { return .blocked }
    if metricsCommands.contains(command) { return .metrics }
    let lower = command.lowercased().split(separator: " ").joined(separator: " ")
    if [
      ".env", ".ssh", "/shadow", "/environ", "password", "passwd", "token", "secret", "credential",
      "authorization", "private_key", "id_rsa", "id_ed25519", ".pem", ".key", "docker inspect",
      "docker container inspect", "docker compose config", "kubeconfig", "printenv", "/etc/sudoers",
    ].contains(where: lower.contains)
      || lower.contains(#/\b(env|set|export|history|keychain|security)\b/#)
    {
      return .blocked
    }
    // 只匹配一条完整命令，不能把 shell 表达式或额外选项带进临时授权。
    if let fields = command.wholeMatch(
      of:
        #/docker( compose)? logs --tail[ =]([1-9][0-9]?|1[0-9]{2}|200) ([A-Za-z0-9][A-Za-z0-9_.-]{0,127})/#
    ) {
      return .logs((fields.1 == nil ? "docker:" : "compose:") + fields.3)
    }
    if [
      "date", "date -u", "hostname", "uname -a", "ss -lnt", "ss -lntu", "ip -br addr", "ip route",
      "ps -eo pid,comm,%cpu,%mem", "docker images", "docker volume ls", "docker network ls",
      "cat /etc/os-release", "ls", "ls -l", "ls /opt", "ls /srv", "ls /var/log",
      "ls /usr/local/docker",
    ].contains(command)
      || (command.hasPrefix("ls -l ") && ServerTask.validDirectory(String(command.dropFirst(6))))
    {
      return .diagnostic
    }
    if lower.contains(
      #/\b(rm|rmdir|delete|truncate|drop|purge|prune|destroy|migrate|migration|flyway|grant|revoke|chmod|chown|chgrp|mkfs|shred|dd|shutdown|reboot|alter|sudo)\b/#
    ) {
      return .dangerous
    }
    return .manual
  }
  static func execution(_ cmd: String) -> String {
    // 默认 ps 的 COMMAND 列会暴露启动参数。
    switch cmd {
    case "docker ps", "docker ps -a":
      return cmd + " --format 'table {{.Names}}\\t{{.Image}}\\t{{.Status}}\\t{{.Ports}}'"
    case "docker compose ps": return cmd + " --format 'table {{.Name}}\\t{{.Service}}\\t{{.State}}'"
    default: return cmd
    }
  }
  var scope: String? {
    switch self {
    case .metrics: return "metrics"
    case .logs(let label): return label
    default: return nil
    }
  }
}
struct Access: Codable, Equatable {
  enum Mode: String, Codable, CaseIterable {
    case trusted = "信任 Agent"
    case smart = "智能"
    case strict = "严格"
    case temporary = "临时授权"
  }
  var mode = Mode.smart
  var deployDirectory: String?
  var minutes = 30
  var revision = UUID()
  var grants = [String: Date]()
  var target = ""
  func permits(_ op: Operation, at now: Date = Date()) -> Bool {
    if mode == .trusted {
      switch op {
      case .metrics, .diagnostic, .logs: return true
      default: return false
      }
    }
    guard mode != .strict, let scope = op.scope else { return false }
    if mode == .smart && op == .metrics { return true }
    guard let until = grants[scope] else { return false }
    let left = until.timeIntervalSince(now)
    return left > 0 && left <= Double(minutes * 60)
  }
  mutating func revoke() {
    revision = UUID()
    grants.removeAll()
  }
  mutating func grant(_ op: Operation, at now: Date = Date()) {
    guard mode != .strict, let scope = op.scope else { return }
    grants = grants.filter { $0.value > now }
    grants[scope] = now.addingTimeInterval(Double(minutes * 60))
  }
  static func digest(_ parts: [String]) -> String {
    SHA256.hash(data: Data(parts.joined(separator: "\0").utf8)).map { String(format: "%02x", $0) }
      .joined()
  }
  // GUI 与每个 MCP 子进程都读取同一文件。仅保存目标摘要、模式及临时范围。
  static func transaction(
    _ s: Server, root: URL? = nil, _ update: (inout Access) throws -> Void = { _ in }
  ) throws -> Access {
    let fm = FileManager.default
    let dir =
      root
      ?? fm.homeDirectoryForCurrentUser.appendingPathComponent(
        "Library/Application Support/" + Vault.service + "/Access")
    try fm.createDirectory(
      at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let lock = open(dir.appendingPathComponent("lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    guard lock >= 0 else { throw Problem("无法打开授权锁") }
    defer { close(lock) }
    guard flock(lock, LOCK_EX) == 0 else { throw Problem("授权状态忙") }
    let url = dir.appendingPathComponent(digest([s.id]) + ".json")
    let target = digest([s.id, s.host, s.port, s.user])
    var a: Access
    var fresh = false
    do { a = try JSONDecoder().decode(Access.self, from: Data(contentsOf: url)) } catch let e
      as CocoaError where e.code == .fileReadNoSuchFile
    {
      a = Access(target: target)
      fresh = true
    } catch { throw Problem("无法读取授权设置，已阻止执行") }
    guard [5, 15, 30].contains(a.minutes) else { throw Problem("无效授权时长") }
    let before = a
    if a.target != target {
      a.revoke()
      a.mode = .strict
      a.deployDirectory = nil
      a.target = target
    }
    try update(&a)
    if fresh || a != before { try JSONEncoder().encode(a).write(to: url, options: .atomic) }
    return a
  }
}
