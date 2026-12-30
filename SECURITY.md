# Security

Please report security issues privately through [GitHub Security Advisories](https://github.com/mqc77/EBServer/security/advisories/new). Do not attach real credentials, vaults, recovery codes, SSH logs or host inventories.

- The login Keychain stores each connection as a generic password item. Alias and display name are visible metadata. The app explicitly disables item synchronization.
- Encrypted exports use AES-256-GCM with a random 16-byte salt and PBKDF2-HMAC-SHA256 (600,000 iterations). Keep the passphrase separate. Anyone with both can recover the entire inventory.
- SSH requires a trusted host key. Passwords are passed to Expect through a pipe. Do not put secrets in remote commands or arguments.
- Only connect trusted MCP clients. Test calls initiate network connections. Command approval applies to the MCP tool only. Local processes with shell access can invoke the CLI directly. Use a least-privileged remote account.
- Command output is untrusted, may contain secrets and may be sent to a model. A timeout does not guarantee the remote process stopped.
