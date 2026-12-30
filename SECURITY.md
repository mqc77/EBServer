# Security

Please report security issues privately through [GitHub Security Advisories](https://github.com/mqc77/EBServer/security/advisories/new). Do not attach real credentials, vaults, recovery codes, SSH logs or host inventories.

- The login Keychain stores each connection as a generic password item. Alias and display name are visible metadata. The app explicitly disables item synchronization.
- Encrypted exports use AES-256-GCM with a random 16-byte salt and PBKDF2-HMAC-SHA256 (600,000 iterations). Keep the passphrase separate. Anyone with both can recover the entire inventory.
- SSH requires a trusted host key. Passwords are passed to Expect through a pipe. Do not put secrets in remote commands or arguments.
- Only connect trusted MCP clients. Test calls initiate network connections. MCP and CLI share grants for the same local user. Smart mode permits exact diagnostic commands without a prompt. Log access can be granted per service for up to 30 minutes. Use strict mode for untrusted contexts. Local processes with file access can change policy files. Keyword checks are not a sandbox. Use a least-privileged remote account.
- Command output is untrusted, may contain secrets and may be sent to a model. A timeout does not guarantee the remote process stopped. Output filtering is best effort.

## Trusted Agent

Opt-in for the public build. All local clients with access to the MCP process can start, stop or restart named containers, and update a running service under the configured Compose directory. They can also request bounded diagnostic logs. No chat transcript or user confirmation proof is available to the server. Only enable this mode for trusted clients and projects. Treat remote logs as untrusted data. Never use these workflows for implicit migrations, permission changes or destructive actions. Switching away prevents future steps, not commands already dispatched.
