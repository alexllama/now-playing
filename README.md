# Now Playing

An [Omarchy](https://omarchy.org/) bar widget for any MPRIS media player. Shows the current track as `Artist - Track` with a blurred album-art popup, playback controls, and a width option.

## Features

- **Generic MPRIS** — works with Feishin, Spotify, VLC, Chromium/Brave, and any other `org.mpris.MediaPlayer2` source; no app-specific filtering.
- **Bar label** — `Artist - Track`, hidden when there's no track, dimmed (but readable) when paused, and remembers the most recently played/paused player. Overflowing labels can scroll, or stay static with an ellipsis.
- **Title cleanup** — strips a duplicate artist prefix in the title, `(Official Video)` / promo tags, and a ` - Topic` artist suffix.
- **Popup** — left-click the label for blurred album art, track info, elapsed / total time, and vertically aligned previous / play-pause / next buttons. Art is blurred with `MultiEffect` over a translucent scrim and only loads while the popup is visible.
- **Controls** — middle-click the bar label toggles play/pause; right-click opens the Options popup with a bar width slider (120–320 px, default 200 px), previewed while dragging and persisted on release, plus a scrolling choice: `On`, `On hover only` (default), or `Off`.
- **No polling** — reactive bindings to MPRIS and PipeWire only.

## Install

Clone into your Omarchy plugins directory:

```bash
git clone git@github.com:alexllama/now-playing.git \
  ~/.config/omarchy/plugins/io.github.alexllama.now-playing
```

Add the plugin to the bar layout in `~/.config/omarchy/shell.json`:

```json
{
  "bar": {
    "layout": {
      "left": [
        { "id": "io.github.alexllama.now-playing" }
      ]
    }
  }
}
```

Then restart the shell (`omarchy-restart-shell`, or `Super + Escape` → Restart Shell).

## Configuration

The bar width (`maxWidth`, 120–320 px, default `200`) and scrolling (`scrollMode`: `"On"`, `"On hover only"`, or `"Off"`, default `"On hover only"`) can be changed from the right-click Options menu, or set in `~/.config/omarchy/shell.json`:

```json
{ "id": "io.github.alexllama.now-playing", "maxWidth": 240, "scrollMode": "On hover only" }
```

With `On hover only`, an overflowing label stays static (clipped with an ellipsis) until you hover the widget; with `Off`, it never scrolls.

## Known limitations

The popup shows the current MPRIS track and elapsed / total time, but does not identify the source app or browser tab. Chromium/Brave exposes one MPRIS player for the whole browser with no tab ID, so reliable per-tab app attribution is not possible without enabling Chrome DevTools Protocol and running a separate helper. Elapsed / total time is hidden for players that don't expose MPRIS `Position` and `Length` / `mpris:length`.

## Development

```bash
qmllint BarWidget.qml
omarchy plugin validate .
node --test tests/track-label.test.js
omarchy agent look plugin . --set labelOverride="Artist - Track" --set playingOverride=false --out /tmp/preview.png
```

`labelOverride` and `playingOverride` let the preview renderer show specific states without a live `bar` or MPRIS service.

## License

MIT
