# Submitting to HaikuPorts

The recipe is in `haikuports/net-p2p/syncthing/`.

## Steps (takes ~5 minutes)

### 1. Fork HaikuPorts on GitHub
Go to https://github.com/haikuports/haikuports and click **Fork**.

### 2. Clone your fork
```sh
git clone https://github.com/kambiz/haikuports ~/haikuports
cd ~/haikuports
```

### 3. Create a branch
```sh
git checkout -b syncthing-haiku-port
```

### 4. Copy the recipe files
```sh
mkdir -p net-p2p/syncthing
cp ~/syncthing-haiku/haikuports/net-p2p/syncthing/* net-p2p/syncthing/
```

### 5. Commit and push
```sh
git add net-p2p/syncthing/
git commit -m "net-p2p/syncthing: add 1.30.0 with native Haiku tray app"
git push -u origin syncthing-haiku-port
```

### 6. Open the PR
Go to https://github.com/haikuports/haikuports and open a pull request
from `kambiz:syncthing-haiku-port` → `haikuports:master`.

**PR title:** `net-p2p/syncthing: initial recipe (v1.30.0) with Haiku Deskbar tray`

**PR body:**
```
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
```

## HaikuPorts review checklist
- [ ] `haikuporter --test net-p2p/syncthing` builds clean
- [ ] `haikuporter --install net-p2p/syncthing` installs correctly
- [ ] SyncthingTray appears in Deskbar after launch
- [ ] Web UI opens in WebPositive on left-click
- [ ] Daemon auto-starts via launch_daemon after install
