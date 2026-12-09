#!/usr/bin/env bash
# Mandatory pre-release & pre-push security, secret, and privacy audit for MemPulse.
# Exits non-zero immediately if any secret, private key, local path, or personal identifier is found.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

IS_CI="${CI:-false}"
CHECK_DIST="false"
for arg in "$@"; do
    case "$arg" in
        --ci) IS_CI="true" ;;
        --check-dist) CHECK_DIST="true" ;;
    esac
done

FAILURES=0

fail() {
    echo "  [FAIL] $1" >&2
    FAILURES=$((FAILURES + 1))
}

pass() {
    echo "  [PASS] $1"
}

echo "============================================================"
echo " MemPulse Pre-Release Security & Privacy Audit"
echo "============================================================"

# Build regexes dynamically so this script does not contain literal secret prefixes
P_GH='gh''[pousr]_[A-Za-z0-9_]{20,}'
P_GHPAT='github_''pat_[A-Za-z0-9_]{20,}'
P_AWS='(AKIA|ASIA)[0-9A-Z]{16}'
P_GOOGLE='AI''za[0-9A-Za-z_-]{30,}'
P_OPENAI='sk''-[A-Za-z0-9_-]{20,}'
P_STRIPE='(sk|rk)_live_[A-Za-z0-9]{16,}'
P_SLACK='xox[baprs]-[A-Za-z0-9-]{10,}'
P_PRIVKEY='-----BEGIN (RSA |EC |DSA |OPENSSH |PGP )?PRIVATE ''KEY-----'
P_AUTHURL='https?://[A-Za-z0-9._-]+:[A-Za-z0-9._%+-]+@'
SECRET_REGEX="(${P_GH}|${P_GHPAT}|${P_AWS}|${P_GOOGLE}|${P_OPENAI}|${P_STRIPE}|${P_SLACK}|${P_PRIVKEY}|${P_AUTHURL})"

PERSONAL_EMAIL_REGEX='[A-Za-z0-9._%+-]+@(gmail|qq|163|126|icloud|outlook|hotmail|foxmail)\.com'
LOCAL_PATH_REGEX='/(Users|home)/[A-Za-z0-9._-]+/'

# ------------------------------------------------------------------
# 1. Forbidden / secret filenames in tracked or staged files
# ------------------------------------------------------------------
echo "[1/6] Checking tracked filenames for sensitive files..."
FORBIDDEN_FILES="$(git ls-files | grep -Ei '(^|/)\.env($|\.)|\.(pem|key|p12|pfx|jks|keystore|mobileprovision)$|(^|/)(id_rsa|id_ed25519|id_ecdsa)(\.pub)?$|(^|/)\.(netrc|npmrc|pypirc)$|credentials.*\.json$|service[-_]?account.*\.json$' || true)"
if [[ -n "$FORBIDDEN_FILES" ]]; then
    fail "Sensitive files tracked in git:"
    echo "$FORBIDDEN_FILES" >&2
else
    pass "No sensitive credential/key files tracked in git"
fi

# ------------------------------------------------------------------
# 2. High-confidence secret & API key scan (working tree + git history)
# ------------------------------------------------------------------
echo "[2/6] Scanning tracked files and full git history for secrets & private keys..."
TREE_SECRETS="$(git grep -nEI "$SECRET_REGEX" -- ':!Scripts/security_check.sh' || true)"
if [[ -n "$TREE_SECRETS" ]]; then
    fail "Potential secret/token detected in tracked files:"
    echo "$TREE_SECRETS" >&2
else
    pass "No secrets or private keys in tracked files"
fi

if git rev-parse --verify HEAD >/dev/null 2>&1; then
    HIST_SECRETS="$(git log -p --branches --tags -- ':!Scripts/security_check.sh' | grep -nEI "$SECRET_REGEX" || true)"
    if [[ -n "$HIST_SECRETS" ]]; then
        fail "Potential secret/token detected in git commit history!"
    else
        pass "No secrets or private keys in full git history"
    fi
fi

# ------------------------------------------------------------------
# 3. Local machine paths, username, hostname, and personal emails
# ------------------------------------------------------------------
echo "[3/6] Checking for local machine paths, username, hostname, and personal emails..."
PATH_LEAKS="$(git grep -nEI "$LOCAL_PATH_REGEX" -- ':!Scripts/security_check.sh' || true)"
if [[ -n "$PATH_LEAKS" ]]; then
    fail "Local home directory paths found in tracked files:"
    echo "$PATH_LEAKS" >&2
else
    pass "No local /Users/... or /home/... paths in tracked files"
fi

EMAIL_LEAKS="$(git grep -nEI "$PERSONAL_EMAIL_REGEX" -- ':!Scripts/security_check.sh' || true)"
if [[ -n "$EMAIL_LEAKS" ]]; then
    fail "Personal email address found in tracked files:"
    echo "$EMAIL_LEAKS" >&2
else
    pass "No personal email addresses in tracked files"
fi

