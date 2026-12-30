#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
let root=URL(fileURLWithPath:CommandLine.arguments[1])
let now=Date()
var server=Server(id:"lab",name:"demo",host:"demo.example",user:"admin",password:"mock")
var state=try Access.transaction(server,root:root)
for c in Operation.metricsCommands{precondition(state.permits(.classify(c)))}
let logs=Operation.classify("docker logs --tail 10 web")
precondition(!state.permits(logs))
state=try Access.transaction(server,root:root){$0.grant(logs,at:now)}
precondition(state.permits(.classify("docker logs --tail=200 web"),at:now.addingTimeInterval(1799)))
precondition(!state.permits(logs,at:now.addingTimeInterval(1800)))
for cmd in ["docker logs --tail 201 web","docker logs --tail 10 web2","docker compose logs --tail 1 web","docker logs --tail 10 web | head","docker restart web","uptime; reboot","uptime\n","df -h > file","docker ps $(date)","docker ps -a --no-trunc","docker logs --tail 10 web && uptime","time","sudo uptime"] {precondition(!state.permits(.classify(cmd)),cmd)}
for cmd in ["env","cat .env","docker  inspect lab","docker logs --tail 1 token-service","cat ~/.ssh/config","uptime\u{202e}"]{precondition(Operation.classify(cmd) == .blocked,cmd)}
precondition(Operation.classify("rm -r demo") == .dangerous)
precondition(Operation.classify("docker restart web") == .manual)
var other=server;other.id="other"
let isolated=try Access.transaction(other,root:root)
precondition(!isolated.permits(logs))
other=server;other.port="2222"
let changed=try Access.transaction(other,root:root)
precondition(!changed.permits(logs) && changed.revision != state.revision)
state=try Access.transaction(server,root:root){$0.mode = .strict;$0.grant(logs)}
precondition(!state.permits(.metrics) && !state.permits(logs))
state=try Access.transaction(server,root:root){$0.mode = .temporary;$0.minutes=5;$0.grant(.metrics,at:now)}
precondition(state.permits(.metrics,at:now) && !state.permits(.metrics,at:now.addingTimeInterval(300)))
_=try Access.transaction(server,root:root){$0.revoke()}
let revoked=try Access.transaction(server,root:root)
precondition(!revoked.permits(.metrics) && revoked.revision != state.revision)
try Data("broken".utf8).write(to:root.appendingPathComponent(Access.digest([server.id])+".json"))
precondition((try? Access.transaction(server,root:root)) == nil)
print("Access checks passed")
SWIFT
swiftc Store.swift Access.swift "$tmp/main.swift" -o "$tmp/check"
"$tmp/check" "$tmp/access"
