#!/usr/bin/env bash
# submit-pr.sh — Run this on your own machine after forking haikuports.
#
# Prerequisites:
#   1. Go to https://github.com/haikuports/haikuports and click Fork
#   2. Install gh (GitHub CLI): https://cli.github.com/
#   3. Run: gh auth login
#   4. Run this script: bash submit-pr.sh

set -euo pipefail

GITHUB_USER="kambiz"
BRANCH="syncthing-haiku-port"
RECIPE_SRC="$(dirname "$0")/net-p2p/syncthing"

echo "==> Cloning your fork..."
gh repo clone "$GITHUB_USER/haikuports" ~/haikuports-fork
cd ~/haikuports-fork

echo "==> Creating branch: $BRANCH"
git checkout -b "$BRANCH"

echo "==> Copying recipe files..."
mkdir -p net-p2p/syncthing
cp "$RECIPE_SRC"/syncthing-1.30.0.recipe  net-p2p/syncthing/

echo "==> Committing..."
git add net-p2p/syncthing/
git commit -m "net-p2p/syncthing: add 1.30.0 with native Haiku Deskbar tray"

echo "==> Pushing branch..."
git push -u origin "$BRANCH"

echo "==> Opening pull request..."
gh pr create \
  --repo haikuports/haikuports \
  --title "net-p2p/syncthing: initial recipe (v1.30.0) with Haiku Deskbar tray" \
  --body "$(cat <<'EOF'
Adds Syncthing 1.30.0 for Haiku, consisting of:

- The upstream Go daemon (last 1.x release, pure Go via goleveldb) built
  with the native Haiku Go toolchain (dev-lang/golang, korli's fork)
- A native C++ Deskbar replicant (SyncthingTray) from
  https://github.com/kambiz/syncthing-haiku that manages the daemon
  lifecycle and provides a right-click tray menu
- A launch_daemon service file for automatic start at login

The web UI (http://127.0.0.1:8384/) runs in WebPositive unchanged.

### Status
Not yet built or run on Haiku. Please treat this as a draft until
\`haikuporter\` has been run against it.

### Known limitations
- Syncthing 2.x is not packaged: it requires SQLite, and neither
  modernc.org/sqlite nor mattn/go-sqlite3 (needs cgo) is known to work here
- Filesystem watching on Haiku is unverified and may fall back to periodic scans
- Icons are geometric primitives; can be refined with Icon-O-Matic

Source: https://github.com/kambiz/syncthing-haiku
EOF
)" \
  --head "$GITHUB_USER:$BRANCH" \
  --base master

echo ""
echo "Done! PR submitted to haikuports/haikuports."
