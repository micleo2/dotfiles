#!/bin/sh
set -euo pipefail

# setup software from pacman
sudo pacman -S --needed fzf unixodbc f3d gum
# needed by hyprpm
sudo pacman -S --needed cmake cpio

# applications
sudo pacman -S --needed freecad obsidian blender inkscape spotify-launcher

sudo pacman -S --needed hyprpolkitagent
systemctl --user enable --now hyprpolkitagent.service

# everything hyprland.lua and the submaps shell out to:
#   quickshell            top bar, submap overlay and notification daemon (`qs -c retro`, `qs -c gw-idle`)
#   cliphist              clipboard history behind SUPER+SHIFT+V
#   libqalculate          `qalc`, the SUPER+U calculator scratchpad
#   hyprpicker            color picker in the screenshot submap
#   gpu-screen-recorder-ui  `gsr-ui-cli`, screenshots + recording
#   wl-clipboard          wl-copy/wl-paste, behind SUPER+V and the cliphist watchers
#   gtk3                  `gtk-launch`, how every SUPER+A entry starts its app
#   playerctl, wireplumber  media and volume keys
#   grim, slurp           screen capture + region select for scripts/screenshot.sh and scripts/ocr-region-select.sh
#   jq, libnotify         `hyprctl -j` parsing and `notify-send` in scripts/screenshot.sh
#   tesseract, tesseract-data-eng  OCR engine + English data for scripts/ocr-region-select.sh
#   wtype                 types Rocket League quick chats behind SUPER+N
sudo pacman -S --needed quickshell cliphist libqalculate hyprpicker gpu-screen-recorder-ui \
  wl-clipboard gtk3 playerctl wireplumber grim slurp jq libnotify tesseract tesseract-data-eng wtype

# from the AUR (paru is bootstrapped in arch-setup.sh):
#   voxtype-bin      dictation: hold SUPER+R, or toggle SUPER+SHIFT+R. The
#                    onnx-avx512 variant runs Parakeet streaming; switch to
#                    it with `sudo voxtype setup onnx --enable`
# VOXTYPE_VARIANTS=onnx-avx512 paru -S --needed voxtype-bin

# ALT+Tab switcher. Built from a pinned commit: release 4.5.0 (the AUR one)
# leaves out windows on named workspaces under hyprland 0.57, so every split.
# Go back to the AUR package once a newer release is out.
snappy=$(mktemp -d) &&
  git clone https://github.com/OpalAayan/snappy-switcher "$snappy" &&
  git -C "$snappy" checkout -q b04077e04a0ed628257fdffbaac54bb0b0d2cd5f &&
  make -C "$snappy" &&
  install -Dm755 "$snappy/snappy-switcher" ~/.local/bin/snappy-switcher
ln -sfn ~/dotfiles/.config/snappy-switcher ~/.config/snappy-switcher

# quickshell configs: `qs -c retro` (bar, submaps, notifications, keyboard
# layout viewer) lives in dotfiles, `qs -c gw-idle` in creative-synced.
mkdir -p ~/.config/quickshell
ln -sfn ~/dotfiles/.config/quickshell/retro ~/.config/quickshell/retro
ln -sfn ~/creative-synced/programming/qs/gw-idle ~/.config/quickshell/gw-idle

# QMK keyboards <-> quickshell: the bar chip, layout viewer (SUPER+U k) and
# live layer follow.  Firmware, keymaps, the exporter that writes the viewer's
# data to $XDG_STATE_HOME/quickshell/retro/keymap, and the udev rule all live
# in the keyboards repo; its setup.sh installs the toolchain and the rule.
#   python-hid   retro/services/qmk/qmk-bridge.py talks raw HID to the boards
sudo pacman -S --needed python-hid
gh repo clone micleo2/keyboards ~/oss/keyboards
~/oss/keyboards/setup.sh

# Claude usage chip and account switching (retro/services/Agents.qml). It runs
# agent-accounts, which machine-sync installs in ~/.local/bin; its agentd keeps
# the limits fresh. Install machine-sync with the one command the machines
# panel's "Add machine" shows on the sessions page (uv tool install … &&
# machine-sync setup <url> <code>): it writes its own door ssh_config and keys
# in ~/.config/machine-sync, so ~/.ssh/config needs no machine-archives host. The chip appears once the claude CLI is signed
# in. Accounts are per machine: add each extra one from the chip's popup ("Add
# account…"), which signs in through a private Chromium window in kitty. Never copy
# ~/.local/state/agent-accounts or ~/.claude/.credentials.json to another
# machine: a refresh token works once, so two copies sign each other out. Never
# /logout to change accounts either; it revokes the sign-in.
#   chromium   private window for signing in an added account
sudo pacman -S --needed chromium

# make xdg-open detect real MIME types (mimetype reads shared-mime-info DB,
# not libmagic which misclassifies 3D/font files)
sudo pacman -S --needed perl-file-mimeinfo

# setup hyprland config files.
ln -s ~/dotfiles/.config/hypr/ ~/.config/

# app launcher + web app scripts
mkdir -p ~/.local/bin
for s in app-launch-or-focus webapp-install webapp-launch webapp-launch-or-focus webapp-remove webapp-sync; do
  ln -sf ~/dotfiles/scripts/apps/$s ~/.local/bin/
done

ln -sf ~/dotfiles/scripts/retro-launcher ~/.local/bin/
ln -sf ~/dotfiles/scripts/sendto ~/.local/bin/
rm -f ~/.local/bin/ntfyupload # renamed to sendto

sudo pacman -S --needed hypridle
systemctl --user enable --now hypridle.service

# uwsm session environment
mkdir -p ~/.config/uwsm
ln -s ~/dotfiles/.config/uwsm/env ~/.config/uwsm/

# cursor
hyprpm add https://github.com/virtcode/hypr-dynamic-cursors &&
  hyprpm enable dynamic-cursors

# Allow kitty to handle Terminal=true .desktop apps.
paru -S --needed xdg-terminal-exec
echo 'kitty.desktop' >~/.config/xdg-terminals.list

# Install and setup yazi as the system file picker.
sudo pacman -S --needed yazi ffmpeg 7zip jq poppler fd ripgrep fzf zoxide resvg imagemagick
ln -s ~/dotfiles/.config/yazi/ ~/.config/
ya pkg install
paru -S xdg-desktop-portal-termfilechooser-hunkyburrito-git
ln -s ~/dotfiles/.config/xdg-desktop-portal/ ~/.config/
ln -s ~/dotfiles/.config/xdg-desktop-portal-termfilechooser/ ~/.config/
