#!/bin/sh
# Installer for the `bridge` binary (macOS/Linux). Fetches a public GitHub release asset
# (or private fork with BRIDGE_GITHUB_TOKEN), verifies SHA-256, installs it, and runs
# `bridge init --non-interactive "$@"`.
# Env: BRIDGE_VERSION (default: latest), BRIDGE_INSTALL_DIR, BRIDGE_NO_PATH_UPDATE=1,
#      BRIDGE_GITHUB_TOKEN / GITHUB_TOKEN (optional).
set -eu

REPO="${BRIDGE_RELEASE_REPO:-Semporchothi-s/Bridge-cli}"
API="${BRIDGE_API_URL:-https://api.github.com}"
DEST="${BRIDGE_INSTALL_DIR:-$HOME/.local/bin}"
VERSION="${BRIDGE_VERSION:-latest}"

# ---- RELEASE ASSET NAMING (must match bridge/crates/bridge/src/update/assets.rs) ----
case "$(uname -s)/$(uname -m)" in
  Darwin/arm64 | Darwin/aarch64) TRIPLE=aarch64-apple-darwin ;;
  Darwin/x86_64) TRIPLE=x86_64-apple-darwin ;;
  Linux/x86_64 | Linux/amd64) TRIPLE=x86_64-unknown-linux-gnu ;;
  *) echo "unsupported platform: $(uname -s)/$(uname -m)" >&2; exit 1 ;;
esac
ARCHIVE="bridge-$TRIPLE.tar.gz"
CHECKSUM="$ARCHIVE.sha256"
SUMS="SHA256SUMS"
# -------------------------------------------------------------------------------------

die() { echo "install: $*" >&2; exit 1; }
case "$API" in
  https://*) ;;
  http://127.0.0.1:* | http://localhost:*) [ -n "${BRIDGE_INSTALL_TEST:-}" ] || die "refusing non-HTTPS API url" ;;
  *) die "refusing non-HTTPS API url" ;;
esac
command -v curl >/dev/null 2>&1 || die "curl is required"
command -v tar >/dev/null 2>&1 || die "tar is required"

TOKEN="${BRIDGE_GITHUB_TOKEN:-${GITHUB_TOKEN:-}}"
if [ -n "$TOKEN" ]; then
  case "$TOKEN" in
    *[!a-zA-Z0-9_.-]*)
      case "$TOKEN" in
        *\"* | *'
'*) die "invalid characters in GitHub token" ;;
      esac
      ;;
  esac
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT INT TERM
chmod 700 "$WORK"

# api <accept> <out> <url>: sends Authorization via curl stdin config only when TOKEN is set.
# Redirects are NOT followed, so any Authorization header never reaches the CDN.
api() {
  if [ -n "$TOKEN" ]; then
    printf 'header = "Authorization: Bearer %s"\n' "$TOKEN" |
      curl -sS -K - -D "$WORK/headers" -H "Accept: $1" -H "X-GitHub-Api-Version: 2022-11-28" \
        -o "$2" -w '%{http_code} %{redirect_url}' "$3"
  else
    curl -sS -D "$WORK/headers" -H "Accept: $1" -H "X-GitHub-Api-Version: 2022-11-28" \
      -o "$2" -w '%{http_code} %{redirect_url}' "$3"
  fi
}

check_rate_limit() {
  if [ "$1" = "403" ] && [ -f "$WORK/headers" ] && grep -qi '^x-ratelimit-remaining: *0' "$WORK/headers"; then
    die "GitHub rate limit reached; try again later or set GITHUB_TOKEN"
  fi
}

fetch_asset() { # <asset name> <out file>
  id="$(awk -v want="$1" '
    /"url": *"[^"]*\/releases\/assets\/[0-9]+"/ { u = $0; sub(/.*\/assets\//, "", u); sub(/".*/, "", u) }
    /^ *"name": *"/ { n = $0; sub(/^ *"name": *"/, "", n); sub(/".*/, "", n); if (n == want) { print u; exit } }
  ' "$WORK/release.json")"
  [ -n "$id" ] || return 1
  out="$(api application/octet-stream "$2" "$API/repos/$REPO/releases/assets/$id")" || die "download of $1 failed"
  code="${out%% *}"; loc="${out#* }"
  case "$code" in
    200) ;;
    301 | 302 | 303 | 307 | 308)
      case "$loc" in
        https://*) curl -sS -f --proto =https -o "$2" "$loc" || die "CDN download of $1 failed" ;;
        http://127.0.0.1:* | http://localhost:*)
          [ -n "${BRIDGE_INSTALL_TEST:-}" ] || die "refusing non-HTTPS redirect for $1"
          curl -sS -f -o "$2" "$loc" || die "CDN download of $1 failed"
          ;;
        *) die "refusing non-HTTPS redirect for $1" ;;
      esac
      ;; # no auth header
    *)
      check_rate_limit "$code"
      die "GitHub returned HTTP $code for $1 from $REPO"
      ;;
  esac
}

