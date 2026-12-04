#!/bin/bash
# Set up and boot a Haiku x86_64 VM on a Mac (Apple Silicon or Intel) with QEMU.
# Run on your Mac, not inside Haiku:
#
#   bash tools/mac-haiku-vm.sh           # first run: download, create disk, boot installer
#   bash tools/mac-haiku-vm.sh           # later runs: boot the installed system
#
# x86 on Apple Silicon is software-emulated (TCG), so expect it to be slow.
# Override defaults with env vars, e.g. RAM=6G CPUS=4 DISK_SIZE=30G.

set -euo pipefail

ISO_URL="${ISO_URL:-https://cdn.haiku-os.org/haiku-release/r1beta5/haiku-r1beta5-x86_64-anyboot.iso}"
DIR="${HAIKU_VM_DIR:-$HOME/haiku-vm}"
RAM="${RAM:-4G}"
CPUS="${CPUS:-2}"
DISK_SIZE="${DISK_SIZE:-20G}"
ISO="$DIR/$(basename "$ISO_URL")"
DISK="$DIR/haiku.qcow2"
INSTALLED_MARK="$DIR/.installed"

mkdir -p "$DIR"

if ! command -v qemu-system-x86_64 >/dev/null 2>&1; then
	echo "qemu-system-x86_64 not found. This script needs the standalone QEMU command."
	echo "If you would rather not install it, use the UTM app (utm.app) instead:"
	echo "see the UTM steps in this repo's README."
	exit 1
fi

if [ ! -f "$ISO" ]; then
	echo "Downloading $ISO_URL"
	echo "(If this 404s, get the current x86_64 anyboot ISO from haiku-os.org/get-haiku"
	echo " and rerun with ISO_URL=<link>.)"
	curl -fL --progress-bar -o "$ISO.part" "$ISO_URL"
	mv "$ISO.part" "$ISO"
fi

if [ ! -f "$DISK" ]; then
	qemu-img create -f qcow2 "$DISK" "$DISK_SIZE"
fi

args=(
	-machine q35
	-cpu max
	-accel tcg,thread=multi
	-smp "$CPUS"
	-m "$RAM"
	-drive "file=$DISK,format=qcow2,if=ide"
	-vga std
	-display cocoa
	-usb -device usb-tablet
	-nic user,model=e1000
)

if [ ! -f "$INSTALLED_MARK" ]; then
	cat <<'EOF'

Booting the installer. In the Haiku window:
  1. Choose "Install Haiku".
  2. In the Installer, pick the blank 20 GB disk as the target. If it is not
     listed, open DriveSetup from the Installer, initialize it as
     "Be File System", and mount it.
  3. Click Begin, wait for it to finish, then close the Installer.
Then shut Haiku down (Deskbar leaf menu > Shut Down) and run this script again.

EOF
	args+=(-cdrom "$ISO" -boot d)
	touch "$INSTALLED_MARK.pending"
	qemu-system-x86_64 "${args[@]}" || true
	read -r -p "Did the install finish? [y/N] " yn
	if [ "$yn" = "y" ] || [ "$yn" = "Y" ]; then
		mv "$INSTALLED_MARK.pending" "$INSTALLED_MARK"
		echo "Marked installed. Run this script again to boot from the disk."
	else
		rm -f "$INSTALLED_MARK.pending"
		echo "Not marked installed; the next run boots the installer again."
	fi
else
	echo "Booting installed Haiku (disk: $DISK). The VM's networking is NAT; the"
	echo "host is reachable from inside at 10.0.2.2."
	args+=(-boot c)
	qemu-system-x86_64 "${args[@]}"
fi
