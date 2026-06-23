#!/usr/bin/env bash
#
# Uninstaller for yt-music-sync. Removes the scripts, systemd units and timer.
# Your music library and playlists.txt are LEFT UNTOUCHED.
#
set -euo pipefail
BIN="$HOME/.local/bin"
UNITS="$HOME/.config/systemd/user"

echo "==> Stopping and disabling timer..."
systemctl --user disable --now yt-music-sync.timer 2>/dev/null || true

echo "==> Removing units and scripts..."
rm -f "$UNITS/yt-music-sync.service" "$UNITS/yt-music-sync.timer"
rm -f "$BIN/yt-music-sync" "$BIN/yt-music-tag"
systemctl --user daemon-reload

echo "==> Done. Your music library and playlists.txt were not touched."
echo "    (To also drop background runs while logged out:  loginctl disable-linger \$USER)"
