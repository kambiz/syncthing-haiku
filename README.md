# Syncthing for Haiku

A native Haiku port of [Syncthing](https://syncthing.net/), consisting of:

1. **SyncthingTray** — a C++ Deskbar replicant (system tray app) written
   against the Haiku/BeAPI
2. **syncthing daemon** — the upstream Go binary, built natively on Haiku
3. **HaikuPorts recipe** — for distribution via HaikuDepot

The web UI (port 8384) runs in WebPositive or any Haiku browser, unchanged.

---

## Architecture

```
┌─────────────────────────────────────────────┐
│  Deskbar                                    │
│  ┌──────────────────────────────────────┐   │
│  │  SyncthingReplicant (BView)          │   │
│  │  · draws icon (idle/syncing/paused)  │   │
│  │  · right-click → popup menu         │   │
│  │  · left-click  → opens WebPositive  │   │
│  └──────────────┬───────────────────────┘   │
└─────────────────│───────────────────────────┘
                  │ BMessenger (IPC)
         ┌────────▼──────────┐
         │  SyncthingApp     │
         │  (BApplication)   │
         │  · fork/exec      │
         │  · REST API calls │
         └────────┬──────────┘
                  │ fork/exec
         ┌────────▼──────────┐
         │  syncthing daemon │
         │  (Go, port 8384)  │
         └───────────────────┘
```

---

## Building on Haiku

### Prerequisites

```sh
pkgman install go gcc make
```

### Build

```sh
# 1. Compile resource file (icons + app metadata)
rc -o resources/syncthing.rsrc resources/syncthing.rdef

# 2. Build the C++ tray app
make

# 3. Build the Go daemon (on Haiku, with the `golang` package installed)
#    Use Syncthing 1.30.0 (source tarball, vendored); 2.x needs SQLite.
CGO_ENABLED=0 GOFLAGS=-mod=vendor \
    go build -v -tags noupgrade -o syncthing ./cmd/syncthing
```

### Haiku VM on a Mac (no Homebrew)

Install UTM (utm.app), then create a VM: Emulate > Other, boot the Haiku
x86_64 anyboot ISO, Architecture x86_64, System Standard PC (Q35), 4 GB RAM,
2-4 cores, 20 GB disk. Install Haiku to the blank disk, then remove the ISO.
`tools/mac-haiku-vm.sh` is an alternative for people who already have QEMU.

### Test on Haiku

```sh
bash tools/haiku-test.sh 2>&1 | tee ~/haiku-test.log
```

Builds the tray app and daemon, smoke-tests both, and prints a PASS/FAIL
summary.

### Run

```sh
# Copy syncthing daemon to /boot/system/bin/
cp syncthing /boot/system/bin/

# Launch the tray app (it starts the daemon automatically)
./SyncthingTray &
```

---

## Icons

Create icons with **Icon-O-Matic** (included with Haiku):

1. Open Icon-O-Matic → File → New
2. Draw your icon (or import an SVG)
3. File → Export as → HVIF source code
4. Paste the output bytes into `resources/syncthing.rdef`

Four icons are needed (IDs 1–4): idle, syncing, paused, error.

---

## Porting Notes

### Go on Haiku

- Upstream Go has no `GOOS=haiku`. Haiku uses a patched fork
  (https://github.com/korli/go, packaged in HaikuPorts as `golang`), so the
  daemon must be built on Haiku with that toolchain, not cross-compiled.
- Syncthing 2.x stores its index in SQLite; `modernc.org/sqlite` has no
  Haiku target, so this port pins the last 1.x release (1.30.0, goleveldb).
- Not yet built or run on Haiku. Filesystem-watcher behaviour and any other
  platform gaps are unverified.
- `/proc` does not exist on Haiku

### C++ / BeAPI

- `BDeskbar::AddItem(BView*)` archives the replicant and embeds it
- The replicant runs in the Deskbar's address space; IPC to the main app
  uses `BMessenger(kAppSignature)` which routes via the app_server
- `BNotification` works for system notifications (Haiku 1.0+)
- Use `find_directory(B_USER_SETTINGS_DIRECTORY)` — never hardcode paths

### Launch Daemon

For auto-start without the tray app managing the process, install
`launch/syncthing` to `/boot/system/data/launch/` and remove the
`_StartDaemon()` call from `SyncthingApp::ReadyToRun()`.

---

## Contributing to HaikuPorts

Once working, submit a PR to
[haikuports/haikuports](https://github.com/haikuports/haikuports)
with the recipe at:

```
net-p2p/syncthing/syncthing-1.30.0.recipe
```

Follow the [porting guide](https://github.com/haikuports/haikuports/wiki).