if [ "$VERSION" = "latest" ]; then
  REL_URL="$API/repos/$REPO/releases/latest"
else
  REL_URL="$API/repos/$REPO/releases/tags/$VERSION"
fi

out="$(api application/vnd.github+json "$WORK/release.json" "$REL_URL")" || die "cannot reach $API"
code="${out%% *}"
case "$code" in
  200) ;;
  *)
    check_rate_limit "$code"
    die "GitHub returned HTTP $code for $REPO ($VERSION)"
    ;;
esac

fetch_asset "$ARCHIVE" "$WORK/$ARCHIVE" || die "release has no asset $ARCHIVE"
if fetch_asset "$CHECKSUM" "$WORK/$CHECKSUM"; then
  EXPECTED="$(awk 'NR==1{print $1}' "$WORK/$CHECKSUM")"
elif fetch_asset "$SUMS" "$WORK/$SUMS"; then
  EXPECTED="$(awk -v n="$ARCHIVE" '$2==n || $2=="*"n {print $1; exit}' "$WORK/$SUMS")"
else
  die "release has neither $CHECKSUM nor $SUMS"
fi
if command -v sha256sum >/dev/null 2>&1; then ACTUAL="$(sha256sum "$WORK/$ARCHIVE" | awk '{print $1}')"
else ACTUAL="$(shasum -a 256 "$WORK/$ARCHIVE" | awk '{print $1}')"; fi
[ -n "$EXPECTED" ] && [ "$EXPECTED" = "$ACTUAL" ] || die "SHA-256 mismatch for $ARCHIVE; aborting"

mkdir "$WORK/x"
tar -xzf "$WORK/$ARCHIVE" -C "$WORK/x"
BIN="$(find "$WORK/x" -type f -name bridge | head -n 1)"
[ -n "$BIN" ] || die "archive contains no bridge executable"
mkdir -p "$DEST"
cp "$BIN" "$DEST/bridge.new" && chmod 755 "$DEST/bridge.new" && mv -f "$DEST/bridge.new" "$DEST/bridge"
echo "installed $DEST/bridge"
add_to_path() {
  [ -z "${BRIDGE_NO_PATH_UPDATE:-}" ] && [ -n "${HOME:-}" ] || return 0
  case "$DEST" in
    *\'* | *\"* | *'
'*) die "refusing unsafe install dir for PATH update: $DEST" ;;
  esac
  case "$(basename "${SHELL:-}")" in
    zsh)
      rc="$HOME/.zshrc"
      line="export PATH='$DEST':\"\$PATH\""
      ;;
    bash)
      if [ "$(uname -s)" = "Darwin" ] && { [ -f "$HOME/.bash_profile" ] || [ ! -f "$HOME/.bashrc" ]; }; then
        rc="$HOME/.bash_profile"
      else
        rc="$HOME/.bashrc"
      fi
      line="export PATH='$DEST':\"\$PATH\""
      ;;
    fish)
      rc="$HOME/.config/fish/config.fish"
      line="fish_add_path '$DEST'"
      ;;
    *)
      rc="$HOME/.profile"
      line="export PATH='$DEST':\"\$PATH\""
      ;;
  esac
  if [ -f "$rc" ] && grep -F "$DEST" "$rc" >/dev/null 2>&1; then
    echo "$DEST is already in $rc (restart your shell or run: export PATH='$DEST':\"\$PATH\")"
    return 0
  fi
  mkdir -p "$(dirname "$rc")"
  printf '\n# added by bridge installer\n%s\n' "$line" >> "$rc"
  echo "added $DEST to $rc (restart your shell or run: export PATH='$DEST':\"\$PATH\")"
}

case ":$PATH:" in
  *":$DEST:"*) ;;
  *)
    add_to_path || echo "add to PATH: export PATH=\"$DEST:\$PATH\""
    ;;
esac

if [ -n "$TOKEN" ]; then
  BRIDGE_GITHUB_TOKEN="$TOKEN" "$DEST/bridge" init --non-interactive "$@"
else
  "$DEST/bridge" init --non-interactive "$@"
fi
echo "run: bridge"
