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
precondition(Access().mode == .smart)
var trust=Access()
trust.mode = .trusted
for cmd in ["docker logs --tail 100 nginx","ls -l /opt/demo","ss -lnt","df -h /"]{precondition(trust.permits(.classify(cmd)))}
for cmd in ["ls -l /opt/../etc","docker logs --tail 500 web","docker logs --tail 10 web; uptime","cat .env","docker restart web","chmod 700 dir","ls /srv && uptime"]{precondition(!trust.permits(.classify(cmd)))}
for target in ["--all","web;date","web api","../web","web\n","secret"]{precondition((try? ServerTask(action:"restart",target:target,directory:""))==nil)}
for dir in ["/opt/../srv","/tmp/demo","/srv/foo;ls","/srv/demo/","/opt"]{precondition(!ServerTask.validDirectory(dir))}
precondition((try? ServerTask(action:"delete",target:"web",directory:""))==nil)
let update=try ServerTask(action:"compose_update",target:"web",directory:"/srv/demo")
var n=0
func exec(_ c:String)->(Int32,String){n+=1;return (0,"ok")}
precondition((try? update.run(initial:trust,check:{trust},perform:exec))==nil && n==0)
trust.deployDirectory="/srv/demo"
for mode in [Access.Mode.strict,.smart,.temporary]{
 var other=trust;other.mode=mode
 precondition((try? update.run(initial:other,check:{other},perform:exec))==nil && n==0)
}
_=try update.run(initial:trust,check:{trust},perform:exec)
precondition(n==4)
n=0
precondition((try? update.run(initial:trust,check:{var a=trust;if n==1{a.revoke()};return a},perform:exec))==nil && n==1)
n=0
precondition((try? update.run(initial:trust,check:{trust},perform:{_ in n+=1;return (n==2 ? 73:0,"")}))==nil && n==2)
for action in ["start","stop","restart"]{
 let t=try ServerTask(action:action,target:"web",directory:"")
 n=0;_=try t.run(initial:trust,check:{trust},perform:exec);precondition(n==3)
}
for secret in ["AUTH=mock","PWD=mock","?sig=mock","Authorization: Bearer mock","password=mock","postgres://u:mock@host","-----BEGIN PRIVATE KEY-----\nmock\n-----END PRIVATE KEY-----"]{precondition(!RemoteResult.filter(secret).contains("mock"))}
print("Access and one-shot task checks passed")
SWIFT
swiftc Store.swift Access.swift ServerTask.swift SSH.swift "$tmp/main.swift" -o "$tmp/check"
"$tmp/check" "$tmp/access"
