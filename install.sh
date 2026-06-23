#!/usr/bin/env bash
#
# Installer for yt-music-sync. It is idempotent and safe to re-run after a pull.
#
#   ./install.sh            # install scripts, units, deps; print next steps
#   ./install.sh --enable   # also enable the 6-hourly timer + linger now
#
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN="$HOME/.local/bin"
UNITS="$HOME/.config/systemd/user"
LIBRARY="${YTMS_LIBRARY:-$HOME/Music/YouTube}"

say()  { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!! \033[0m %s\n' "$*"; }

# 1. system tools -----------------------------------------------------------
say "Checking system tools (yt-dlp, ffmpeg)..."
missing=()
for t in yt-dlp ffmpeg; do command -v "$t" >/dev/null || missing+=("$t"); done
if [ "${#missing[@]}" -gt 0 ]; then
  warn "Missing: ${missing[*]}"
  warn "Install them with your package manager, e.g.:  sudo pacman -S yt-dlp ffmpeg"
  warn "(Debian/Ubuntu: sudo apt install yt-dlp ffmpeg)"
  exit 1
fi
command -v fpcalc >/dev/null || warn "Optional 'chromaprint' (fpcalc) not found; it is not required."

# 2. python deps for the tagger --------------------------------------------
say "Installing Python deps (mutagen, musicbrainzngs, requests)..."
if ! python3 -m pip install --user mutagen musicbrainzngs requests >/dev/null 2>&1; then
  # Arch and other PEP-668 distros mark the env "externally managed"; these are
  # pure-Python user-site packages, so --break-system-packages is safe here.
  python3 -m pip install --user --break-system-packages mutagen musicbrainzngs requests
fi
python3 -c "import mutagen, musicbrainzngs, requests" \
  && say "Python deps OK." || { warn "Python deps failed to import."; exit 1; }

# 3. scripts ----------------------------------------------------------------
say "Installing scripts to $BIN..."
mkdir -p "$BIN"
install -m 0755 "$REPO/bin/yt-music-sync" "$BIN/yt-music-sync"
install -m 0755 "$REPO/bin/yt-music-tag"  "$BIN/yt-music-tag"
case ":$PATH:" in *":$BIN:"*) ;; *) warn "$BIN is not on your PATH; add it to your shell rc.";; esac

# 4. systemd user units -----------------------------------------------------
say "Installing systemd user units to $UNITS..."
mkdir -p "$UNITS"
install -m 0644 "$REPO/systemd/yt-music-sync.service" "$UNITS/yt-music-sync.service"
install -m 0644 "$REPO/systemd/yt-music-sync.timer"   "$UNITS/yt-music-sync.timer"
systemctl --user daemon-reload

# 5. library + playlists file ----------------------------------------------
say "Ensuring library at $LIBRARY..."
mkdir -p "$LIBRARY"
if [ ! -f "$LIBRARY/playlists.txt" ]; then
  cp "$REPO/examples/playlists.txt" "$LIBRARY/playlists.txt"
  say "Seeded $LIBRARY/playlists.txt (edit it to add playlists)."
fi

# 6. optionally enable the timer -------------------------------------------
if [ "${1:-}" = "--enable" ]; then
  say "Enabling timer + linger..."
  systemctl --user enable --now yt-music-sync.timer
  loginctl enable-linger "$USER" || warn "Could not enable linger (need it for logged-out runs)."
fi

cat <<EOF

$(say "Installed.")
Next steps:
  1. Log into YouTube in the browser yt-dlp reads cookies from (default: firefox),
     and make sure that browser keeps cookies (don't clear on close).
  2. Verify auth:
       yt-dlp --cookies-from-browser firefox --flat-playlist --playlist-end 1 \\
         --print "%(title)s" "https://www.youtube.com/playlist?list=WL"
  3. Discover your playlists, then edit the list:
       yt-music-sync --list
       \$EDITOR "$LIBRARY/playlists.txt"
  4. First sync (also tags metadata):
       yt-music-sync
  5. Turn on the background timer (if you didn't pass --enable):
       systemctl --user enable --now yt-music-sync.timer
       loginctl enable-linger "$USER"

See README.md for configuration (env vars), the tagging system, and troubleshooting.
EOF
