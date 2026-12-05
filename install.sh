#!/usr/bin/env bash
# Install the btop-style dashboard for USB smart screens (Turing / UsbPCMonitor)
# on Arch Linux / Omarchy.
#
#   ./install.sh              install the display dashboard
#   ./install.sh --with-rgb   also install the ARGB fan control extras
#
# What it does:
#   1. clones the upstream driver and applies the patches in patches/
#   2. copies the btop theme and the helper tools
#   3. creates a virtualenv with the Python dependencies
#   4. installs the udev rule so the display is reachable without root
#   5. installs the systemd user units and the helper commands
#   6. reads the SMBIOS once so the theme can show the hardware model

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UPSTREAM="https://github.com/mathoudebine/turing-smart-screen-python.git"
TARGET="${TARGET:-$HOME/.local/share/turing-smart-screen-python}"
VENDOR_DEPS=(python-pyserial python-pillow python-numpy python-psutil python-yaml
             python-pystray python-babel python-pyusb python-pycryptodome
             python-requests python-darkdetect python-pip)

WITH_RGB=0
[[ "${1:-}" == "--with-rgb" ]] && WITH_RGB=1

info()  { printf '\033[1;36m::\033[0m %s\n' "$*"; }
warn()  { printf '\033[1;33m::\033[0m %s\n' "$*"; }
fail()  { printf '\033[1;31m::\033[0m %s\n' "$*" >&2; exit 1; }

have()  { command -v "$1" >/dev/null 2>&1; }

# Root is needed for a few steps. Ask once, up front, so the install does not
# stop halfway through with a password prompt.
SUDO=""
if [[ $EUID -ne 0 ]]; then
  have sudo || fail "sudo is required to install the udev rule and the packages"
  info "asking for sudo (needed for the udev rule and the packages)"
  sudo -v || fail "could not get sudo"
  SUDO="sudo"
fi

info "checking the display is connected"
if ! lsusb | grep -qi "1a86:5722"; then
  warn "no 1a86:5722 device found on the USB bus."
  warn "the dashboard needs a Turing / UsbPCMonitor display with the CH552T chip."
  warn "plug it in and run the installer again, or continue to set things up anyway."
fi

info "installing the python dependencies"
$SUDO pacman -S --needed --noconfirm "${VENDOR_DEPS[@]}"

info "fetching the upstream driver into $TARGET"
if [[ -d "$TARGET/.git" ]]; then
  info "already cloned, fetching the latest"
  git -C "$TARGET" fetch --depth 1 origin
  git -C "$TARGET" checkout -q FETCH_HEAD
  # The upstream tree is replaced below, so drop the local patches first.
  git -C "$TARGET" reset --hard FETCH_HEAD
else
  mkdir -p "$(dirname "$TARGET")"
  git clone --depth 1 "$UPSTREAM" "$TARGET"
fi

