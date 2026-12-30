#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
sed '/^enum Vault/,$d' Store.swift > "$tmp/main.swift"
cat >> "$tmp/main.swift" <<'SWIFT'
enum Vault{
 static var rows=[String:Server]()
 static func list()throws->[Server]{Array(rows.values)}
 static func read(_ id:String)throws->Server{rows[id]!}
 static func save(_ s:Server)throws{rows[s.id]=s}
 static func check(_ status:OSStatus)throws{fatalError()}
}
SWIFT
sed '/^struct TransferView/,$d' Transfer.swift >> "$tmp/main.swift"
cat >> "$tmp/main.swift" <<'SWIFT'
let url=URL(fileURLWithPath:CommandLine.arguments[1])
let phrase=UUID().uuidString
for i in 1...4{try Vault.save(Server(id:"demo\(i)",name:"测试",host:"localhost",user:"demo",password:UUID().uuidString))}
let before=Vault.rows
try Transfer.export(url,phrase)
Vault.rows=[:]
print(try Transfer.restore(url,phrase))
precondition(Vault.rows==before)
print(try Transfer.restore(url,phrase))
precondition(Vault.rows==before)
SWIFT
swiftc "$tmp/main.swift" -o "$tmp/test"
"$tmp/test" "$tmp/mock.ebvault"