if [[ "$IS_CI" != "true" ]]; then
    LOCAL_USER="$(id -un)"
    if [[ -n "$LOCAL_USER" && "${#LOCAL_USER}" -ge 3 && "$LOCAL_USER" != "root" && "$LOCAL_USER" != "runner" && "$LOCAL_USER" != "admin" ]]; then
        USER_LEAKS="$(git grep -nFi "$LOCAL_USER" -- ':!Scripts/security_check.sh' || true)"
        if [[ -n "$USER_LEAKS" ]]; then
            fail "Local macOS username '${LOCAL_USER}' found in tracked files:"
            echo "$USER_LEAKS" >&2
        else
            pass "Local macOS username not present in tracked files"
        fi

        if git rev-parse --verify HEAD >/dev/null 2>&1; then
            HIST_USER_LEAKS="$(git log -p --branches --tags -- ':!Scripts/security_check.sh' | grep -iF "$LOCAL_USER" || true)"
            if [[ -n "$HIST_USER_LEAKS" ]]; then
                fail "Local macOS username '${LOCAL_USER}' found in git history!"
            else
                pass "Local macOS username not present in git history"
            fi
        fi
    fi

    LOCAL_HOST="$(scutil --get LocalHostName 2>/dev/null || hostname -s 2>/dev/null || true)"
    if [[ -n "$LOCAL_HOST" && "${#LOCAL_HOST}" -ge 4 && "$LOCAL_HOST" != "localhost" && "$LOCAL_HOST" != "MacBook-Pro" && "$LOCAL_HOST" != "MacBook-Air" ]]; then
        HOST_LEAKS="$(git grep -nFi "$LOCAL_HOST" -- ':!Scripts/security_check.sh' || true)"
        if [[ -n "$HOST_LEAKS" ]]; then
            fail "Local machine hostname '${LOCAL_HOST}' found in tracked files:"
            echo "$HOST_LEAKS" >&2
        else
            pass "Local machine hostname not present in tracked files"
        fi
    fi
fi

# ------------------------------------------------------------------
# 4. Git commit author & committer email privacy check
# ------------------------------------------------------------------
echo "[4/6] Checking git commit metadata for personal email exposure..."
if git rev-parse --verify HEAD >/dev/null 2>&1; then
    COMMIT_EMAIL_LEAKS="$(git log --branches --tags --format='%h %ae %ce' | grep -Ei "$PERSONAL_EMAIL_REGEX" || true)"
    if [[ -n "$COMMIT_EMAIL_LEAKS" ]]; then
        fail "Personal email found in git commit metadata (use GitHub noreply email):"
        echo "$COMMIT_EMAIL_LEAKS" >&2
    else
        pass "Git commit metadata uses privacy-safe emails"
    fi
fi

# ------------------------------------------------------------------
# 5. Image asset metadata scan (docs/images/*.png)
# ------------------------------------------------------------------
echo "[5/6] Auditing image assets in docs/images/..."
IMG_LEAK="false"
if [[ -d "docs/images" ]]; then
    for img in docs/images/*.png; do
        [[ -f "$img" ]] || continue
        if strings "$img" | grep -qEi "(${LOCAL_PATH_REGEX}|${PERSONAL_EMAIL_REGEX}|${SECRET_REGEX})"; then
            fail "Sensitive string found inside image metadata: $img"
            IMG_LEAK="true"
        fi
    done
fi
if [[ "$IMG_LEAK" == "false" ]]; then
    pass "Image assets contain no embedded paths, emails, or secrets"
fi

# ------------------------------------------------------------------
# 6. Compiled release binary & bundle audit (if dist/MemPulse.app exists)
# ------------------------------------------------------------------
echo "[6/6] Checking compiled release bundle (if present)..."
if [[ "$CHECK_DIST" == "true" || -d "dist/MemPulse.app" ]]; then
    BIN="dist/MemPulse.app/Contents/MacOS/MemPulse"
    if [[ ! -f "$BIN" ]]; then
        fail "Release binary missing at $BIN"
    else
        BIN_LEAKS="$(strings "$BIN" | grep -Ei "(${SECRET_REGEX}|${LOCAL_PATH_REGEX}|${PERSONAL_EMAIL_REGEX})" | head -n 10 || true)"
        if [[ -n "$BIN_LEAKS" ]]; then
            fail "Sensitive strings or local build paths found in compiled binary:"
            echo "$BIN_LEAKS" >&2
        else
            pass "Compiled binary contains no secrets, emails, or local paths"
        fi

        if codesign --verify --deep --strict "dist/MemPulse.app" >/dev/null 2>&1; then
            pass "App bundle code signature verified"
        else
            fail "App bundle code signature verification failed"
        fi
    fi
else
    pass "Skipped dist/ bundle audit (not built yet)"
fi

echo "============================================================"
if [[ "$FAILURES" -gt 0 ]]; then
    echo " SECURITY AUDIT FAILED: ${FAILURES} issue(s) must be resolved before release!" >&2
    exit 1
fi
echo " SECURITY AUDIT PASSED: 0 leaks detected. Safe to publish."
echo "============================================================"