info "applying the patches"
for patch in "$REPO_DIR"/patches/*.patch; do
  if git -C "$TARGET" apply --check "$patch" 2>/dev/null; then
    git -C "$TARGET" apply "$patch"
    info "applied $(basename "$patch")"
  else
    info "$(basename "$patch") already applied or not needed, skipping"
  fi
done

info "installing the btop theme and the helper tools"
mkdir -p "$TARGET/res/themes/btop"
cp "$REPO_DIR/theme/btop/theme.yaml" "$TARGET/res/themes/btop/"
cp "$REPO_DIR/theme/btop/background.png" "$TARGET/res/themes/btop/"
cp "$REPO_DIR/tools/hwinfo.py" "$TARGET/tools/"
cp "$REPO_DIR/tools/make_btop_background.py" "$TARGET/tools/"

info "writing the configuration"
ETH_IF="$(ip -o route get 1.1.1.1 2>/dev/null | grep -oP 'dev \K\S+' | head -1 || true)"
WLO_IF="$(ip -o link show 2>/dev/null | awk -F': ' '{print $2}' | tr -d '@' | grep '^wl' | head -1 || true)"
sed -e "s|__ETH__|${ETH_IF}|g" -e "s|__WLO__|${WLO_IF}|g" \
    "$REPO_DIR/config/config.yaml.in" > "$TARGET/config.yaml"
sed -e "s|__ETH__|${ETH_IF}|g" -e "s|__WLO__|${WLO_IF}|g" \
    "$REPO_DIR/config/config.preview.yaml.in" > "$TARGET/config.preview.yaml"
info "ethernet interface: ${ETH_IF:-none}  wifi interface: ${WLO_IF:-none}"

info "creating the virtualenv"
if [[ ! -x "$TARGET/.venv/bin/python" ]]; then
  python3 -m venv --system-site-packages "$TARGET/.venv"
fi
"$TARGET/.venv/bin/pip" install --quiet --upgrade pip
"$TARGET/.venv/bin/pip" install --quiet \
  "ruamel.yaml" "sv-ttk" "tkinter-tooltip" "uptime" "ping3" "pyamdgpuinfo"
"$TARGET/.venv/bin/pip" install --quiet \
  "GPUtil @ git+https://github.com/mathoudebine/gputil.git@1.4.1-py3.13"

info "reading the hardware description (needs root for the SMBIOS tables)"
if $SUDO env TARGET="$TARGET" bash -c "cd '$TARGET' && .venv/bin/python tools/hwinfo.py" >/dev/null 2>&1; then
  $SUDO chown "$(id -u):$(id -g)" "$TARGET/hardware.json" 2>/dev/null || true
  info "hardware.json written"
else
  warn "could not read the SMBIOS, the theme will fall back to /proc/cpuinfo"
fi

info "installing the udev rule"
# It has to be numbered lower than 70-uaccess.rules, see the comment in the
# rule itself: a later rule is applied too late to grant the user access.
$SUDO rm -f /etc/udev/rules.d/99-usbmonitor.rules
$SUDO install -m 0644 "$REPO_DIR/udev/60-usbmonitor.rules" /etc/udev/rules.d/60-usbmonitor.rules
$SUDO udevadm control --reload-rules
$SUDO udevadm trigger --action=add --subsystem-match=tty 2>/dev/null || true

info "installing the helper commands"
mkdir -p "$HOME/.local/bin"
for script in omarchy-display-preview omarchy-display-theme omarchy-sleep-watch; do
  install -m 0755 "$REPO_DIR/scripts/$script" "$HOME/.local/bin/$script"
done

info "installing the systemd user units"
mkdir -p "$HOME/.config/systemd/user"
for unit in turing-display.service omarchy-sleep-watch.service; do
  install -m 0644 "$REPO_DIR/systemd/$unit" "$HOME/.config/systemd/user/$unit"
done
install -d -m 0755 "$HOME/.config/omarchy/hooks/sleep-resume.d"
install -m 0755 "$REPO_DIR/hooks/sleep-resume.d/display" \
  "$HOME/.config/omarchy/hooks/sleep-resume.d/display"

systemctl --user daemon-reload
systemctl --user enable --now turing-display.service omarchy-sleep-watch.service

if (( WITH_RGB )); then
  info "installing the ARGB extras"
  $SUDO pacman -S --needed --noconfirm openrgb liquidctl
  install -m 0755 "$REPO_DIR/rgb/omarchy-rgb" "$HOME/.local/bin/omarchy-rgb"
  for unit in openrgb.service openrgb-color.service; do
    install -m 0644 "$REPO_DIR/rgb/$unit" "$HOME/.config/systemd/user/$unit"
  done
  install -m 0755 "$REPO_DIR/hooks/sleep-resume.d/rgb" \
    "$HOME/.config/omarchy/hooks/sleep-resume.d/rgb"
  systemctl --user daemon-reload
  systemctl --user enable --now openrgb.service openrgb-color.service
fi

info ""
info "done. the display should be showing the dashboard."
info ""
info "  preview in the browser   omarchy-display-preview"
info "  switch theme              omarchy-display-theme"
info "  logs                      journalctl --user -u turing-display.service -f"
if (( WITH_RGB )); then
  info "  fan colour               omarchy-rgb 8600CC"
fi
info ""
info "unplug and replug the display once so the new udev rule applies."
