# Security Policy

## Supported Versions

| Version | Supported |
| :--- | :---: |
| `1.x` (Latest Release) | ✅ |
| `< 1.0` | ❌ |

## Security Architecture

MemPulse is designed around strict least privilege:
- **Zero privileged background daemons**: MemPulse runs as a standard unprivileged user application.
- **Optional Passwordless Deep Purge**: Only when explicitly authorized once by the user via Touch ID / admin password, MemPulse validates a drop-in rule with `/usr/sbin/visudo -cf` before writing `/etc/sudoers.d/mempulse-purge` (`0440 root:wheel`), strictly permitting only the Apple-signed `/usr/sbin/purge ""` binary with no arguments. Users can revoke this rule in one click inside **Preferences**.
- **Verified Built-in Updates**: In-app updates check `SHA256SUMS.txt` using `CryptoKit.SHA256` and validate bundle code signatures (`codesign --verify --deep --strict`) before atomically replacing the app bundle.

## Reporting a Vulnerability

If you discover a security vulnerability in MemPulse, please **do not** open a public issue with exploit details. Instead:

1. Use GitHub's **Private Vulnerability Reporting** (Security → Advisories → Report a vulnerability) on this repository; or
2. Open a minimal issue requesting a private security contact without disclosing sensitive reproduction details.

We will acknowledge reports within 48 hours and work to publish a verified patch promptly.
