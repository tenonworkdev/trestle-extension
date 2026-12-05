#!/usr/bin/env sh
# Standalone macOS/Linux installer for trestlectl (by Tenonwork)
# Usage: curl -fsSL https://raw.githubusercontent.com/tenonworkdev/trestle-extension/main/install.sh | sh

set -eu

REPO="${TRESTLE_RELEASE_REPO:-tenonworkdev/trestle-extension}"
TAG="${TRESTLE_RELEASE_TAG:-v0.1.0}"
TRESTLE_HOME="${TRESTLE_HOME:-$HOME/.trestle}"
BIN_DIR="$TRESTLE_HOME/bin"

OS="$(uname -s)"
ARCH="$(uname -m)"

case "${OS}:${ARCH}" in
  Darwin:arm64|Darwin:aarch64)
    ARTIFACT="trestlectl-aarch64-apple-darwin"
    ;;
  Darwin:x86_64)
    ARTIFACT="trestlectl-x86_64-apple-darwin"
    ;;
  Linux:x86_64|Linux:amd64)
    ARTIFACT="trestlectl-x86_64-unknown-linux-musl"
    ;;
  *)
    echo "Unsupported OS/arch: ${OS}:${ARCH}" >&2
    exit 1
    ;;
esac

BASE_URL="https://github.com/${REPO}/releases/download/${TAG}"
mkdir -p "$BIN_DIR"

TMP_BIN="${BIN_DIR}/${ARTIFACT}.tmp.$$"
TMP_SUMS="${BIN_DIR}/SHA256SUMS.txt.tmp.$$"
trap 'rm -f "$TMP_BIN" "$TMP_SUMS"' EXIT

fetch_with_retry() {
  url="$1"
  dest="$2"
  for attempt in 1 2 3 4 5; do
    if curl -fsSL "$url" -o "$dest"; then
      return 0
    fi
    if [ "$attempt" -lt 5 ]; then
      sleep "$((attempt * 2))"
    fi
  done
  echo "ERROR: Failed to download ${url} after 5 attempts." >&2
  return 1
}

echo "Downloading trestlectl (${TAG}) for ${OS}/${ARCH}..." >&2
fetch_with_retry "${BASE_URL}/SHA256SUMS.txt" "$TMP_SUMS"
fetch_with_retry "${BASE_URL}/${ARTIFACT}" "$TMP_BIN"

EXPECTED="$(grep " ${ARTIFACT}$" "$TMP_SUMS" | awk '{print $1}' | tr '[:upper:]' '[:lower:]')"
if [ -z "$EXPECTED" ]; then
  echo "SHA256SUMS.txt did not contain checksum for ${ARTIFACT}" >&2
  exit 1
fi

if command -v sha256sum >/dev/null 2>&1; then
  ACTUAL="$(sha256sum "$TMP_BIN" | awk '{print $1}' | tr '[:upper:]' '[:lower:]')"
elif command -v shasum >/dev/null 2>&1; then
  ACTUAL="$(shasum -a 256 "$TMP_BIN" | awk '{print $1}' | tr '[:upper:]' '[:lower:]')"
else
  echo "Neither sha256sum nor shasum found; cannot verify SHA-256." >&2
  exit 1
fi

if [ "$ACTUAL" != "$EXPECTED" ]; then
  echo "SHA-256 mismatch! Expected ${EXPECTED}, got ${ACTUAL}" >&2
  exit 1
fi

chmod +x "$TMP_BIN"
mv -f "$TMP_BIN" "${BIN_DIR}/trestlectl"

echo "Installed trestlectl to ${BIN_DIR}/trestlectl (SHA-256 verified)."
echo "Ensure ${BIN_DIR} is on your PATH: export PATH=\"${BIN_DIR}:\$PATH\""
"${BIN_DIR}/trestlectl" --version
