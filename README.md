# Syncthing for Haiku

A native Haiku port of [Syncthing](https://syncthing.net/), consisting of:

1. **SyncthingTray** — a C++ Deskbar replicant (system tray app) written
   against the Haiku/BeAPI
2. **syncthing daemon** — the upstream Go binary compiled for `GOOS=haiku`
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

# 3. Build the Go daemon
GOOS=haiku GOARCH=x86_64 CGO_ENABLED=0 \
    go build -v -o syncthing ./cmd/syncthing
```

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

### Go / GOOS=haiku

- Go 1.20+ has experimental Haiku support
- `CGO_ENABLED=0` works for the daemon (no inotify needed initially)
- Filesystem watching falls back to polling; see `patches/` for the
  proper fix using Haiku's `node_monitor`
- `/proc` does not exist on Haiku — a few Go stdlib paths need guarding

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
net-p2p/syncthing/syncthing-1.27.0.recipe
```

Follow the [porting guide](https://github.com/haikuports/haikuports/wiki).
