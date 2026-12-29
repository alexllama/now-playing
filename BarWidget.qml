import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "MediaModel.js" as MediaModel
import "TrackLabel.js" as TrackLabel

BarWidget {
  id: root
  moduleName: "io.github.alexllama.now-playing"

  readonly property color fgColor: bar ? bar.barForeground : Commons.Color.foreground
  readonly property color dimFgColor: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  // Any MPRIS player works here; no app-specific filtering.
  readonly property var players: Mpris.players ? Mpris.players.values : []
  readonly property var nodes: Pipewire.nodes ? Pipewire.nodes.values : []
  readonly property var playbackStreams: {
    var list = []
    for (var i = 0; i < nodes.length; i++) {
      var n = nodes[i]
      if (n && n.isStream && MediaModel.isPlaybackStream(n) && n.audio) list.push(n)
    }
    return list
  }

  PwObjectTracker { objects: root.players.length > 0 ? root.playbackStreams : [] }

  property int mprisRevision: 0

  readonly property var activePlayer: {
    var revision = root.mprisRevision
    return root.selectActivePlayer()
  }

  property int maxWidth: Math.max(120, Math.min(320, Number(setting("maxWidth", 200)) || 200))
  // "On", "On hover only", "Off" — writable for `omarchy agent look plugin --set`.
  property string scrollMode: validScrollMode(setting("scrollMode", "On hover only"))
  readonly property bool scrollAllowed: root.scrollMode === "On"
    || (root.scrollMode === "On hover only" && labelMouseArea.containsMouse)

  // Writable so `omarchy agent look plugin --set` can render each state.
  property string labelOverride: ""
  property bool playingOverride: false
  property string trackLabel: ""
  property bool isPlaying: false
  property bool popupOpen: false
  property bool optionsOpen: false
  readonly property bool hasMedia: trackLabel !== ""
  property int hyprRevision: 0
  property string lastActiveKey: ""
  property string resolvedKey: ""
  property string resolvedClass: ""
  property string resolvedAddress: ""
  property string resolvedName: ""
  property string resolvedIcon: ""
  readonly property string appName: resolvedName
  readonly property string appIcon: resolvedIcon
  readonly property string appIconSource: iconSourceFor(resolvedIcon)
  readonly property bool acceptsUnderFullscreen: true
  readonly property bool scrolling: scrollAnim.running

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  visible: hasMedia
  implicitWidth: hasMedia ? scrollClip.width + Style.space(8) : 0
  implicitHeight: barSize

  function playerKey(player) {
    return MediaModel.playerKey(player)
  }

  function desktopEntryId(player) {
    var entry = String(player && player.desktopEntry || "")
    if (entry.endsWith(".desktop")) entry = entry.slice(0, -8)
    return entry
  }

  function isGenericDesktopEntry(entry) {
    var e = String(entry || "").toLowerCase()
    return e === "" || e === "chromium-browser" || e === "brave-browser" || e === "google-chrome"
      || e === "firefox" || e === "vivaldi-stable" || e === "brave-origin" || e === "brave-browser-stable"
  }

  function isBrowserIdentity(identity) {
    var s = String(identity || "").toLowerCase()
    return s.indexOf("brave") !== -1 || s.indexOf("chrom") !== -1 || s.indexOf("firefox") !== -1
      || s.indexOf("vivaldi") !== -1
  }

  function desktopApps() {
    var de = null
    try { de = DesktopEntries } catch (e) { de = null }
    if (!de || !de.applications || !de.applications.values) return []
    return de.applications.values
  }

  function desktopEntryFor(player) {
    var entry = desktopEntryId(player)
    if (isGenericDesktopEntry(entry)) return null
    var lower = entry.toLowerCase()
    var apps = desktopApps()
    for (var i = 0; i < apps.length; i++) {
      var app = apps[i]
      if (!app || !app.id) continue
      var id = String(app.id || "").toLowerCase()
      if (id === lower || id === lower + ".desktop") return app
      if (app.startupClass && String(app.startupClass).toLowerCase() === lower) return app
    }
    var de = null
    try { de = DesktopEntries } catch (e) { de = null }
    if (de && typeof de.byId === "function")
      return de.byId(entry) || de.byId(entry + ".desktop") || de.byId(lower) || de.byId(lower + ".desktop") || null
    return null
  }

  function desktopEntryByIdentity(identity) {
    var name = String(identity || "").trim().toLowerCase()
    if (!name || isBrowserIdentity(name)) return null
    var slug = name.replace(/[^a-z0-9]+/g, "-")
    var apps = desktopApps()
    for (var i = 0; i < apps.length; i++) {
      var app = apps[i]
      if (!app || !app.id) continue
      var id = String(app.id || "").toLowerCase()
      var entryName = String(app.name || "").toLowerCase()
      if (id === slug || id === name || entryName === name)
        return app
    }
    return null
  }

  // Hyprland exposes each window's class/appId, which is what distinguishes
  // PWAs (brave-youtube.com__-Default) from generic browser windows. Same
  // source as the workspaces plugin.
  function hyprWindows() {
    var revision = root.hyprRevision
    var list = []
    try { list = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : [] } catch (e) { list = [] }
    return list
  }

  function appIdOf(toplevel) {
    if (!toplevel) return ""
    try { if (toplevel.wayland && toplevel.wayland.appId) return String(toplevel.wayland.appId) } catch (e) {}
    try { if (toplevel.lastIpcObject && toplevel.lastIpcObject["class"]) return String(toplevel.lastIpcObject["class"]) } catch (e) {}
    return ""
  }

  function titleOf(toplevel) {
    if (!toplevel) return ""
    try { if (toplevel.title) return String(toplevel.title) } catch (e) {}
    try { if (toplevel.lastIpcObject && toplevel.lastIpcObject.title) return String(toplevel.lastIpcObject.title) } catch (e) {}
    return ""
  }

  function addressOf(toplevel) {
    try { return String((toplevel.lastIpcObject && toplevel.lastIpcObject.address) || "") } catch (e) { return "" }
  }

  function focusOrderOf(toplevel) {
    try {
      var ipc = toplevel.lastIpcObject
      return ipc && ipc.focusHistoryID !== undefined ? Number(ipc.focusHistoryID) : 9999
    } catch (e) { return 9999 }
  }

  function minimizedOf(toplevel) {
    try { return !!(toplevel.lastIpcObject && toplevel.lastIpcObject.minimized) } catch (e) { return false }
  }

  function desktopEntryByClass(appId) {
    var cls = String(appId || "").toLowerCase()
    if (!cls) return null
    var apps = desktopApps()
    for (var i = 0; i < apps.length; i++) {
      var app = apps[i]
      if (!app) continue
      var sc = String(app.startupClass || "").toLowerCase()
      var id = String(app.id || "").toLowerCase()
      if (sc && sc === cls) return app
      if (id === cls || id === cls + ".desktop") return app
    }
    return null
  }

  function prettyClassName(appId) {
    var s = String(appId || "")
    if (!s || isGenericDesktopEntry(s)) return ""
    var lower = s.toLowerCase()
    var pretty = lower.replace(/^(brave|chrome|chromium|firefox|vivaldi|edge|zen)-/, "")
    if (pretty.indexOf("youtube.com") !== -1) return pretty.indexOf("music.") !== -1 ? "YouTube Music" : "YouTube"
    pretty = pretty.replace(/-?default$/i, "").replace(/__.*$/, "").replace(/\.[a-z]{2,}$/i, "").replace(/^www\./, "")
    if (!pretty) return ""
    return pretty.charAt(0).toUpperCase() + pretty.slice(1)
  }

  function iconSourceFor(name) {
    var value = String(name || "")
    if (!value) return ""
    if (value.indexOf("file://") === 0 || value.indexOf("image://") === 0) return value
    if (value.charAt(0) === "/")
      return "file://" + value.split("/").filter(function(part) { return part !== "" }).map(encodeURIComponent).join("/")
    return Quickshell.iconPath(value, true) || ""
  }

  function sourceKey(player) {
    return MediaModel.playerKey(player) + "|" + String(player.trackTitle || "") + "|" + String(player.trackArtist || "")
  }

  // A browser's MPRIS player has no tab/window id, so only consider its own
  // browser/PWA windows (never unrelated desktop apps that happen to be open).
  function browserWindowFor(appId, identity) {
    var family = String(identity || "").toLowerCase().split(/\s+/)[0]
    if (family && (family.indexOf("brave") !== -1 || family.indexOf("chrom") !== -1
                   || family.indexOf("firefox") !== -1 || family.indexOf("vivaldi") !== -1)) {
      if (appId.indexOf(family) === 0 || (family.indexOf("chrom") !== -1
          && (appId.indexOf("brave") === 0 || appId.indexOf("chrome") === 0 || appId.indexOf("chromium") === 0)))
        return true
    }
    return appId.indexOf("__") !== -1 || /\.[a-z]{2,}(__|$)/i.test(appId)
  }

  // Installed PWA window: a browser-created window class that maps to a real
  // .desktop entry via StartupWMClass (e.g. brave-youtube.com__-Default ->
  // YouTube). Unlike generic browser windows, these are distinct media apps.
  function isInstalledPwaWindow(win, player) {
    var appId = appIdOf(win)
    if (!appId || isGenericDesktopEntry(appId)) return false
    if (!browserWindowFor(appId.toLowerCase(), player ? player.identity : "")) return false
    return !!desktopEntryByClass(appId)
  }

  function scoreWindow(win, player, allowUniquePwa) {
    var appId = appIdOf(win).toLowerCase()
    var title = titleOf(win).toLowerCase()
    if (!appId && !title) return -1000

    var desktop = desktopEntryId(player).toLowerCase()
    var identity = String(player.identity || "").toLowerCase()
    var identitySlug = identity.replace(/\s+/g, "-")
    var browserish = browserWindowFor(appId, identity)
    var generic = isBrowserIdentity(identity) || (isGenericDesktopEntry(desktop) && browserish)
    var trackTitle = String(player.trackTitle || "").toLowerCase()
    var trackArtist = String(player.trackArtist || "").toLowerCase()
    var titleMatch = (trackTitle.length > 3 && title.indexOf(trackTitle) !== -1)
      || (trackArtist.length > 2 && title.indexOf(trackArtist) !== -1)
    var score = 0

    if (generic) {
      // Chromium/Brave exposes one MPRIS player for all tabs with no tab id.
      // A title containing the track/artist is definitive. With no title
      // match, only attribute to a single installed PWA window — guessing
      // among several open PWAs would mislabel the playing app.
      if (!browserish || isGenericDesktopEntry(appId) || appId === identitySlug)
        return -1000
      if (titleMatch) score += 60
      else if (allowUniquePwa && desktopEntryByClass(appId)) score += 20
      else return -1000
    }

    if (!isGenericDesktopEntry(desktop) && (appId === desktop || appId === desktop + ".desktop")) score += 120
    if (identity && !isBrowserIdentity(identity) && (appId === identitySlug || appId.indexOf(identitySlug) !== -1)) score += 90
    if (identity && !isBrowserIdentity(identity) && title.indexOf(identity) !== -1) score += 40

    // A StartupWMClass match means this is a distinct app/PWA window, not a
    // plain browser window.
    if (desktopEntryByClass(appId)) score += 50

    if (titleMatch) {
      if (trackTitle.length > 3 && title.indexOf(trackTitle) !== -1) score += 70
      if (trackArtist.length > 2 && title.indexOf(trackArtist) !== -1) score += 25
    }

    // Focus recency breaks ties between multiple media-capable PWAs. Combined
    // with the per-track latch below, this follows the window that was active
    // when the track started rather than drifting as focus changes.
    var order = focusOrderOf(win)
    if (order === 0) score += 45
    else if (order < 900) score += Math.max(0, 30 - order * 3)

    if (generic && score < 25) return -1000
    if (!generic && score <= 0) return -1000
    return score
  }

  function uniquePwaFor(player, wins) {
    var found = null
    var count = 0
    for (var i = 0; i < wins.length; i++) {
      if (isInstalledPwaWindow(wins[i], player)) { found = wins[i]; count++ }
    }
    return count === 1 ? found : null
  }

  function bestWindowFor(player, wins) {
    var uniquePwa = uniquePwaFor(player, wins)
    var best = null
    var bestScore = -1000
    for (var i = 0; i < wins.length; i++) {
      var score = scoreWindow(wins[i], player, wins[i] === uniquePwa)
      if (score > bestScore) { bestScore = score; best = wins[i] }
    }
    return best
  }

  function resolveSourceWindow(force) {
    var p = root.activePlayer
    if (!p) {
      root.resolvedKey = ""
      root.resolvedClass = ""
      root.resolvedAddress = ""
      root.resolvedName = ""
      root.resolvedIcon = ""
      return
    }
    var key = root.sourceKey(p)
    var wins = root.hyprWindows()
    var latchedWin = null
    if (!force && key === root.resolvedKey && root.resolvedAddress) {
      for (var i = 0; i < wins.length; i++) {
        if (addressOf(wins[i]) === root.resolvedAddress) { latchedWin = wins[i]; break }
      }
    }
    var win = latchedWin || bestWindowFor(p, wins)
    if (!win) {
      root.resolvedKey = ""
      root.resolvedClass = ""
      root.resolvedAddress = ""
      var direct = desktopEntryFor(p) || desktopEntryByIdentity(p.identity)
      var genericBrowser = isGenericDesktopEntry(desktopEntryId(p)) || isBrowserIdentity(String(p.identity || ""))
      root.resolvedName = genericBrowser
        ? String(p.identity || "")
        : (direct && direct.name ? String(direct.name) : String(p.identity || desktopEntryId(p)))
      var icon = direct && direct.icon ? String(direct.icon) : ""
      if (!icon && genericBrowser) icon = String(p.identity || "").toLowerCase().replace(/\s+/g, "-")
      root.resolvedIcon = icon
        return
    }

    var cls = appIdOf(win)
    var entry = desktopEntryByClass(cls) || desktopEntryFor(p)
    var name = entry && entry.name ? String(entry.name) : prettyClassName(cls)
    if (!name) name = String(p.identity || desktopEntryId(p))
    root.resolvedKey = key
    root.resolvedClass = cls
    root.resolvedAddress = addressOf(win)
    root.resolvedName = name
    root.resolvedIcon = entry && entry.icon ? String(entry.icon) : (!isGenericDesktopEntry(cls) ? cls : "")
  }

  function activateWindow(win) {
    var addr = addressOf(win)
    if (addr && addr.indexOf("0x") !== 0) addr = "0x" + addr
    if (/^0x[0-9a-f]+$/i.test(addr)) {
      var target = "window = \"address:" + addr + "\""
      if (minimizedOf(win)) {
        var monitor = Hyprland.focusedMonitor
        var ws = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
        if (ws >= 1) Hyprland.dispatch("hl.dsp.window.move({ workspace = \"" + ws + "\", " + target + " })")
      }
      Hyprland.dispatch("hl.dsp.focus({ " + target + " })")
      return
    }
    try { if (win.activate) win.activate() } catch (e) {}
  }

  function focusPlayerApp() {
    var p = root.activePlayer
    if (!p) return
    var wins = root.hyprWindows()
    var target = null
    if (root.resolvedAddress) {
      for (var i = 0; i < wins.length; i++) {
        if (addressOf(wins[i]) === root.resolvedAddress) { target = wins[i]; break }
      }
    }
    if (!target) {
      root.resolveSourceWindow(true)
      wins = root.hyprWindows()
      for (var j = 0; j < wins.length; j++) {
        if (root.resolvedAddress && addressOf(wins[j]) === root.resolvedAddress) { target = wins[j]; break }
      }
    }
    if (target) {
      root.activateWindow(target)
      return
    }

    if (isGenericDesktopEntry(desktopEntryId(p)) || isBrowserIdentity(String(p.identity || "")))
      return

    var entry = desktopEntryFor(p)
    var focusClass = entry && entry.startupClass ? String(entry.startupClass) : ""
    if (!focusClass) focusClass = desktopEntryId(p)
    if (focusClass && !isGenericDesktopEntry(focusClass) && Util && Util.execArgv)
      Util.execArgv(["hyprctl", "dispatch", "focuswindow", "class:^(" + focusClass.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + ")$"])
  }

  function selectActivePlayer() {
    var list = root.players

    // Prefer an actively playing player with a live audio stream, then any
    // playing player, then a proxy such as playerctld.
    var playingStream = null
    var playing = null
    var proxy = null
    for (var j = 0; j < list.length; j++) {
      var p = list[j]
      if (!p || !p.isPlaying) continue
      if (MediaModel.isProxyPlayer(p)) {
        if (!proxy) proxy = p
        continue
      }
      if (!playing) playing = p
      if (!playingStream && MediaModel.playerHasPlaybackStream(p, root.playbackStreams)) playingStream = p
    }
    if (playingStream) return playingStream
    if (playing) return playing
    if (proxy) return proxy

    // Paused: keep the most recently played track visible, dimmed.
    var fallback = null
    for (var k = 0; k < list.length; k++) {
      var q = list[k]
      if (!q || !MediaModel.hasShownTrack(q)) continue
      if (root.lastActiveKey && MediaModel.playerKey(q) === root.lastActiveKey) return q
      if (!fallback) fallback = q
    }
    return fallback
  }

  function runMediaAction(action) {
    var p = root.activePlayer
    if (!p) return
    if (action === "playPause") {
      if (p.isPlaying && p.canPause) p.pause()
      else if (!p.isPlaying && p.canPlay) p.play()
      else if (p.canTogglePlaying) p.togglePlaying()
    } else if (action === "next" && p.canGoNext) {
      p.next()
    } else if (action === "previous" && p.canGoPrevious) {
      p.previous()
    }
  }

  function validScrollMode(value) {
    var mode = String(value === undefined || value === null ? "" : value)
    return mode === "On" || mode === "Off" || mode === "On hover only" ? mode : "On hover only"
  }

  function persistSetting(key, value) {
    var entry = { id: root.moduleName }
    for (var k in root.settings) {
      if (k !== "id") entry[k] = root.settings[k]
    }
    entry[key] = value
    root.settings = entry
    if (bar && bar.shell && typeof bar.shell.updateEntryInline === "function")
      bar.shell.updateEntryInline(root.moduleName, entry)
  }

  function setWidth(value) {
    var next = Math.max(120, Math.min(320, Math.round(Number(value) || 200)))
    root.maxWidth = next
    root.persistSetting("maxWidth", next)
  }

  function setScrollMode(value) {
    var next = root.validScrollMode(value)
    root.scrollMode = next
    root.persistSetting("scrollMode", next)
  }

  function close() {
    root.popupOpen = false
    root.optionsOpen = false
  }

  function resetScrollPosition() {
    if (scrollAnim.running) return
    labelText.x = labelText.needsScroll
      ? 0
      : Math.max(0, (scrollClip.width - labelText.implicitWidth) / 2)
  }

  function syncState() {
    var p = root.activePlayer
    root.trackLabel = root.labelOverride !== ""
      ? root.labelOverride
      : (p ? TrackLabel.label(p.trackArtist || "", p.trackTitle || "") : "")
    root.isPlaying = root.playingOverride || !!(p && p.isPlaying)
    root.resolveSourceWindow(false)
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "windowadded" || name === "windowremoved" || name === "windowtitlev2"
          || name === "activewindowv2" || name === "changeworkspace" || name === "configreloaded") {
        try { Hyprland.refreshToplevels() } catch (e) {}
        root.hyprRevision++
        root.resolveSourceWindow(false)
      }
    }
  }

  onActivePlayerChanged: root.syncState()
  onMprisRevisionChanged: root.syncState()
  onLabelOverrideChanged: root.syncState()
  onPlayingOverrideChanged: root.syncState()

  // Reactive notifications from every live player, so selection and the label
  // update on metadata/state changes without polling.
  Instantiator {
    model: root.players
    delegate: Connections {
      required property var modelData
      target: modelData
      function onIsPlayingChanged() {
        if (modelData && modelData.isPlaying) root.lastActiveKey = MediaModel.playerKey(modelData)
        root.mprisRevision++
      }
      function onTrackTitleChanged() { root.mprisRevision++ }
      function onTrackArtistChanged() { root.mprisRevision++ }
    }
  }

  onPlayersChanged: root.syncState()

  onHasMediaChanged: if (!root.hasMedia) root.close()

  Component.onCompleted: {
    root.syncState()
    Qt.callLater(root.resetScrollPosition)
  }

  Item {
    id: scrollClip
    anchors.centerIn: parent
    width: root.maxWidth
    height: barSize
    clip: true

    Text {
      id: labelText
      textFormat: Text.PlainText
      text: root.trackLabel
      color: root.fgColor
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      anchors.verticalCenter: parent.verticalCenter
      opacity: root.isPlaying ? 1.0 : 0.62

      property bool needsScroll: implicitWidth > scrollClip.width
      property bool scrollActive: scrollAnim.running

      // When not scrolling, clip an overflowing label with an ellipsis so it
      // stays readable without the distraction of a moving marquee.
      width: scrollActive || !needsScroll ? implicitWidth : scrollClip.width
      elide: scrollActive || !needsScroll ? Text.ElideNone : Text.ElideRight

      Behavior on opacity {
        NumberAnimation { duration: Style.duration(160) }
      }

      // Each frame of the marquee redraws the bar, so it only runs while
      // playing, overflowing, scrolling is enabled, and actually visible.
      NumberAnimation on x {
        id: scrollAnim
        running: root.scrollAllowed && labelText.needsScroll && root.isPlaying && root.visible
          && (!root.bar || (!root.bar.barHidden && !root.bar.sessionLocked))
          && !root.underFullscreen && !root.popupOpen && !root.optionsOpen
          && !root.vertical && !Style.reduceMotion
        onRunningChanged: root.resetScrollPosition()
        loops: Animation.Infinite
        duration: Style.duration(Math.max(6000, labelText.implicitWidth * 25))
        from: 0
        to: -(labelText.implicitWidth + Style.space(20))
        easing.type: Easing.Linear
      }
    }
  }

  onMaxWidthChanged: {
    if (scrollAnim.running) scrollAnim.restart()
    root.resetScrollPosition()
  }
  onTrackLabelChanged: Qt.callLater(root.resetScrollPosition)

  MouseArea {
    id: labelMouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: root.hasMedia ? Qt.PointingHandCursor : Qt.ArrowCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

    onClicked: function(mouse) {
      if (mouse.button === Qt.RightButton) {
        root.optionsOpen = !root.optionsOpen
        root.popupOpen = false
      } else if (mouse.button === Qt.LeftButton) {
        root.popupOpen = !root.popupOpen
        root.optionsOpen = false
      } else if (mouse.button === Qt.MiddleButton) {
        root.runMediaAction("playPause")
      }
    }

    onEntered: if (bar) bar.showTooltip(root, root.hasMedia ? root.trackLabel : strings.t("tooltip.empty"))
    onExited: if (bar) bar.hideTooltip(root)
  }

  PopupCard {
    id: trackPopup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: trackPopup.fittedContentWidth(Style.space(320))
    contentHeight: trackPopup.fittedContentHeight(popupColumn.implicitHeight)

    // Blurred album art bleeds past the popup's padding to fill the card.
    Rectangle {
      id: blurredArt
      color: "transparent"
      anchors.fill: parent
      anchors.leftMargin: -(trackPopup.padding + Border.left(trackPopup.borderSpec))
      anchors.rightMargin: -(trackPopup.padding + Border.right(trackPopup.borderSpec))
      anchors.topMargin: -(trackPopup.padding + Border.top(trackPopup.borderSpec))
      anchors.bottomMargin: -(trackPopup.padding + Border.bottom(trackPopup.borderSpec))
      radius: Style.cornerRadius
      clip: true
      visible: bgArt.status === Image.Ready

      SizedImage {
        id: bgArt
        anchors.fill: parent
        crop: true
        cache: true
        url: trackPopup.visible && root.activePlayer ? (root.activePlayer.trackArtUrl || "") : ""
      }

      MultiEffect {
        anchors.fill: bgArt
        source: bgArt
        autoPaddingEnabled: false
        blurEnabled: bgArt.status === Image.Ready
        blur: 1.0
        blurMax: 40
        blurMultiplier: 1.2
        saturation: 0.2
        brightness: -0.12
      }

      Rectangle {
        anchors.fill: parent
        color: Commons.Color.popups.background
        opacity: 0.62
      }
    }

    // BorderSurface's own border sits behind its children; redraw it above
    // the bleeding background when the blurred art is active.
    BorderOverlay {
      anchors.fill: parent
      anchors.leftMargin: -(trackPopup.padding + Border.left(trackPopup.borderSpec))
      anchors.rightMargin: -(trackPopup.padding + Border.right(trackPopup.borderSpec))
      anchors.topMargin: -(trackPopup.padding + Border.top(trackPopup.borderSpec))
      anchors.bottomMargin: -(trackPopup.padding + Border.bottom(trackPopup.borderSpec))
      radius: Style.cornerRadius
      borderSpec: trackPopup.borderSpec
      visible: blurredArt.visible
    }

    Column {
      id: popupColumn
      width: parent.width
      spacing: Style.space(10)

      Row {
        width: parent.width
        spacing: Style.space(10)

        BorderSurface {
          width: Style.space(64)
          height: Style.space(64)
          radius: Style.spacing.labelGap
          color: Style.normalFillFor(root.fgColor, Commons.Color.accent)
          borderSpec: Border.controlSpec("normal", root.fgColor, Commons.Color.accent)

          SizedImage {
            id: albumArt
            anchors.fill: parent
            anchors.margins: Style.space(2)
            crop: true
            cache: false
            url: trackPopup.visible && root.activePlayer ? (root.activePlayer.trackArtUrl || "") : ""
            visible: String(url) !== "" && status === Image.Ready
          }

          Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            visible: albumArt.status !== Image.Ready
            text: "󰝚"
            color: root.fgColor
            font.family: root.fontFamily
            font.pixelSize: Style.font.displayLarge
          }
        }

        Column {
          spacing: Style.space(4)
          width: parent.width - Style.space(74)

          Text {
            textFormat: Text.PlainText
            text: root.activePlayer ? (root.activePlayer.trackTitle || strings.t("popup.nothingPlaying")) : strings.t("popup.nothingPlaying")
            color: root.fgColor
            font.family: root.fontFamily
            font.pixelSize: Style.font.subtitle
            font.bold: true
            elide: Text.ElideRight
            width: parent.width
          }

          Text {
            textFormat: Text.PlainText
            text: root.activePlayer ? (root.activePlayer.trackArtist || "") : ""
            color: root.dimFgColor
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            elide: Text.ElideRight
            width: parent.width
            visible: text !== ""
          }

          Text {
            textFormat: Text.PlainText
            text: root.activePlayer ? (root.activePlayer.trackAlbum || "") : ""
            color: root.dimFgColor
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
            width: parent.width
            visible: text !== ""
          }

          Item {
            id: appRow
            width: parent.width
            height: Style.space(18)
            visible: root.appName !== ""

            Image {
              id: sourceAppIcon
              width: Style.space(14)
              height: Style.space(14)
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              fillMode: Image.PreserveAspectFit
              sourceSize.width: Math.round(width * Screen.devicePixelRatio)
              sourceSize.height: Math.round(height * Screen.devicePixelRatio)
              source: root.appIconSource
              visible: source !== ""
            }

            Text {
              id: sourceAppFallback
              textFormat: Text.PlainText
              text: "󰝚"
              color: root.dimFgColor
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              visible: !sourceAppIcon.visible
            }

            Text {
              textFormat: Text.PlainText
              text: root.appName
              color: root.dimFgColor
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
              anchors.left: parent.left
              anchors.leftMargin: Style.space(20)
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: root.focusPlayerApp()
            }
          }
        }
      }

      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.space(6)
        LayoutMirroring.enabled: false
        LayoutMirroring.childrenInherit: true

        Button {
          iconText: "󰒮"
          foreground: root.fgColor
          horizontalPadding: Style.spacing.controlPaddingX
          verticalPadding: 0
          implicitHeight: Style.space(34)
          implicitWidth: Style.space(34)
          iconSize: Style.font.iconLarge
          enabled: !!root.activePlayer && !!root.activePlayer.canGoPrevious
          opacity: enabled ? 1.0 : 0.4
          onClicked: root.runMediaAction("previous")
        }

        Button {
          iconText: root.activePlayer && root.activePlayer.isPlaying ? "󰏤" : "󰐊"
          foreground: root.fgColor
          horizontalPadding: Style.spacing.controlPaddingX
          verticalPadding: 0
          implicitHeight: Style.space(34)
          implicitWidth: Style.space(34)
          iconSize: Style.font.iconLarge
          enabled: !!root.activePlayer && (!!root.activePlayer.canTogglePlaying || !!root.activePlayer.canPlay || !!root.activePlayer.canPause)
          opacity: enabled ? 1.0 : 0.4
          onClicked: root.runMediaAction("playPause")
        }

        Button {
          iconText: "󰒭"
          foreground: root.fgColor
          horizontalPadding: Style.spacing.controlPaddingX
          verticalPadding: 0
          implicitHeight: Style.space(34)
          implicitWidth: Style.space(34)
          iconSize: Style.font.iconLarge
          enabled: !!root.activePlayer && !!root.activePlayer.canGoNext
          opacity: enabled ? 1.0 : 0.4
          onClicked: root.runMediaAction("next")
        }
      }

    }
  }

  PopupCard {
    id: optionsPopup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.optionsOpen
    contentWidth: optionsPopup.fittedContentWidth(Style.space(260))
    contentHeight: optionsPopup.fittedContentHeight(optionsColumn.implicitHeight)

    Column {
      id: optionsColumn
      width: parent.width
      spacing: Style.space(10)

      Text {
        textFormat: Text.PlainText
        text: strings.t("options.title")
        color: root.fgColor
        font.family: root.fontFamily
        font.pixelSize: Style.font.subtitle
        font.bold: true
      }

      Item {
        width: parent.width
        height: Math.max(widthLabel.implicitHeight, widthValue.implicitHeight)

        Text {
          id: widthLabel
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: strings.t("options.width")
          color: root.fgColor
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
        }

        Text {
          id: widthValue
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: Commons.I18n.formatNumber(root.maxWidth) + " px"
          color: root.dimFgColor
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
        }
      }

      PanelSlider {
        width: parent.width
        bar: root.bar
        minimum: 120
        maximum: 320
        step: 10
        integer: true
        value: root.maxWidth
        onMoved: function(v) { root.maxWidth = Math.round(v) }
        onReleased: function(v) { root.setWidth(v) }
      }

      Text {
        textFormat: Text.PlainText
        text: strings.t("options.scrolling")
        color: root.fgColor
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
      }

      ButtonGroup {
        width: parent.width
        focusable: false
        foreground: root.fgColor
        fontFamily: root.fontFamily
        fontSize: Style.font.bodySmall
        options: ["On", "On hover only", "Off"]
        value: root.scrollMode
        onChanged: function(v) { root.setScrollMode(v) }
      }
    }
  }
}
