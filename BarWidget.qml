import QtQuick
import QtQuick.Effects
import Quickshell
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
  property string lastActiveKey: ""
  // Some MPRIS players (notably Chromium/Brave) update Position without
  // emitting PropertiesChanged, so refresh the label once a second while the
  // popup is open and playing.
  property int timeTick: 0
  readonly property string timeText: {
    var revision = root.timeTick
    return formatTimeText(root.activePlayer)
  }
  readonly property bool acceptsUnderFullscreen: true
  readonly property bool scrolling: scrollAnim.running

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  visible: hasMedia
  implicitWidth: hasMedia ? scrollClip.width + Style.space(8) : 0
  implicitHeight: barSize

  function playerKey(player) {
    return MediaModel.playerKey(player)
  }

  function formatTime(value) {
    var total = Math.floor(Number(value))
    if (!isFinite(total) || total < 0) return ""
    var hours = Math.floor(total / 3600)
    var minutes = Math.floor((total % 3600) / 60)
    var seconds = total % 60
    var pad = function(n) { return n < 10 ? "0" + n : String(n) }
    return hours > 0 ? hours + ":" + pad(minutes) + ":" + pad(seconds) : minutes + ":" + pad(seconds)
  }

  function formatTimeText(player) {
    if (!player || !player.positionSupported || !player.lengthSupported) return ""
    var pos = Number(player.position)
    var len = Number(player.length)
    if (!(len > 0) || !(pos >= 0)) return ""
    return formatTime(pos) + " / " + formatTime(len)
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
    root.timeTick++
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

  // Players that emit position/length/seek signals update immediately; the
  // timer covers players (notably Chromium/Brave) that don't emit them.
  Connections {
    target: root.activePlayer
    function onPositionChanged() { root.timeTick++ }
    function onLengthChanged() { root.timeTick++ }
    function onSeek() { root.timeTick++ }
  }

  Timer {
    interval: 1000
    running: trackPopup.visible && root.isPlaying
    repeat: true
    onTriggered: root.timeTick++
  }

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
        }
      }

      Text {
        textFormat: Text.PlainText
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.timeText
        color: root.dimFgColor
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        visible: text !== ""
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
