import Foundation

// 单次请求只有一个目标，调用方无法提供 shell 命令、跳过步骤或复用执行令牌。
struct ServerTask {
  struct Step {
    let label: String
    let command: String
  }
  let steps: [Step]
  let directory: String
  init(action: String, target: String, directory: String) throws {
    self.directory = directory
    guard target.wholeMatch(of: #/[A-Za-z0-9][A-Za-z0-9_.-]{0,126}/#) != nil,
      Operation.classify("docker logs --tail 1 " + target) != .blocked
    else { throw Problem("无效或敏感的目标名称") }
    switch action {
    case "start", "restart", "stop":
      guard directory.isEmpty else { throw Problem("容器任务不接受目录") }
      // 名称不存在时不能让 Docker 把它解释为其他容器的 ID 前缀。
      let exact =
        "test \"$(docker container inspect --format '{{.Name}}' \(target))\" = '/\(target)'"
      let expected = action == "stop" ? "false" : "true"
      steps = [
        Step(label: "检查容器", command: exact),
        Step(label: action, command: "\(exact) && docker \(action) \(target)"),
        Step(
          label: "核实运行状态",
          command:
            "\(exact) && test \"$(docker container inspect --format '{{.State.Running}}' \(target))\" = '\(expected)'"
        ),
      ]
    case "compose_update":
      guard Self.validDirectory(directory) else { throw Problem("仅支持指定部署目录下的 docker-compose.yml") }
      let cd =
        "cd '\(directory)' && test \"$(pwd -P)\" = '\(directory)' && test -f docker-compose.yml && test ! -L docker-compose.yml && "
      let compose = "docker compose -f ./docker-compose.yml"
      // 只备份编排文件和旧镜像 ID，不输出环境变量或完整 inspect 数据。
      let current = "cid=$(\(compose) ps -q \(target)) && test -n \"$cid\" && "
      let backup =
        "umask 077 && dest=$(mktemp -d .eb-backup.XXXXXXXX) && cp docker-compose.yml \"$dest/\" && docker inspect --format '{{.Image}}' \"$cid\" > \"$dest/image-id\" && echo \"$dest\""
      steps = [
        Step(label: "备份编排文件和旧镜像 ID", command: cd + current + backup),
        Step(label: "拉取镜像", command: cd + "\(compose) pull \(target)"),
        Step(
          label: "更新指定服务",
          command: cd + "\(compose) up -d --no-deps --no-build --pull never \(target)"),
        Step(
          label: "核实运行状态",
          command: cd + current
            + "test \"$(docker inspect --format '{{.State.Running}}' \"$cid\")\" = true"),
      ]
    default: throw Problem("不支持的任务类型")
    }
  }
  static func validDirectory(_ path: String) -> Bool {
    path.utf8.count <= 180
      && path.wholeMatch(
        of: #/\/(opt|srv|usr\/local\/docker)(\/[A-Za-z0-9][A-Za-z0-9_.-]{0,62}){1,5}/#) != nil
  }
  func run(initial: Access, check: () throws -> Access, perform: (String) throws -> (Int32, String))
    throws -> String
  {
    guard initial.mode == .trusted else { throw Problem("该服务器未启用信任 Agent，禁止批量执行") }
    guard directory.isEmpty || initial.deployDirectory == directory else {
      throw Problem("目标与已保存的可信 Compose 目录不符")
    }
    let start = ContinuousClock.now
    var report = [String]()
    for step in steps {
      do {
        let latest = try check()
        guard latest.mode == .trusted, latest.revision == initial.revision,
          latest.target == initial.target, latest.deployDirectory == initial.deployDirectory,
          start.duration(to: .now) < .seconds(480)
        else { throw Problem("任务已撤销或超时") }
        let (code, output) = try perform(step.command)
        guard code == 0 else { throw Problem("退出码 \(code)，\(output.prefix(1000))") }
        report.append(step.label + " ✓ " + String(output.prefix(500)))
      } catch {
        throw Problem(
          (report + [step.label + " 未完成：" + error.localizedDescription, "已停止后续步骤。请核查远端状态，禁止自动重试。"])
            .joined(separator: "\n"))
      }
    }
    return report.joined(separator: "\n")
  }
}

enum RemoteResult {
  static func filter(_ source: String) -> String {
    var key = false
    return source.components(separatedBy: .newlines).compactMap { line -> String? in
      let l = line.lowercased()
      if line.wholeMatch(of: #/[A-Za-z0-9+\/=]{60,}/#) != nil { return "[已隐藏编码行]" }
      if l.contains("begin") && l.contains("private key") { key = true }
      if key {
        if l.contains("end") && l.contains("private key") { key = false }
        return "[已隐藏密钥]"
      }
      if l.contains(
        #/password|passwd|\b(pwd|auth|sig|signature)\s*[:=]|eyj[a-z0-9_-]+\.[a-z0-9_-]+\.|authorization|cookie|token|secret|api[-_]?key|private[-_ ]?key|credential|bearer |jdbc:|:\/\/[^\s]+@|-----begin|access[-_]?key|密码|密钥/#
      ) {
        return "[已隐藏敏感行]"
      }
      return line.isEmpty ? nil : line
    }.joined(separator: "\n")
  }
  static func execute(_ s: Server, _ command: String) throws -> (Int32, String) {
    var data = Data()
    var truncated = false
    let status = try SSH.start(s, command: command) { d in
      let room = 32768 - data.count
      data.append(d.prefix(room))
      if d.count > room { truncated = true }
    }
    return (status, filter(String(decoding: data, as: UTF8.self)) + (truncated ? "\n输出已截断" : ""))
  }
}
