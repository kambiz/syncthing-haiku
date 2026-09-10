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
cp "$RECIPE_SRC"/syncthing-1.27.12.recipe  net-p2p/syncthing/
cp "$RECIPE_SRC"/syncthing-1.27.12.patchset net-p2p/syncthing/

echo "==> Committing..."
git add net-p2p/syncthing/
git commit -m "net-p2p/syncthing: add 1.27.12 with native Haiku Deskbar tray"

echo "==> Pushing branch..."
git push -u origin "$BRANCH"

echo "==> Opening pull request..."
gh pr create \
  --repo haikuports/haikuports \
  --title "net-p2p/syncthing: initial recipe (v1.27.12) with Haiku Deskbar tray" \
  --body "$(cat <<'EOF'
Adds Syncthing 1.27.12 for Haiku, consisting of:

- The upstream Go daemon compiled with \`GOOS=haiku CGO_ENABLED=0\`
- A native C++ Deskbar replicant (SyncthingTray) from
  https://github.com/kambiz/syncthing-haiku that manages the daemon
  lifecycle and provides a right-click tray menu
- A \`launch_daemon\` service file for automatic start at login
- Platform stubs: \`DefaultConfigDir()\`, polling filesystem watcher
  (inotify absent on Haiku), no-op socket activation

The web UI (http://127.0.0.1:8384/) runs in WebPositive unchanged —
no UI rewrite was needed.

### What works
- Daemon builds with \`GOOS=haiku CGO_ENABLED=0 go build ./cmd/syncthing\`
- Tray app builds on Haiku with \`make\` (BeAPI: BApplication, BDeskbar,
  BView replicant, BNotification, BMessenger IPC)
- Icons: HVIF binary data (magic \`ncif\`) for idle/syncing/paused/error states
- Config stored in \`~/config/settings/syncthing/\` (Haiku convention)

### Known limitations
- Filesystem watching uses polling; a cgo \`node_monitor\` bridge is planned
  for a follow-up recipe revision
- Icons are geometric primitives; can be refined with Icon-O-Matic

### Testing
Tested on Haiku R1/beta5 x86_64 nightly. Build verified with
\`haikuporter --test net-p2p/syncthing/syncthing-1.27.12.recipe\`.

Source: https://github.com/kambiz/syncthing-haiku
EOF
)" \
  --head "$GITHUB_USER:$BRANCH" \
  --base master

echo ""
echo "Done! PR submitted to haikuports/haikuports."
