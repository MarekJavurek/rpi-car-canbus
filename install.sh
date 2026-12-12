#!/usr/bin/env bash
# rpi-car-canbus installer
#
# Sets up a Raspberry Pi (Raspberry Pi OS Lite 64-bit, Debian 13 "trixie")
# as a CAN logger for a VW MQB car tapped at the J533 gateway, using a
# Waveshare 2-CH CAN FD HAT (MCP2518FD).
#
# Idempotent: safe to run again; already applied steps are skipped.
#
# Usage:  sudo ./install.sh [--no-upgrade] [--no-test]

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="/opt/carcan"
BOOT_CFG="/boot/firmware/config.txt"
BOOT_MARKER="carcan: Waveshare 2-CH CAN FD HAT"
UDEV_RULE="/etc/udev/rules.d/80-carcan.rules"

DO_UPGRADE=1
DO_TEST=1
for arg in "$@"; do
  case "$arg" in
    --no-upgrade) DO_UPGRADE=0 ;;
    --no-test)    DO_TEST=0 ;;
    -h|--help)    sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

log()  { printf '\n==> %s\n' "$*"; }
need_reboot=0

[[ $EUID -eq 0 ]] || { echo "Run as root (sudo ./install.sh)" >&2; exit 1; }
[[ -f "$BOOT_CFG" ]] || { echo "$BOOT_CFG not found – is this Raspberry Pi OS (Bookworm or newer)?" >&2; exit 1; }

export DEBIAN_FRONTEND=noninteractive

# 1) System packages ---------------------------------------------------------
log "Installing system packages"
apt-get update
if [[ $DO_UPGRADE -eq 1 ]]; then
  apt-get -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold full-upgrade
fi
apt-get install -y --no-install-recommends can-utils python3-venv git zstd cifs-utils rsync iw

# 2) Python environment --------------------------------------------------------
log "Creating Python venv in $PREFIX/venv"
install -d "$PREFIX"
[[ -x "$PREFIX/venv/bin/python" ]] || python3 -m venv "$PREFIX/venv"
"$PREFIX/venv/bin/pip" install -q --upgrade pip
"$PREFIX/venv/bin/pip" install -q -r "$REPO_DIR/requirements.txt"

# 3) CAN HAT overlays in config.txt -------------------------------------------
log "Configuring CAN HAT in $BOOT_CFG"
if grep -qF "$BOOT_MARKER" "$BOOT_CFG"; then
  echo "already configured, skipping"
else
  cp "$BOOT_CFG" "$BOOT_CFG.bak-carcan-$(date +%Y%m%d-%H%M%S)"
  { echo; cat "$REPO_DIR/config/boot/config.txt.snippet"; } >> "$BOOT_CFG"
  need_reboot=1
fi

# 4) Stable interface names (can_powertrain, can_cluster) ---------------------
log "Installing udev rule $UDEV_RULE"
if ! cmp -s "$REPO_DIR/config/udev/80-carcan.rules" "$UDEV_RULE"; then
  install -m 0644 "$REPO_DIR/config/udev/80-carcan.rules" "$UDEV_RULE"
  udevadm control --reload
  need_reboot=1
fi

# 5) Trip recorder and uploader (programs + systemd units) ------------------
log "Installing trip recorder"
install -d "$PREFIX/bin" /etc/carcan
chmod 700 /etc/carcan
install -m 0755 "$REPO_DIR"/bin/carcan-* "$PREFIX/bin/"
for unit in "$REPO_DIR"/config/systemd/*.service "$REPO_DIR"/config/systemd/*.timer; do
  install -m 0644 "$unit" /etc/systemd/system/
done
systemctl daemon-reload
# Recorders start on their own when can_powertrain / can_cluster appear (udev rule).
systemctl enable --now carcan-upload.timer
# APT upgrade button in Home Assistant (restart so a reinstall loads the new code)
systemctl enable carcan-commands.service
systemctl restart carcan-commands.service
# start the upload as soon as a network connection comes up
if [[ -d /etc/NetworkManager/dispatcher.d ]]; then
  install -m 0755 -o root -g root "$REPO_DIR/config/networkmanager/90-carcan-upload" /etc/NetworkManager/dispatcher.d/
fi

# 6) Tests ---------------------------------------------------------------------
install -d "$PREFIX/tests"
install -m 0755 "$REPO_DIR"/tests/vcan_selftest.py "$REPO_DIR"/tests/recorder_test.sh "$PREFIX/tests/"

if [[ $DO_TEST -eq 1 ]]; then
  log "Self-test on virtual CAN bus vcan0"
  modprobe vcan
  modprobe can-isotp
  ip link show vcan0 >/dev/null 2>&1 || ip link add vcan0 type vcan
  ip link set up vcan0
  "$PREFIX/venv/bin/python" "$PREFIX/tests/vcan_selftest.py"
  log "Trip recorder test on virtual CAN bus"
  "$PREFIX/tests/recorder_test.sh" "$PREFIX/bin/carcan-record"
fi

log "Done"
if [[ $need_reboot -eq 1 ]]; then
  echo "Reboot required to load the CAN HAT driver: sudo reboot"
fi
