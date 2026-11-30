#!/bin/bash
# Deploy browser.irondivi.com static page and vVERSION packages to shuler-cpanel
# (/home/shuler/public_html/browser.irondivi.com, public DNS 50.28.39.45), preserving
# cPanel .htaccess/.well-known/php.ini files and existing downloads history.
# Usage: site/deploy/deploy-cpanel.sh [--dry-run]
set -euo pipefail

HOST="${CPANEL_HOST:-shuler-cpanel}"
SITE=browser.irondivi.com
ROOT=/home/shuler/public_html/$SITE
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DRY=""
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY="--dry-run" ;;
    *) echo "unknown argument: $arg" >&2; exit 2 ;;
  esac
done

VERSION=$(node -p "require('$REPO/package.json').version")
PKG="$REPO/packages"
[[ -f "$PKG/SHA256SUMS-v$VERSION" ]] || { echo "no packages for v$VERSION: run node scripts/package.js" >&2; exit 1; }
REL=$(node -p "require('$PKG/releases.json').version")
[[ "$REL" == "$VERSION" ]] || { echo "packages/releases.json is v$REL, package.json is v$VERSION" >&2; exit 1; }
"$REPO/scripts/verify-release.sh" "$PKG" "$VERSION"

LOCAL=$(mktemp -d)
trap 'rm -rf "$LOCAL"' EXIT
MANIFEST=.site-sha256
rsync -a --exclude deploy --exclude '.DS_Store' "$REPO/site/" "$LOCAL/"
mkdir -p "$LOCAL/downloads"
cp "$PKG"/irondivi-wallet-*-v"$VERSION".* "$PKG/SHA256SUMS-v$VERSION" "$PKG/SHA256SUMS-v$VERSION.sig" "$PKG/releases.json" "$LOCAL/downloads/"
find "$LOCAL" -mindepth 1 -type d -exec chmod 755 {} +
find "$LOCAL" -type f -exec chmod 644 {} +
(cd "$LOCAL" && find . -type f ! -name "$MANIFEST" -print0 | LC_ALL=C sort -z | xargs -0 shasum -a 256 > "$MANIFEST")

[[ -n "$DRY" ]] && { echo "dry run: cpanel site staged in $LOCAL; nothing changed on $HOST"; exit 0; }

STAGE=$(ssh -o BatchMode=yes "$HOST" 'mktemp -d "$HOME/.stage-browser-irondivi.XXXXXXXXXX"')
[[ "$STAGE" == /home/shuler/.stage-browser-irondivi.* ]] || { echo "unexpected stage directory on $HOST: $STAGE" >&2; exit 1; }
trap 'rm -rf "$LOCAL"; ssh -o BatchMode=yes "$HOST" "rm -rf \"$STAGE\""' EXIT
rsync -rlc --delete "$LOCAL/" "$HOST:$STAGE/"

ssh -o BatchMode=yes "$HOST" "SITE=$SITE ROOT=$ROOT STAGE=$STAGE VERSION=$VERSION MANIFEST=$MANIFEST bash -s" <<'REMOTE_CPANEL'
set -euo pipefail
stamp=$(date +%Y%m%d-%H%M%S)
[ -d "$STAGE" ] && [ ! -L "$STAGE" ] || { echo "$STAGE is not a directory" >&2; exit 1; }
[ "$(stat -c '%u %a' "$STAGE")" = "$(id -u) 700" ] || { echo "$STAGE is not ours alone" >&2; exit 1; }
if find "$STAGE" -type l | grep -q .; then echo "$STAGE holds a symlink" >&2; exit 1; fi
(cd "$STAGE" && sha256sum -c --quiet "$MANIFEST")

# Lightweight rollback backup of site pages, .htaccess, and releases.json (without duplicating ~70 MB of immutable old zips)
mkdir -p "$HOME/.backups/$SITE-$stamp/downloads"
rsync -a --exclude '/downloads/*.zip' --exclude '/downloads/*.xpi' "$ROOT/" "$HOME/.backups/$SITE-$stamp/"

# Replace page files while preserving cPanel-managed files and downloads/
rsync -rlc --delete \
  --exclude '/downloads/' \
  --exclude "/$MANIFEST" \
  --exclude '/.htaccess' \
  --exclude '/.well-known/' \
  --exclude '/cgi-bin/' \
  --exclude '/php.ini' \
  --exclude '/.user.ini' \
  "$STAGE/" "$ROOT/"

mkdir -p "$ROOT/downloads"
rsync -rlc "$STAGE/downloads/" "$ROOT/downloads/"

# Keep $ROOT itself 0750 shuler:nobody; normalize subdirectories and deployed files
find "$ROOT" -mindepth 1 -type d ! -path "$ROOT/.well-known*" ! -path "$ROOT/cgi-bin*" -exec chmod 755 {} +
find "$ROOT" -mindepth 1 -type f ! -name '.htaccess' ! -name 'php.ini' ! -name '.user.ini' ! -path "$ROOT/.well-known/*" ! -path "$ROOT/cgi-bin/*" -exec chmod 644 {} +

(cd "$ROOT/downloads" && sha256sum -c --quiet "SHA256SUMS-v$VERSION")
(cd "$ROOT" && sha256sum -c --quiet "$STAGE/$MANIFEST")
echo "deployed $SITE v$VERSION on cpanel ($stamp)"
REMOTE_CPANEL
