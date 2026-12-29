# Now Playing

An [Omarchy](https://omarchy.org/) bar widget for any MPRIS media player. Shows the current track as `Artist - Track` with a blurred album-art popup, playback controls, and a width option.

## Features

- **Generic MPRIS** — works with Feishin, Spotify, VLC, Chromium/Brave, and any other `org.mpris.MediaPlayer2` source; no app-specific filtering.
- **Bar label** — `Artist - Track`, hidden when there's no track, dimmed (but readable) when paused, and remembers the most recently played/paused player. Overflowing labels can scroll, or stay static with an ellipsis.
- **Title cleanup** — strips a duplicate artist prefix in the title, `(Official Video)` / promo tags, and a ` - Topic` artist suffix.
- **Popup** — left-click the label for blurred album art, track info, and vertically aligned previous / play-pause / next buttons. Art is blurred with `MultiEffect` over a translucent scrim and only loads while the popup is visible.
- **Source app row** — shows the app's icon and name, and focuses (or launches) that exact window when clicked. For browser PWAs, the app is only attributed when the window title actually matches the playing track or artist, so it won't guess the wrong tab.
- **Controls** — middle-click the bar label toggles play/pause; right-click opens the Options popup with a bar width slider (120–320 px, default 200 px), previewed while dragging and persisted on release, plus a scrolling choice: `On`, `On hover only` (default), or `Off`.
- **No polling** — reactive bindings to MPRIS, PipeWire, Hyprland, and Qt DesktopEntries only.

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

Chromium/Brave exposes a single MPRIS player for the whole browser (`Identity: "Brave Origin"`) with no tab or window ID. The widget attributes that track to a PWA window when the window title contains the track/artist, or when exactly one installed PWA window is open. With multiple PWA windows and no title match, it falls back to `Brave Origin` rather than guessing, and it cannot identify or control an individual browser tab. True per-tab sources would require enabling Chrome DevTools Protocol on the browser and running a separate helper process, which this plugin intentionally avoids.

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
