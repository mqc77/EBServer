import Foundation

enum SSH {
  // 密码只经匿名管道传入。本机 SSH 验证主机后才会出现指定的密码提示。
  static let program = #"""
    set timeout 15
    log_user 0
    fconfigure stdin -encoding utf-8
    if {[gets stdin secret] < 1} {exit 71}
    set target "$env(EB_USER)@$env(EB_HOST)"
    set port $env(EB_PORT)
    set cmd $env(EB_CMD)
    unset env(EB_CMD)
    spawn -noecho /usr/bin/ssh -F /dev/null -T -o StrictHostKeyChecking=yes -o UpdateHostKeys=no -o PreferredAuthentications=password -o NumberOfPasswordPrompts=1 -o ConnectionAttempts=1 -o ConnectTimeout=8 -o ServerAliveInterval=15 -o ServerAliveCountMax=2 -p $port $target $cmd
    set prompt "$target's password: "
    expect {
      -exact $prompt {send -- "$secret\r"; unset secret}
      -exact "Host key verification failed" {exit 72}
      timeout {exit 73}
      eof {exit 74}
    }
    if {$env(EB_MODE) eq "connect"} {
      set timeout 90
      log_user 1
    } else {set timeout 12}
    expect {
      timeout {exit 73}
      eof {set result [wait];exit [lindex $result 3]}
    }
    """#
  static func run(_ id: String, command: String? = nil) throws -> Int32 {
    return try start(Vault.read(id), command: command)
  }
  static func start(_ s: Server, command: String?, capture: ((Data) -> Void)? = nil) throws -> Int32
  {
    let p = Process()
    let pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/expect")
    p.arguments = ["-N", "-n", "-c", program]
    p.environment = [
      "PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory(), "LC_ALL": "C", "EB_HOST": s.host,
      "EB_PORT": s.port, "EB_USER": s.user, "EB_CMD": command ?? "true",
      "EB_MODE": command == nil ? "test" : "connect",
    ]
    p.standardInput = pipe
    let out = Pipe()
    if capture != nil {
      p.standardOutput = out
      p.standardError = FileHandle.nullDevice
    }
    try p.run()
    try pipe.fileHandleForWriting.write(contentsOf: Data((s.password + "\n").utf8))
    try pipe.fileHandleForWriting.close()
    if let capture {
      while true {
        let d = out.fileHandleForReading.availableData
        if d.isEmpty { break }
        capture(d)
      }
    }
    p.waitUntilExit()
    if command == nil && p.terminationStatus != 0 {
      throw Problem(
        [72: "主机指纹未验证或已变更，请先核实。", 73: "连接超时", 74: "连接失败，请检查网络及 SSH 认证方式。"][Int(p.terminationStatus)]
          ?? "认证或远程测试失败（\(p.terminationStatus)）")
    }
    return p.terminationStatus
  }
}
