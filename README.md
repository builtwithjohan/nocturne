# Nocturne

Word-by-word synced lyrics that float on your Mac screen and light up one word
at a time, in time with the song playing in **Spotify** or **Apple Music**.

An open-source take on the idea behind paid apps like Verci — native, light, and
smooth. Menu-bar app, transparent click-through overlay, no account, no tracking.

![Sweep style preview](docs/sweep.png)

## How it works

- Reads the current track + playback position from Spotify / Apple Music via
  Apple Events (the same mechanism those apps expose to AppleScript).
- Fetches synced lyrics from [LRCLIB](https://lrclib.net) — a free, open,
  no-auth community lyrics database — and caches them on disk.
- Interpolates playback with a monotonic clock so highlighting stays smooth
  between the ~1 Hz polls.
- Draws the words in a borderless, click-through panel that floats above your
  windows on every Space.

### Word timing

Verci's paid edge is true per-word timing from a private source. It turns out
the **open** data covers this well:

- **Real word-level timing:** LRCLIB ships a word-synced payload (`lyricsfile`,
  with `start_ms` on every word) for many tracks. Nocturne uses it directly — true
  per-word highlighting, same as the paid apps. (Verified live: *Yellow* by
  Coldplay returns word-level timing.)
- **Enhanced LRC word tags** (`<mm:ss.xx>`) are also used directly when present.
- **Line-level only:** if a track has just line timing, Nocturne spreads each line
  across its words by length — still one-word-at-a-time, estimated within the line.

The menu shows which kind of timing the current track got. A ±timing nudge is
there for when a track is slightly off.

> Nocturne does **not** use Spotify's private lyrics endpoint or scrape Musixmatch —
> both need your login cookie or break terms of service.

## Install (easiest — no Xcode, no building)

Paste this one line into **Terminal** and press return:

```bash
curl -fsSL https://raw.githubusercontent.com/builtwithjohan/nocturne/main/install.sh | bash
```

It downloads the prebuilt app, installs it, and launches it. Look for the **♪**
icon in your menu bar (top-right). Play a song in Spotify or Apple Music, then
click **OK** when macOS asks to let Nocturne read what's playing. That's it.

The app is a universal build (Apple Silicon + Intel) and ad-hoc signed; it needs
no account and collects nothing.

## Build from source

Requires the Swift toolchain (Xcode Command Line Tools — no full Xcode needed).
Install those with `xcode-select --install` if you don't have them.

```bash
git clone https://github.com/builtwithjohan/nocturne.git
cd nocturne
./build.sh            # builds Nocturne.app (release) and ad-hoc signs it
open ./Nocturne.app   # launches the menu-bar app (look for the ♪ in the menu bar)
```

The build is **ad-hoc signed** (no Apple Developer account), so Gatekeeper may
warn the first time. Because you built it yourself from source it isn't
quarantined and should just open; if macOS still blocks it, right-click
`Nocturne.app` → **Open**, or run `xattr -dr com.apple.quarantine ./Nocturne.app`.

First time you play a song, macOS asks to let Nocturne control Spotify / Music —
click **OK**. If you miss it, the menu has an "Open Automation Settings" button.

Run the logic tests:

```bash
swift run NocturneCoreTests
```

Preview the styles without any music (also available as the **Preview** toggle in
the menu):

```bash
.build/release/Nocturne --render kinetic /tmp/kinetic.png
```

## Status / scope

- **Styles** (menu picker):
  - **Constellation** (default) — words scattered as a star-map joined by thin
    lines, the sung word brightens and bolds. (Matches Verci's reel hero shot.)
  - **Sweep** — color fills across each word left→right, the classic karaoke wipe.
  - **Stacked** — big words stacked vertically over the blurred album art
    (Spotify artwork; dark gradient otherwise).
  - **Messages** — lyric lines as alternating iMessage bubbles (grey left / blue
    right) building into a thread. (Verci's "Native Design".)
  - **Kinetic** — large current line + faint next line, words blur-fade in.
  - **Karaoke** — one slim clean line.
- **Controls:** style, font, size, text/highlight colors, screen position,
  show-while-paused, ±timing nudge, status checklist.
- **Where it shows:** a transparent, click-through overlay on your desktop,
  above your windows, on every Space and over full-screen apps. It does **not**
  draw on the macOS lock / login screen — on current macOS the window server
  won't composite an ordinary app's windows onto the lock surface, and the only
  route around that is a screensaver plugin (a different kind of build). So
  Nocturne is a desktop overlay, not a lock-screen one.

## License

MIT. Lyrics are provided by LRCLIB and its contributors.
