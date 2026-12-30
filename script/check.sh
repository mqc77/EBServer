#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
bin=build/EBServer.app/Contents/MacOS/EBServer
"$bin" selftest
"$bin" mcp <<'JSON' | python3 -c '
import json,sys
r=[json.loads(line) for line in sys.stdin]
assert len(r)==3 and r[0]["result"]["serverInfo"]["name"]=="eb-server"
assert {t["name"] for t in r[1]["result"]["tools"]}=={"server_list","server_exec","server_test","server_task"}
assert r[2]["result"]["isError"]
print("MCP smoke test passed")
'
{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}
{"jsonrpc":"2.0","id":2,"method":"tools/list"}
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"server_exec","arguments":{"id":"demo","command":"\n"}}}
JSON
