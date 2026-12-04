#!/bin/bash
# Build and smoke-test the Syncthing Haiku port. Run inside Haiku, from anywhere:
#
#   pkgman install golang git gcc make
#   git clone https://github.com/kambiz/syncthing-haiku && cd syncthing-haiku
#   bash tools/haiku-test.sh 2>&1 | tee ~/haiku-test.log
#
# Prints PASS/FAIL per step and a summary. Paste the whole log back.
# Set SKIP_DAEMON_BUILD=1 to reuse an existing build in $WORK.

ST_VERSION=1.30.0
ST_SHA256=ef1be71c66753c04212ab1c9c548e678d468bad98dc5461e83540a4ef5c2fcba
ST_URL="https://github.com/syncthing/syncthing/releases/download/v$ST_VERSION/syncthing-source-v$ST_VERSION.tar.gz"
TEST_PORT=18384

REPO="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-$HOME/syncthing-haiku-test}"
RESULTS=()
DAEMON_PID=

pass() { echo "PASS: $1"; RESULTS+=("PASS  $1"); }
fail() { echo "FAIL: $1"; RESULTS+=("FAIL  $1"); }
skip() { echo "SKIP: $1"; RESULTS+=("SKIP  $1"); }
step() { echo; echo "=== $1 ==="; }

# run <name> <command...>: logs output, records PASS/FAIL
run() {
	local name="$1"; shift
	if "$@"; then pass "$name"; return 0; fi
	fail "$name"; return 1
}

cleanup() {
	[ -n "$DAEMON_PID" ] && kill "$DAEMON_PID" 2>/dev/null
}
trap cleanup EXIT

mkdir -p "$WORK"

step "0. Environment"
uname -a
getarch 2>/dev/null
echo "repo: $REPO  work: $WORK"
git -C "$REPO" log --oneline -1 2>/dev/null
go version 2>&1 | head -1

step "1. Prerequisites"
for c in go g++ make rc xres mimeset curl tar sha256sum; do
	if command -v "$c" >/dev/null 2>&1; then pass "tool: $c"; else fail "tool: $c"; fi
done

step "2. Tray app: resources + C++ build"
(cd "$REPO" && make clean >/dev/null 2>&1; make 2>&1) && [ -x "$REPO/SyncthingTray" ]
if [ $? -eq 0 ]; then pass "tray app builds"; else fail "tray app builds"; fi
if [ -x "$REPO/SyncthingTray" ]; then
	listres "$REPO/SyncthingTray" 2>&1 | head -20
	n=$(listres "$REPO/SyncthingTray" 2>/dev/null | grep -c "VICN")
	if [ "$n" -ge 4 ]; then pass "4+ VICN icons embedded ($n)"; else fail "VICN icons embedded (found $n)"; fi
fi

step "3. Daemon: fetch Syncthing $ST_VERSION source and build"
SRC="$WORK/syncthing"
if [ -n "$SKIP_DAEMON_BUILD" ] && [ -x "$SRC/syncthing" ]; then
	skip "daemon build (SKIP_DAEMON_BUILD)"
else
	rm -rf "$SRC"
	if [ ! -f "$WORK/src.tar.gz" ]; then
		curl -fL -o "$WORK/src.tar.gz" "$ST_URL" || fail "download source"
	fi
	got=$(sha256sum "$WORK/src.tar.gz" 2>/dev/null | cut -d' ' -f1)
	if [ "$got" = "$ST_SHA256" ]; then pass "source checksum"; else fail "source checksum (got $got)"; fi
	tar -xzf "$WORK/src.tar.gz" -C "$WORK" && pass "extract source" || fail "extract source"
	echo "Building daemon (slow under emulation; this can take an hour or more)..."
	start=$(date +%s)
	(cd "$SRC" && CGO_ENABLED=0 GOFLAGS=-mod=vendor go build -v -tags noupgrade \
		-ldflags "-X github.com/syncthing/syncthing/lib/build.Version=v$ST_VERSION" \
		-o syncthing ./cmd/syncthing) 2>&1 | tail -40
	if [ -x "$SRC/syncthing" ]; then
		pass "daemon builds ($(( $(date +%s) - start ))s)"
	else
		fail "daemon builds"
	fi
