#!/usr/bin/env bash
# Remove everything this repository installs.
#
#   ./uninstall.sh              remove the display dashboard
#   ./uninstall.sh --with-rgb   also remove the ARGB extras

set -euo pipefail

TARGET="${TARGET:-$HOME/.local/share/turing-smart-screen-python}"

info() { printf '\033[1;36m::\033[0m %s\n' "$*"; }

SUDO=""
if [[ $EUID -ne 0 ]]; then
  command -v sudo >/dev/null 2>&1 && { sudo -v; SUDO="sudo"; }
fi

info "stopping and disabling the user units"
systemctl --user disable --now turing-display.service omarchy-sleep-watch.service 2>/dev/null || true
systemctl --user disable --now openrgb.service openrgb-color.service 2>/dev/null || true

info "removing the user units"
rm -f "$HOME/.config/systemd/user/turing-display.service" \
      "$HOME/.config/systemd/user/omarchy-sleep-watch.service" \
      "$HOME/.config/systemd/user/openrgb.service" \
      "$HOME/.config/systemd/user/openrgb-color.service"
systemctl --user daemon-reload

info "removing the helper commands"
rm -f "$HOME/.local/bin/omarchy-display-preview" \
      "$HOME/.local/bin/omarchy-display-theme" \
      "$HOME/.local/bin/omarchy-sleep-watch" \
      "$HOME/.local/bin/omarchy-rgb"

info "removing the sleep hooks"
rm -f "$HOME/.config/omarchy/hooks/sleep-resume.d/display" \
      "$HOME/.config/omarchy/hooks/sleep-resume.d/rgb"

if [[ "${1:-}" == "--with-rgb" ]]; then
  info "removing the udev rule"
  $SUDO rm -f /etc/udev/rules.d/99-usbmonitor.rules
  $SUDO udevadm control --reload-rules || true
fi

info "removing the upstream clone"
rm -rf "$TARGET"

info "the python packages were left in place, remove them with:"
info "  sudo pacman -Rns python-pyserial python-pillow python-numpy python-psutil"
info "  python-yaml python-pystray python-babel python-pyusb"
info "  python-pycryptodome python-requests python-darkdetect python-pip"
info "  openrgb liquidctl"
