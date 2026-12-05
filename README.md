# Glint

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
  with `start_ms` on every word) for many tracks. Glint uses it directly — true
  per-word highlighting, same as the paid apps. (Verified live: *Yellow* by
  Coldplay returns word-level timing.)
- **Enhanced LRC word tags** (`<mm:ss.xx>`) are also used directly when present.
- **Line-level only:** if a track has just line timing, Glint spreads each line
  across its words by length — still one-word-at-a-time, estimated within the line.

The menu shows which kind of timing the current track got. A ±timing nudge is
there for when a track is slightly off.

> Glint does **not** use Spotify's private lyrics endpoint or scrape Musixmatch —
> both need your login cookie or break terms of service.

## Build & run

Requires the Swift toolchain (Xcode Command Line Tools — no full Xcode needed).

```bash
./build.sh            # builds Glint.app (release) and ad-hoc signs it
open ./Glint.app      # launches the menu-bar app
```

First time you play a song, macOS will ask to let Glint control Spotify / Music —
click **OK**. If you miss it, the menu has an "Open Automation Settings" button.

Run the logic tests:

```bash
swift run GlintCoreTests
```

Preview the styles without any music (also available as the **Preview** toggle in
the menu):

```bash
.build/release/Glint --render kinetic /tmp/kinetic.png
```

## Status / scope

- **Styles** (menu picker):
  - **Sweep** (default) — color fills across each word left→right, the classic
    karaoke wipe.
  - **Constellation** — words scattered as a star-map joined by thin lines, the
    sung word brightens and bolds. (Matches Verci's reel hero shot.)
  - **Stacked** — big words stacked vertically over the blurred album art
    (Spotify artwork; dark gradient otherwise).
  - **Messages** — lyric lines as alternating iMessage bubbles (grey left / blue
    right) building into a thread. (Verci's "Native Design".)
  - **Kinetic** — large current line + faint next line, words blur-fade in.
  - **Karaoke** — one slim clean line.
- **Controls:** style, font, size, text/highlight colors, screen position,
  show-while-paused, ±timing nudge, status checklist.
- **Lock screen:** v1 draws over the **desktop**. Whether the overlay also shows
  on the macOS *lock screen* is untested and likely needs private/screensaver
  APIs (ordinary apps can't normally draw there). To check: play a song, press
  ⌃⌘Q, and see if the words appear. The desktop overlay matches Verci's Windows
  behavior and is the achievable, open path regardless.

## License

MIT. Lyrics are provided by LRCLIB and its contributors.