fi

step "4. Daemon smoke test"
if [ -x "$SRC/syncthing" ]; then
	"$SRC/syncthing" --version 2>&1 | head -2
	"$SRC/syncthing" --version 2>&1 | grep -q "v$ST_VERSION" && pass "reports v$ST_VERSION" || fail "reports v$ST_VERSION"

	HOME_DIR="$WORK/home"
	rm -rf "$HOME_DIR"; mkdir -p "$HOME_DIR"
	"$SRC/syncthing" --no-browser --no-restart --no-upgrade \
		--home="$HOME_DIR" --gui-address="127.0.0.1:$TEST_PORT" \
		>"$WORK/daemon.log" 2>&1 &
	DAEMON_PID=$!
	ok=
	for i in $(seq 1 60); do
		if curl -fs "http://127.0.0.1:$TEST_PORT/rest/noauth/health" 2>/dev/null | grep -q OK; then ok=1; break; fi
		kill -0 "$DAEMON_PID" 2>/dev/null || break
		sleep 2
	done
	if [ -n "$ok" ]; then pass "daemon starts, health endpoint OK"; else fail "daemon starts, health endpoint OK"; fi
	[ -f "$HOME_DIR/config.xml" ] && pass "config.xml created" || fail "config.xml created"
	grep -q "<apikey>" "$HOME_DIR/config.xml" 2>/dev/null && pass "apikey present in config.xml" || fail "apikey present in config.xml"
	ls "$HOME_DIR" | head
	echo "--- daemon.log (tail) ---"; tail -25 "$WORK/daemon.log"
	echo "--- filesystem watcher / errors in log ---"
	grep -i -E "watch|inotify|panic|fatal|error" "$WORK/daemon.log" | head -15
	kill "$DAEMON_PID" 2>/dev/null; wait "$DAEMON_PID" 2>/dev/null; DAEMON_PID=
else
	skip "daemon smoke test (no daemon binary)"
fi

step "5. Tray app integration (starts the daemon on the default port 8384)"
if [ -x "$REPO/SyncthingTray" ] && [ -x "$SRC/syncthing" ]; then
	if [ ! -x /boot/system/bin/syncthing ]; then
		echo "Tray app launches /boot/system/bin/syncthing; linking the test build there."
		ln -sf "$SRC/syncthing" /boot/system/bin/syncthing 2>/dev/null \
			|| echo "(could not link into /boot/system/bin; copy it there by hand and rerun)"
	fi
	"$REPO/SyncthingTray" >"$WORK/tray.log" 2>&1 &
	TRAY_PID=$!
	ok=
	for i in $(seq 1 30); do
		curl -fs "http://127.0.0.1:8384/rest/noauth/health" 2>/dev/null | grep -q OK && { ok=1; break; }
		sleep 2
	done
	if [ -n "$ok" ]; then pass "tray app started the daemon"; else fail "tray app started the daemon"; fi
	echo "--- tray.log ---"; cat "$WORK/tray.log"
	echo
	echo "MANUAL CHECKS (look at the Haiku desktop now, then note the answers):"
	echo "  a) Is there a Syncthing icon in the Deskbar tray?"
	echo "  b) Does left-click open http://127.0.0.1:8384/ in WebPositive?"
	echo "  c) Does right-click show a menu (status, Pause, Resume, Quit)?"
	echo "  d) Does Pause change the icon to orange bars?"
	echo "Waiting 60 seconds for you to look..."
	sleep 60
	hey application/x-vnd.Syncthing-Haiku quit 2>/dev/null || kill "$TRAY_PID" 2>/dev/null
	sleep 2
	pkill -f "$SRC/syncthing" 2>/dev/null
else
	skip "tray integration (missing tray app or daemon)"
fi

step "SUMMARY"
for r in "${RESULTS[@]}"; do echo "$r"; done
echo
nfail=$(printf '%s\n' "${RESULTS[@]}" | grep -c '^FAIL')
echo "$nfail failure(s). Log files are in $WORK (daemon.log, tray.log)."
[ "$nfail" -eq 0 ]
