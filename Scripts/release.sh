#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

if [[ $# -lt 1 ]]; then
    echo "Usage: ./Scripts/release.sh <semver> [--no-push]" >&2
    echo "Example: ./Scripts/release.sh 1.1.0" >&2
    exit 1
fi

NEW_VERSION="$1"
NO_PUSH="${2:-}"

if [[ ! "$NEW_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]; then
    echo "ERROR: Version must follow SemVer (e.g. 1.0.1 or 1.1.0-beta.1), got: $NEW_VERSION" >&2
    exit 1
fi

TAG="v${NEW_VERSION}"
if git rev-parse "$TAG" >/dev/null 2>&1; then
    echo "ERROR: Git tag $TAG already exists." >&2
    exit 1
fi

echo "==> [1/6] Running mandatory pre-release security & privacy audit..."
"$ROOT_DIR/Scripts/security_check.sh"

echo "==> [2/6] Running test suite..."
TEST_SCRATCH="$(mktemp -d)"
trap 'rm -rf "$TEST_SCRATCH"' EXIT
if [[ -d "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing" ]]; then
    swift test --disable-index-store --scratch-path "$TEST_SCRATCH" -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
else
    swift test --disable-index-store --scratch-path "$TEST_SCRATCH"
fi

echo "==> [3/6] Updating VERSION to ${NEW_VERSION}..."
printf "%s\n" "$NEW_VERSION" > "$ROOT_DIR/VERSION"

echo "==> [4/6] Building release artifacts..."
"$ROOT_DIR/Scripts/build_app.sh"

echo "==> [5/6] Auditing compiled release bundle before publish..."
"$ROOT_DIR/Scripts/security_check.sh" --check-dist

echo "==> [6/6] Creating release commit and tag ${TAG}..."
git add VERSION CHANGELOG.md 2>/dev/null || git add VERSION
if ! git diff --cached --quiet; then
    git commit -m "chore(release): ${TAG}"
fi
git tag -a "$TAG" -m "Release ${TAG}"

if [[ "$NO_PUSH" != "--no-push" ]]; then
    echo "==> Pushing main and tag ${TAG} to origin..."
    git push origin HEAD
    git push origin "$TAG"

    if command -v gh >/dev/null 2>&1; then
        echo "==> Creating GitHub Release ${TAG} via gh CLI..."
        ARCH="$(uname -m)"
        gh release create "$TAG" \
            "dist/MemPulse-${NEW_VERSION}-${ARCH}.dmg" \
            "dist/MemPulse-${NEW_VERSION}-${ARCH}.zip" \
            "dist/SHA256SUMS.txt" \
            --title "MemPulse ${TAG}" \
            --generate-notes
    else
        echo "==> Tag ${TAG} pushed! GitHub Actions (.github/workflows/release.yml) will publish the Release automatically."
    fi
fi

echo "Release ${TAG} complete!"
