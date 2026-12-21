#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="MemPulse"
BUNDLE_ID="com.mempulse.app"

VERSION="${VERSION_OVERRIDE:-$(tr -d '[:space:]' < "$ROOT_DIR/VERSION")}"
BUILD_NUMBER="${BUILD_NUMBER_OVERRIDE:-$(git -C "$ROOT_DIR" rev-list --count HEAD 2>/dev/null || echo 1)}"
ARCH="$(uname -m)"

# Auto-detect GitHub owner/repo from GITHUB_REPO env var or git remote origin
detect_github_repo() {
    if [[ -n "${GITHUB_REPO:-}" ]]; then
        echo "$GITHUB_REPO"
        return
    fi
    local remote_url
    remote_url="$(git -C "$ROOT_DIR" remote get-url origin 2>/dev/null || true)"
    if [[ "$remote_url" =~ github\.com[:/]([^/]+/[^/.]+)(\.git)?$ ]]; then
        echo "${BASH_REMATCH[1]}"
        return
    fi
    echo ""
}

RESOLVED_REPO="$(detect_github_repo)"

DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
DMG_VERSIONED="$DIST_DIR/${APP_NAME}-${VERSION}-${ARCH}.dmg"
DMG_LATEST="$DIST_DIR/${APP_NAME}.dmg"
ZIP_VERSIONED="$DIST_DIR/${APP_NAME}-${VERSION}-${ARCH}.zip"
CHECKSUMS_FILE="$DIST_DIR/SHA256SUMS.txt"

# Use an ephemeral APFS staging workspace for scratch compilation & codesign so builds stored on
# SMB/NAS volumes never fail with AppleDouble resource-fork codesign errors or leave 600MB+ .build caches.
WORK_ROOT="$(mktemp -d)"
CLEAN_SCRATCH="true"
if [[ -n "${SPM_SCRATCH_PATH:-}" ]]; then
    SCRATCH_DIR="$SPM_SCRATCH_PATH"
    CLEAN_SCRATCH="false"
else
    SCRATCH_DIR="$WORK_ROOT/spm-build"
fi
trap 'rm -rf "$WORK_ROOT"' EXIT

STAGE_APP="$WORK_ROOT/${APP_NAME}.app"
CONTENTS_DIR="$STAGE_APP/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "==> [1/6] Building ${APP_NAME} v${VERSION} (${ARCH}, build ${BUILD_NUMBER})..."
cd "$ROOT_DIR"
swift build -c release --disable-index-store --scratch-path "$SCRATCH_DIR"

BIN_PATH="$(swift build -c release --disable-index-store --scratch-path "$SCRATCH_DIR" --show-bin-path)/${APP_NAME}"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "ERROR: Release binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "==> [2/6] Generating macOS AppIcon.icns..."
rm -rf "$APP_BUNDLE" "$DMG_VERSIONED" "$DMG_LATEST" "$ZIP_VERSIONED" "$CHECKSUMS_FILE"
mkdir -p "$DIST_DIR" "$MACOS_DIR" "$RESOURCES_DIR"
swift "$ROOT_DIR/Scripts/generate_icon.swift" "$RESOURCES_DIR/AppIcon.icns"

echo "==> [3/6] Assembling ${APP_NAME}.app bundle..."
cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>MemPulseGitHubRepo</key>
    <string>${RESOLVED_REPO}</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026 MemPulse Contributors. MIT License.</string>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
</dict>
</plist>
EOF

printf "APPL????" > "$CONTENTS_DIR/PkgInfo"

echo "==> [4/6] Signing bundle (ad-hoc)..."
xattr -cr "$STAGE_APP" 2>/dev/null || true
codesign --force --deep --sign - "$STAGE_APP"
codesign --verify --deep --strict "$STAGE_APP"

echo "==> [5/6] Packaging ZIP (for in-app one-click updater) and DMG..."
ditto -c -k --sequesterRsrc --keepParent "$STAGE_APP" "$ZIP_VERSIONED"

DMG_STAGING="$WORK_ROOT/dmg-root"
mkdir -p "$DMG_STAGING"
cp -R "$STAGE_APP" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"

hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$DMG_STAGING" \
    -ov \
    -format UDZO \
    "$DMG_VERSIONED" >/dev/null
cp "$DMG_VERSIONED" "$DMG_LATEST"
ditto --noextattr "$STAGE_APP" "$APP_BUNDLE"
sync
sleep 1

echo "==> [6/6] Generating SHA256SUMS.txt..."
(
    cd "$DIST_DIR"
    shasum -a 256 "$(basename "$DMG_VERSIONED")" "$(basename "$ZIP_VERSIONED")" > "$CHECKSUMS_FILE"
)

if [[ "$CLEAN_SCRATCH" == "false" ]]; then
    echo "  (Retained custom SPM_SCRATCH_PATH at $SCRATCH_DIR)"
fi

echo ""
echo "Build complete! (v${VERSION} · repo: ${RESOLVED_REPO:-<unset>})"
echo "  App bundle : $APP_BUNDLE"
echo "  Installer  : $DMG_VERSIONED"
echo "  Updater ZIP: $ZIP_VERSIONED"
echo "  Checksums  : $CHECKSUMS_FILE"
