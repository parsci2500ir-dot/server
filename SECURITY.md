# Security Policy

## Supported Versions

| Version | Supported          |
| ------- | ------------------ |
| 3.x     | :white_check_mark: |
| 2.x     | :x:                |
| < 2.0   | :x:                |

## Reporting a Vulnerability

Please **do not** open a public issue for security vulnerabilities.

Instead:
1. Email or message the repository owner privately.
2. Or create a private security advisory on GitHub if available.

Include:
- Description of the issue
- Steps to reproduce
- Potential impact
- Suggested fix (if any)

We aim to respond within 7 days and will coordinate disclosure.

## Security Design Principles

- Least privilege (socket-proxy, no-new-privileges, resource limits)
- Fail-closed firewall (nftables policy drop + atomic apply)
- External access only via Tailscale
- Internal TLS with private CA
- Controlled updates (Diun notifies, human applies)
- Nightly restic backups with integrity checks
