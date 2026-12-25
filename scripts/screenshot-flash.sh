#!/bin/bash
# screenshot-flash — say "screenshot taken" with the shell's camera flash
# (quickshell/retro/osd/Screenshot.qml). Run after the capture, so the flash
# is never in the picture.
#   screenshot-flash.sh [message]
# Without the retro shell running (niri, a bare session) the message goes out
# as a notification instead. gsr-ui can run this as its screenshot "custom
# script"; it passes the saved file's path, which is then the message.
# Deps: quickshell, libnotify.

qs -c retro ipc call screenshot flash >/dev/null 2>&1 ||
  notify-send "Screenshot" "${1:-Saved}" -t 2000
