# yt-music-sync

Mirror your YouTube playlists to a local, max-quality Opus music library with
proper metadata and cover art, and keep it updating in the background.

It is built for local players like [Amberol](https://apps.gnome.org/Amberol/),
but the output is plain tagged `.opus` that any player can read.

## What it does

* Downloads every track in your chosen playlists as native Opus, copied from
  YouTube's best audio stream with no re-encoding, so there is no quality loss.
* Embeds metadata and cover art (title, artist, album, year, thumbnail) so your
  player shows real song info instead of filenames.
* Keeps one self-contained folder per playlist under your library.
* Syncs by adding only. A per-playlist archive means re-runs download only new
  tracks. Removing a track, or a whole playlist, on YouTube does not delete your
  local copy.
* Discovers new playlists on your own account and adds them automatically, with
  a filter so it ignores unrelated saved playlists.
* Cleans up metadata with `yt-music-tag`: it strips junk such as
  `[slowed + reverb]`, `(nightcore)`, `(lyrics)`, `[HD]` from titles, splits
  `Artist - Title`, and confirms against MusicBrainz to fill canonical artist,
  title, album, year, and real cover art. It is conservative and never applies a
  match it is not confident about.
* Runs every 6 hours in the background through a systemd user timer, even while
  you are logged out.

## How it works

```
                 +---------------------------------------------+
 systemd timer ->|  yt-music-sync                              |
  (every 6h)     |   1. discover your playlists (filtered)     |
                 |   2. merge new ones into playlists.txt      |
                 |   3. for each playlist URL:                 |
                 |        yt-dlp -> <library>/<playlist>/*.opus |
                 |        (skips IDs already in .archive.txt)  |
                 |   4. yt-music-tag on new files  ----------->|--> MusicBrainz
                 +---------------------------------------------+      + Cover Art
                                                                        Archive
```

There are two scripts:

| Script | Role |
|---|---|
| `yt-music-sync` | Discover and download playlists with yt-dlp, then run the tagger. |
| `yt-music-tag`  | Clean titles and enrich metadata and cover art from MusicBrainz. |

### Add-only and removal-safe behavior

Each playlist folder holds a hidden `.archive.txt` that lists the YouTube video
IDs already downloaded (yt-dlp's `--download-archive`). On every run yt-dlp skips
any ID in that file, so it only fetches new videos. The tool never deletes
anything from the library, and `playlists.txt` is only ever appended to, so
deleting things on YouTube has no effect on what you have already saved.

### Auto-discovery and the filter

Each run lists your playlists from `https://www.youtube.com/feed/playlists` and
appends any new URL to `playlists.txt`. To avoid pulling in unrelated saved
playlists, it only adds URLs that match `YTMS_DISCOVER_FILTER`. The default is
the `list=PLxxxx` prefix of your own channel's playlists. The `RD...` radio
mixes and the `LL` and `WL` (Liked and Watch Later) feeds are always excluded.
Playlists you saved from other channels are not auto-discovered, so add those to
`playlists.txt` by hand.

## Requirements

* `yt-dlp` and `ffmpeg` (system packages)
* Python 3 with `mutagen`, `musicbrainzngs`, and `requests` (the installer
  handles these)
* A browser logged into YouTube that yt-dlp can read cookies from (default
  `firefox`)
* `systemd`, for the background timer (optional; you can also run it by hand)

## Installation

```sh
git clone git@github.com:kagiyanagi/yt-music-sync.git ~/Code/yt-music-sync
cd ~/Code/yt-music-sync
./install.sh            # install scripts, systemd units, and python deps
./install.sh --enable   # the same, and also turn on the 6-hour timer now
```

The installer copies `bin/yt-music-sync` and `bin/yt-music-tag` to
`~/.local/bin`, copies the units to `~/.config/systemd/user`, ensures the
library and a starter `playlists.txt`, and prints the next steps.

If `yt-dlp` or `ffmpeg` are missing, the installer tells you the command to run,
for example `sudo pacman -S yt-dlp ffmpeg` on Arch or
`sudo apt install yt-dlp ffmpeg` on Debian and Ubuntu.

### First-time setup

yt-dlp reads your YouTube login from your browser's cookies, so:

1. Open the browser (default `firefox`), sign into youtube.com, and make sure it
   keeps cookies. Set History to "Remember history" and do not enable "delete
   cookies on close".
2. Verify that authentication works:
   ```sh
   yt-dlp --cookies-from-browser firefox --flat-playlist --playlist-end 1 \
     --print "%(title)s" "https://www.youtube.com/playlist?list=WL"
   ```
   A video title, rather than "playlist does not exist", means you are set.
3. Discover your playlists and curate the list:
   ```sh
   yt-music-sync --list                 # print discovered playlist URLs
   $EDITOR ~/Music/YouTube/playlists.txt
   ```
4. Run the first sync:
   ```sh
   yt-music-sync
   ```
5. Enable the background timer, if you did not use `--enable`:
   ```sh
   systemctl --user enable --now yt-music-sync.timer
   loginctl enable-linger "$USER"       # let it run while logged out
   ```

### Manual installation

```sh
cp bin/yt-music-sync bin/yt-music-tag ~/.local/bin/ && chmod +x ~/.local/bin/yt-music-*
cp systemd/yt-music-sync.* ~/.config/systemd/user/ && systemctl --user daemon-reload
python3 -m pip install --user --break-system-packages mutagen musicbrainzngs requests
mkdir -p ~/Music/YouTube && cp examples/playlists.txt ~/Music/YouTube/
```

## Configuration

Configuration is done with environment variables. The defaults are shown below.
Set them in your shell, or edit the `CONFIG` block at the top of
`bin/yt-music-sync`. For the systemd service, add `Environment=VAR=value` lines
to the `[Service]` section of `~/.config/systemd/user/yt-music-sync.service`.

| Variable | Used by | Default | Meaning |
|---|---|---|---|
| `YTMS_LIBRARY` | both | `~/Music/YouTube` | Where playlists are saved. |
| `YTMS_BROWSER` | sync | `firefox` | Browser for `--cookies-from-browser`. |
| `YTMS_DISCOVER_FILTER` | sync | `list=PLpfQ1K0J3dG` | Regex; only matching discovered URLs are auto-added. Empty means add all. |
| `YTMS_LOG` | sync | `~/.local/state/yt-music-sync.log` | Log file. |
| `YTMS_CONTACT` | tag | `amanme9285@gmail.com` | Contact string sent in the MusicBrainz User-Agent, as a courtesy. |

If you use a different YouTube account, run `yt-music-sync --list` and set
`YTMS_DISCOVER_FILTER` to the common `list=PL...` prefix of your own playlists
(the first dozen or so characters after `list=` are stable per channel), or
leave it empty and curate `playlists.txt` by hand.

## Usage

```sh
yt-music-sync                 # full sync: discover, download, and tag
yt-music-sync --list          # only print discovered playlists, download nothing

yt-music-tag                  # tag and clean the whole library, skip already-tagged
yt-music-tag --dry-run        # show what it would change, write nothing
yt-music-tag --limit 15 DIR   # only the first 15 untagged files under DIR
yt-music-tag --force          # re-process even already-tagged files
```

Monitoring the background timer:

```sh
systemctl --user list-timers yt-music-sync.timer   # next and last run
journalctl --user -u yt-music-sync.service -f      # service logs
tail -f ~/.local/state/yt-music-sync.log           # the script's own log
```

## The tagging system (yt-music-tag)

YouTube titles are messy, for example
`Alec benjamin - let me down slowly [Slowed Reverb]`, and the "artist" is often
just the uploading channel. `yt-music-tag` fixes this:

1. It cleans the title by stripping bracketed noise (`slowed`, `reverb`,
   `nightcore`, `lyrics`, `official video`, `HD`, `remix`, `AMV`, and so on) and
   a trailing free-text third segment, then splits it into the two `A - B`
   sides.
2. It looks the result up in MusicBrainz, trying both orderings (`A - B` and
   `B - A`), so both `Artist - Title` and `Title - Artist` resolve correctly.
3. In safe mode, it only applies canonical artist, title, album, year, and a
   Cover Art Archive image when the score is strong and the matched artist name
   actually matches. Otherwise it applies only the cleaned title and leaves the
   artist and existing artwork alone. It never writes a confidently wrong artist
   or album.
4. The change is reversible. The original YouTube title is saved to the
   `YTMS_YT_TITLE` tag, and each file is marked `YTMS_TAGGED` (`mb` or `clean`)
   so re-runs skip it.

To redo everything, for example after editing the script, run
`yt-music-tag --force`.

### Known limitations

* Slowed, nightcore, and remix tracks have different audio from the original, so
  they can only be matched by title text, never by acoustic fingerprint. Some
  stay as cleaned-only.
* Album and year sometimes resolve to a compilation or live release, such as a
  greatest-hits set or a soundtrack sampler, rather than the original studio
  album. The artist and title are still correct.
* With regular YouTube sources, an unmatched track's artist may be the uploader
  or channel name. YouTube Music sources give cleaner data.

## File layout

```
~/Music/YouTube/                 # library (YTMS_LIBRARY)
|-- playlists.txt                # your playlist URLs (appended to, never pruned)
|-- aesthetic _ lofi/
|   |-- .archive.txt             # downloaded video IDs for this playlist
|   `-- *.opus                   # tagged tracks
`-- ...

~/.local/bin/yt-music-sync       # installed scripts
~/.local/bin/yt-music-tag
~/.config/systemd/user/yt-music-sync.{service,timer}
~/.local/state/yt-music-sync.log
```

## Troubleshooting

| Symptom | Fix |
|---|---|
| `401 Unauthorized`, "playlist does not exist", or empty discovery | You are not logged into YouTube in the cookie browser, or it clears cookies on close. Log in, disable cookie clearing, then re-check with the verify command above. |
| `Extracted 0 cookies from firefox` | Same cause: the browser profile has no YouTube session. |
| `module mutagen was not found` | Run `python3 -m pip install --user --break-system-packages mutagen musicbrainzngs requests`. |
| Discovery pulls playlists you do not want | Tighten `YTMS_DISCOVER_FILTER`, or set it empty and curate `playlists.txt` by hand. |
| A track got the wrong artist or album | Tagging is conservative but not perfect. Originals are in `YTMS_YT_TITLE`; fix the tag in your player, or adjust the script and run `--force`. |
| The timer never runs while logged out | Run `loginctl enable-linger "$USER"`. |

## Uninstall

```sh
./uninstall.sh     # remove scripts, units, and the timer; the library is kept
```

## Design choices

* Opus with no re-encoding is the highest quality YouTube actually serves;
  transcoding to FLAC would only inflate already-lossy audio.
* Per-playlist folders with a per-playlist archive keep each playlist a complete,
  independent collection and make the add-only behavior easy to reason about.
* Safe tagging never trades correctness for tidiness. A cleaned title is better
  than a wrong artist.

## License

Personal project. Use freely.
