#!/usr/bin/env bash
# Run the project's checks (npm ci, tsc, vitest, build:all) on a Linux build host.
#
# Replaces the GitHub Actions workflow removed 2026-10-10: Actions on this account
# no longer start, and hp1/hp2/hp3 (32 cores, plain ssh) do the job without a bill.
#
# Usage: scripts/remote-check.sh [--host hp1|hp2|hp3]  (default hp2; hp1 runs orchd)
#        REMOTE_CHECK_HOST=hp1 scripts/remote-check.sh
#
# Syncs the tracked + untracked-unignored files (git ls-files), so node_modules,
# dist/ and safari/ never cross the wire. Any orphaned source/test files left in the
# remote directory from another branch are archived into .stale-archive/ rather than
# deleted. Linux results only: build:safari:app still needs a Mac with Xcode.
set -euo pipefail

host="${REMOTE_CHECK_HOST:-hp2}"
while [ $# -gt 0 ]; do
  case "$1" in
    --host) host="$2"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

cd "$(git rev-parse --show-toplevel)"
name="$(basename "$PWD")"
remote_dir="remote-check/$name"   # relative to $HOME on the host
manifest="$(mktemp)"
trap 'rm -f "$manifest"' EXIT
git ls-files --cached --others --exclude-standard -z > "$manifest"

echo "== sync -> $host:$remote_dir"
ssh "$host" "mkdir -p $remote_dir"
rsync -rlpc0 --files-from="$manifest" ./ "$host:$remote_dir/"
rsync -q "$manifest" "$host:$remote_dir/.synced-files.z"

echo "== check on $host"
ssh "$host" bash -s "$remote_dir" <<'REMOTE'
set -euo pipefail
cd "$1"
python3 - <<'PY'
import os, shutil, datetime

with open(".synced-files.z", "rb") as f:
    manifest = {p.decode("utf-8") for p in f.read().split(b"\0") if p}

ts = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
archived = []
for root_dir in ("src", "tests", "scripts", "docs", "site", "site-access", "assets", "vendor"):
    if not os.path.isdir(root_dir):
        continue
    for cur, _, files in os.walk(root_dir):
        for fn in files:
            rel = os.path.join(cur, fn).replace(os.sep, "/")
            if rel not in manifest:
                dst = os.path.join(".stale-archive", ts, rel)
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                shutil.move(rel, dst)
                archived.append(rel)

if archived:
    print(f"archived {len(archived)} stale file(s) -> .stale-archive/{ts}/: " + ", ".join(archived))
PY
export CI=1
# The Node pinned in .nvmrc (and package.json engines), not the host's: under the
# host's Node 20 the provider-channel, approval-window and site-scripts tests fail.
node_version="$(cat .nvmrc)"
export NVM_DIR="$HOME/.nvm"
# nvm.sh exits non-zero over an npm prefix in ~/.npmrc, so test for the function instead
. "$NVM_DIR/nvm.sh" >/dev/null 2>&1 || true
command -v nvm >/dev/null || { echo "nvm is not installed on $(hostname)" >&2; exit 1; }
[ -x "$NVM_DIR/versions/node/v$node_version/bin/node" ] || nvm install "$node_version" >/dev/null 2>&1 || true
export PATH="$NVM_DIR/versions/node/v$node_version/bin:$PATH"
[ "$(node -v)" = "v$node_version" ] || { echo "Node $node_version is not available on $(hostname)" >&2; exit 1; }
echo "node $(node -v), npm $(npm -v), $(nproc) cores"
npm ci --no-audit --no-fund --loglevel=error
npx tsc --noEmit
npx vitest run
npm run build:all
echo "== REMOTE CHECK PASSED on $(hostname)"
REMOTE
