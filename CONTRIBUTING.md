# Contributing to MemPulse

Thank you for your interest in contributing to **MemPulse**!

## Development Setup

- macOS 14.0+ (Apple Silicon or Intel)
- Swift 5.10+ / Xcode Command Line Tools

```bash
git clone https://github.com/YOUR_USERNAME/MemPulse.git
cd MemPulse
swift test
./Scripts/build_app.sh
open dist/MemPulse.app
```

## Mandatory Pre-Release Security Audit

Every release and push **must** pass the automated security & privacy gate:

```bash
./Scripts/security_check.sh --check-dist
```

This gate automatically blocks publishing if it detects:
- Tracked credential/key files (`.env`, `.pem`, `.key`, SSH keys, `.netrc`, etc.)
- API keys, GitHub tokens, cloud credentials, or private keys in working files or full git history
- Local machine paths (`/Users/...`), local OS usernames, local hostnames, or personal emails in code, commits, images, or compiled binaries

## Versioning & Release Workflow

MemPulse follows [Semantic Versioning](https://semver.org/):
- `PATCH` (`1.0.x`): bug fixes, visual polish, localization fixes
- `MINOR` (`1.x.0`): backwards-compatible new features
- `MAJOR` (`x.0.0`): major architecture or UI overhauls

To publish a new release:
1. Update `CHANGELOG.md` with the new version section.
2. Run `./Scripts/release.sh <version>` (e.g., `./Scripts/release.sh 1.1.0`).
3. The script validates tests, updates `VERSION`, tags `v<version>`, pushes to GitHub, and triggers `.github/workflows/release.yml` to build and publish `.dmg`, `.zip`, and `SHA256SUMS.txt` so existing users receive the update automatically via MemPulse's built-in one-click updater.
