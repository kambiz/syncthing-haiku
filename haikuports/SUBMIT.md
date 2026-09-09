# Submitting to HaikuPorts

The recipe and patchset are in `haikuports/net-p2p/syncthing/`.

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
git commit -m "net-p2p/syncthing: add 1.27.12 with native Haiku tray app"
git push -u origin syncthing-haiku-port
```

### 6. Open the PR
Go to https://github.com/haikuports/haikuports and open a pull request
from `kambiz:syncthing-haiku-port` → `haikuports:master`.

**PR title:** `net-p2p/syncthing: initial recipe (v1.27.12) with Haiku Deskbar tray`

**PR body:**
```
Adds Syncthing 1.27.12 for Haiku, consisting of:

- The upstream Go daemon compiled with `GOOS=haiku CGO_ENABLED=0`
- A native C++ Deskbar replicant (SyncthingTray) from
  https://github.com/kambiz/syncthing-haiku
- A launch_daemon service file for auto-start at login
- Platform stubs: DefaultConfigDir(), polling filesystem watcher,
  no-op socket activation

The web UI (http://127.0.0.1:8384/) runs in WebPositive unchanged.

Known limitations:
- Filesystem watching uses polling; a cgo node_monitor bridge is planned
- Icons are placeholder HVIF; will be updated before final merge

Tested on: Haiku R1/beta5 x86_64 nightly (hrev58xxx)
```

## HaikuPorts review checklist
- [ ] `haikuporter --test net-p2p/syncthing` builds clean
- [ ] `haikuporter --install net-p2p/syncthing` installs correctly
- [ ] SyncthingTray appears in Deskbar after launch
- [ ] Web UI opens in WebPositive on left-click
- [ ] Daemon auto-starts via launch_daemon after install
