import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons

// Dock at the bottom of every screen.
//   Left click   : launch, focus, or choose a window by title
//   Middle click : start a new instance
//   Right click  : open the app menu
//   Drag         : reorder icons
// Pinned apps live in ~/.config/omarchy/dock-pinned (one desktop id per line).
Item {
  id: root

  property var shell: null
  property var manifest: null
  property string omarchyPath: ""

  // Logical icon size; the image is decoded at device resolution so it stays sharp.
  readonly property int iconSize: 40
  readonly property int pad: 8
  readonly property int gap: 6
  readonly property int bottomMargin: 6

  // Theme colors, read straight from the active Omarchy theme so the dock
  // never depends on shell startup order. Follows theme switches live.
  property color fg: "#a9b1d6"
  property color bg: "#1a1b26"
  property color accent: "#7aa2f7"

  function tone(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

  FileView {
    path: Quickshell.env("HOME") + "/.local/state/omarchy/current/theme/colors.toml"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var t = text()
      function get(key) {
        var m = t.match(new RegExp("^" + key + "\\s*=\\s*\"(#[0-9a-fA-F]{6,8})\"", "m"))
        return m ? m[1] : null
      }
      if (get("foreground")) root.fg = get("foreground")
      if (get("background")) root.bg = get("background")
      if (get("accent")) root.accent = get("accent")
    }
  }

  readonly property string pinnedPath: Quickshell.env("HOME") + "/.config/omarchy/dock-pinned"
  property var storedPins: []
  readonly property var pinned: {
    // The desktop-entry catalogue is populated asynchronously after login.
    DesktopEntries.applications.values
    var ids = []
    for (var raw of storedPins) {
      var id = raw
      if (raw.endsWith(".desktop") && !DesktopEntries.byId(raw)) {
        var shortId = raw.slice(0, -8)
        if (DesktopEntries.byId(shortId)) id = shortId
      }
      if (!ids.includes(id)) ids.push(id)
    }
    return ids
  }
  property var dockOrder: []

  function parsePinned(text) {
    var out = []
    String(text || "").split("\n").forEach(function(line) {
      var id = line.trim()
      if (id.length > 0 && out.indexOf(id) === -1) out.push(id)
    })
    root.storedPins = out
  }

  function savePinned(list) {
    root.storedPins = list
    pinnedFile.setText(list.join("\n") + "\n")
  }

  function togglePin(id) {
    var list = root.pinned.slice()
    var i = list.indexOf(id)
    if (i === -1) list.push(id); else list.splice(i, 1)
    savePinned(list)
  }

  FileView {
    id: pinnedFile
    path: root.pinnedPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.parsePinned(text())
  }

  function norm(s) { return String(s || "").toLowerCase() }

  readonly property var launchAliases: {
    var result = new Map()
    function add(key, id) {
      if (key) result.set(key, result.has(key) && result.get(key) !== id ? null : id)
    }
    for (var entry of DesktopEntries.applications.values) {
      add(norm(entry.startupClass), entry.id)
      var args = entry.command || []
      var webLauncher = args.some(arg => /(^|\/)omarchy-launch-(or-focus-)?webapp$/.test(arg))
      for (var arg of args) {
        if (arg.startsWith("--app-id=")) add("crx_" + norm(arg.slice(9)), entry.id)
        var url = arg.startsWith("--app=") ? arg.slice(6) : webLauncher ? arg : ""
        var parts = /^https?:\/\/([^/?#]+)(\/[^?#]*)?/i.exec(url)
        if (parts) {
          // Chromium uses host + "_" + path, replacing slashes with underscores.
          var host = parts[1].replace(/:\d+$/, "")
          add("host:" + norm(host), entry.id)
          add("web:" + norm(host + "_" + (parts[2] || "/").replace(/\//g, "_")), entry.id)
        }
      }
    }
    return result
  }

  function windowAppId(window) {
    var appId = norm(window.appId)
    var mapped = root.launchAliases.get(appId)
    if (mapped) return mapped
    var browser = /^(?:chrome|chromium|brave|msedge|edge)-(.+)-(?:default|profile_.+|guest_profile|system_profile)$/.exec(appId)
    if (browser) {
      var key = browser[1]
      mapped = root.launchAliases.get("web:" + key) || root.launchAliases.get("crx_" + key)
               || root.launchAliases.get("host:" + key.split("_")[0])
      if (mapped) return mapped
    }
    // This protocol handler has no URL in its desktop entry.
    if (/^chrome-app\.zoom\.us__/.test(appId)) return "Zoom"
    if (appId === "org.omarchy.codex") return "codex"
    if (appId === "org.omarchy.claude") return "claude-code"
    if (appId !== "org.omarchy.agent") return window.appId

    var title = String(window.title || "").trim()
    if (/^[✳✻✽✶✢*]/.test(title)) return "claude-code"
    if (/^[\u2800-\u28ff◐◑◒◓]/.test(title) || /\S\s+\|\s+\S/.test(title)) return "codex"
    if (/^Codex\b/i.test(title)) return "codex"
    if (/^Claude\b/i.test(title)) return "claude-code"
    return appId
  }

  function entryFor(id) {
    var e = DesktopEntries.byId(id)
    if (!e && !/^(?:chrome|chromium|brave|msedge|edge)-.+-(?:default|profile_.+|guest_profile|system_profile)$/i.test(id)) e = DesktopEntries.heuristicLookup(id)
    return e
  }

  function matches(entryId, entry, appId) {
    var a = norm(appId)
    if (a.length === 0) return false
    if (a === norm(entryId) || a === norm(entryId) + ".desktop") return true
    if (entry) {
      if (a === norm(entry.id)) return true
      if (entry.startupClass && a === norm(entry.startupClass)) return true
      var parts = norm(entry.id).split(".")
      if (a === parts[parts.length - 1]) return true
    }
    return false
  }

  // Changes whenever windows open/close so the model below recomputes.
  property int toplevelRevision: 0
  Connections {
    target: ToplevelManager.toplevels
    function onValuesChanged() { root.toplevelRevision++ }
  }

  readonly property var items: {
    root.toplevelRevision
    var tops = ToplevelManager.toplevels.values || []
    var used = []
    var out = []

    function windowsFor(id, entry) {
      var w = []
      for (var i = 0; i < tops.length; i++) {
        if (used.indexOf(i) !== -1) continue
        if (root.matches(id, entry, root.windowAppId(tops[i]))) { w.push(tops[i]); used.push(i) }
      }
      return w
    }

    root.pinned.forEach(function(id) {
      var entry = root.entryFor(id)
      out.push({ id: id, entry: entry, pinned: true, windows: windowsFor(id, entry) })
    })

    for (var i = 0; i < tops.length; i++) {
      if (used.indexOf(i) !== -1) continue
      var appId = root.windowAppId(tops[i])
      if (!appId) continue
      var entry = appId === "org.omarchy.agent" ? null : root.entryFor(appId)
      var id = entry ? entry.id : appId
      out.push({ id: id, entry: entry, pinned: false, windows: windowsFor(id, entry) })
    }
    if (root.dockOrder.length) {
      var positions = new Map(root.dockOrder.map((id, index) => [id, index]))
      out.sort((a, b) => (positions.get(a.id) ?? Number.MAX_SAFE_INTEGER) - (positions.get(b.id) ?? Number.MAX_SAFE_INTEGER))
    }
    return out
  }

  property var appIcons: ({})
  property bool iconScanFinished: false
  Timer {
    id: refreshIcons
    interval: 250
    onTriggered: {
      if (iconScan.running) restart()
      else iconScan.running = true
    }
  }
  Component.onCompleted: refreshIcons.restart()
  Connections {
    target: DesktopEntries.applications
    function onValuesChanged() { refreshIcons.restart() }
  }
  Process {
    id: iconScan
    onExited: root.iconScanFinished = true
    command: ["python3", "-I", decodeURIComponent(Qt.resolvedUrl("app-icons.py").toString().slice("file://".length))]
    stdout: StdioCollector {
      onStreamFinished: if (text.trim()) root.appIcons = JSON.parse(text)
    }
  }

  function webOrigin(entry, id) {
    var args = entry?.command || []
    var launcher = args.some(arg => /(^|\/)omarchy-launch-(or-focus-)?webapp$/.test(arg))
    for (var arg of args) {
      var url = arg.startsWith("--app=") ? arg.slice(6) : launcher ? arg : ""
      var match = /^(https?:\/\/[a-z0-9.-]+(?::\d+)?)(?:[/?#]|$)/i.exec(url)
      if (match) return match[1].toLowerCase()
    }
    var site = /^(?:chrome|chromium|brave|msedge|edge)-([a-z0-9.-]+\.[a-z0-9-]+)_/i.exec(id)
    return site ? "https://" + site[1].toLowerCase() : ""
  }

  function iconSources(entry, id, origin) {
    var files = []
    var args = entry?.command || []
    var pwa = args.find(arg => arg.startsWith("--app-id="))
    var pwaId = pwa ? pwa.slice(9) : ((/(?:^crx_|-)([a-p]{32})(?:-|$)/.exec(id) || [])[1])
    var names = [entry?.icon, pwaId && "pwa:" + pwaId, entry?.id, id, entry?.startupClass, entry?.name]
    if (origin) names.push(origin.split("//")[1])
    if (id === "org.omarchy.agent") names.push("utilities-terminal")
    for (var name of names) {
      if (!name || (origin && /^(?:web-browser|internet-web-browser|application-default-icon|application-x-executable|google-chrome|chromium|brave-browser|microsoft-edge)$/.test(name))) continue
      if (name.startsWith("/")) { files.push(Util.fileUrl(name)); continue }
      var base = name.replace(/\.(svgz?|png|xpm)$/i, "")
      var installed = root.appIcons[base] || root.appIcons[base.toLowerCase().replace(/\s+/g, "-")]
      if (typeof installed === "string") files.push(Util.fileUrl(installed))
      var themed = Quickshell.iconPath(name, true)
      if (themed) files.push(themed)
    }
    if (root.iconScanFinished && origin.startsWith("https://"))
      files.push(origin + "/favicon.ico", origin + "/apple-touch-icon.png")
    return [...new Set(files)]
  }

  function launch(id) {
    Quickshell.execDetached(["uwsm-app", "--", "gtk-launch", id])
  }

  WorkspaceLauncher { id: workspaceLauncher; dock: root }

  function appName(item) {
    if (item.entry && item.entry.name) return item.entry.name
    return item.id === "org.omarchy.agent" ? "Omarchy Agent" : item.id
  }

  function moveApp(id, to) {
    var order = items.map(item => item.id)
    var from = order.indexOf(id)
    if (from < 0 || to < 0 || to >= order.length || from === to) return
    order.splice(to, 0, order.splice(from, 1)[0])
    dockOrder = order
    var pins = order.filter(app => pinned.includes(app))
    if (pins.join("\n") !== pinned.join("\n")) savePinned(pins)
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: win
      required property var modelData
      screen: modelData
      property string dragId: ""
      property int dragFrom: -1
      property int dragTo: -1
      property real dragOffset: 0
      readonly property int pitch: root.iconSize + root.gap

      function endDrag() {
        dragId = ""
        dragFrom = -1
        dragTo = -1
        dragOffset = 0
      }

      anchors.bottom: true
      implicitWidth: card.width
      implicitHeight: card.height + root.bottomMargin
      color: "transparent"
      WlrLayershell.namespace: "omarchy-dock"
      WlrLayershell.layer: WlrLayer.Top
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      exclusionMode: ExclusionMode.Auto
      exclusiveZone: card.height + root.bottomMargin

      Rectangle {
        id: card
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: row.implicitWidth + root.pad * 2
        height: root.iconSize + root.pad * 2 + 6
        radius: 10
        color: root.tone(root.bg, 0.92)
        border.width: 1
        border.color: root.tone(root.accent, 0.6)

        Row {
          id: row
          anchors.centerIn: parent
          anchors.verticalCenterOffset: -2
          spacing: root.gap

          Repeater {
            model: root.items.length

            delegate: Item {
              id: cell
              required property int index
              readonly property var modelData: root.items[index]
              readonly property bool running: modelData.windows.length > 0
              readonly property bool focused: modelData.windows.some(function(w) { return w.activated })
              width: root.iconSize
              height: root.iconSize

              z: win.dragId === modelData.id ? 2 : 0

              Item {
                anchors.fill: parent
                transform: Translate {
                  x: {
                    if (!win.dragId) return 0
                    if (win.dragId === cell.modelData.id) return win.dragOffset
                    if (cell.index > win.dragFrom && cell.index <= win.dragTo) return -win.pitch
                    if (cell.index < win.dragFrom && cell.index >= win.dragTo) return win.pitch
                    return 0
                  }
                }
                Rectangle {
                  anchors.fill: parent
                  anchors.margins: -3
                  radius: 8
                  color: root.tone(root.fg, mouse.pressed ? 0.18 : (mouse.containsMouse ? 0.10 : 0))
                }

                AppIcon {
                  anchors.fill: parent
                  readonly property string origin: root.webOrigin(cell.modelData.entry, cell.modelData.id)
                  sources: root.iconSources(cell.modelData.entry, cell.modelData.id, origin)
                  identity: cell.modelData.id
                  label: cell.modelData.entry?.name || (origin ? origin.split("//")[1].replace(/^www\./, "") : identity.split(".").pop())
                  scaleFactor: Math.max(1, win.devicePixelRatio || 2)
                }

                // Running indicator: one dot per window (max 3)
                Row {
                  anchors.horizontalCenter: parent.horizontalCenter
                  anchors.top: parent.bottom
                  anchors.topMargin: 3
                  spacing: 3
                  Repeater {
                    model: Math.min(3, cell.modelData.windows.length)
                    delegate: Rectangle {
                      width: cell.focused ? 6 : 4
                      height: 4
                      radius: 2
                      color: cell.focused ? root.accent : root.tone(root.fg, 0.6)
                    }
                  }
                }
              }

              MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                cursorShape: dragged && pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                property real pressX: 0
                property string pressedId: ""
                property bool dragged: false

                onEntered: hint.schedule(cell)
                onExited: { if (hint.cell === cell) hint.dismiss() }
                onPressed: function(ev) {
                  hint.dismiss()
                  dragged = false
                  pressedId = cell.modelData.id
                  pressX = mapToItem(win.contentItem, ev.x, ev.y).x
                }
                onPositionChanged: function(ev) {
                  if (!(pressedButtons & Qt.LeftButton) || pressedId !== cell.modelData.id) return
                  var dx = mapToItem(win.contentItem, ev.x, ev.y).x - pressX
                  if (!dragged && Math.abs(dx) < Qt.styleHints.startDragDistance) return
                  dragged = true
                  win.dragId = pressedId
                  win.dragFrom = cell.index
                  win.dragTo = Math.max(0, Math.min(root.items.length - 1, cell.index + Math.round(dx / win.pitch)))
                  win.dragOffset = Math.max(-cell.index * win.pitch, Math.min((root.items.length - 1 - cell.index) * win.pitch, dx))
                }
                onReleased: {
                  if (dragged && pressedId === cell.modelData.id) root.moveApp(pressedId, win.dragTo)
                  win.endDrag()
                }
                onCanceled: { dragged = true; win.endDrag() }
                Component.onDestruction: { if (pressedId && win.dragId === pressedId) win.endDrag() }
                onClicked: function(ev) {
                  if (dragged || pressedId !== cell.modelData.id) return
                  if (ev.button === Qt.RightButton) menu.openFor(cell, true)
                  else if (ev.button === Qt.MiddleButton) root.launch(cell.modelData.id)
                  else if (cell.modelData.windows.length > 1) menu.openFor(cell, false)
                  else if (cell.modelData.windows.length === 1) cell.modelData.windows[0].activate()
                  else root.launch(cell.modelData.id)
                }
              }
            }
          }
        }
      }

      PopupWindow {
        id: hint
        property Item cell: null
        function dismiss() {
          hintTimer.stop()
          visible = false
          cell = null
        }
        function schedule(targetCell) {
          dismiss()
          cell = targetCell
          hintTimer.restart()
        }

        anchor.window: win
        anchor.edges: Edges.Top
        anchor.gravity: Edges.Top
        anchor.rect.width: 1
        anchor.rect.height: 1
        visible: false
        grabFocus: false
        color: "transparent"
        implicitWidth: Math.min(win.screen.width - 16, Math.ceil(hintMetrics.advanceWidth) + 22)
        TextMetrics {
          id: hintMetrics
          text: hintText.text
          font: hintText.font
        }
        implicitHeight: hintText.implicitHeight + 12

        Timer {
          id: hintTimer
          interval: 350
          onTriggered: {
            if (!hint.cell || !hint.cell.modelData || menu.visible || win.dragId) return
            var p = hint.cell.mapToItem(win.contentItem, hint.cell.width / 2, 0)
            hint.anchor.rect.x = Math.round(p.x)
            hint.anchor.rect.y = Math.round(p.y - 6)
            hint.visible = true
          }
        }
        Rectangle {
          anchors.fill: parent
          radius: 7
          color: root.bg
          border.color: root.tone(root.accent, 0.6)
          Text {
            id: hintText
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            verticalAlignment: Text.AlignVCenter
            text: hint.cell && hint.cell.modelData ? root.appName(hint.cell.modelData) : ""
            color: root.fg
            font.family: Style.font.family
            font.pixelSize: 13
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
          }
        }
        onCellChanged: { if (!cell) visible = false }
      }

      PopupWindow {
        id: menu
        property string appId: ""
        property bool contextMenu: false
        property string targetAction: ""
        readonly property var app: root.items.find(item => item.id === appId) || null
        MusicControls {
          id: music
          app: menu.app
          origin: app ? root.webOrigin(app.entry, app.id) : ""
        }
        readonly property var entries: {
          if (!app) return []
          var result = app.windows.map((w, i) => ({
            kind: targetAction || "window", window: w, label: w.title || (root.appName(app) + " · Fenster " + (i + 1))
          }))
          if (targetAction === "place" && app.entry)
            result.unshift({kind: "launchOnWorkspace", label: "Neues Fenster öffnen"})
          if (contextMenu && !targetAction) {
            if (music.service) result.unshift(
              {kind: "musicToggle", label: "Play/Pause", enabled: music.available("musicToggle")},
              {kind: "musicBack", label: "Zurück", enabled: music.available("musicBack")},
              {kind: "musicNext", label: "Nächstes Lied", enabled: music.available("musicNext")}
            )
            if (app.entry) result.push({kind: "launch", label: app.windows.length ? "Neues Fenster" : "Öffnen"})
            if (workspaceLauncher.available && (app.entry || app.windows.length))
              result.push({kind: app.windows.length ? "chooseWorkspaceTarget" : "launchOnWorkspace",
                           label: "Auf freiem Arbeitsbereich öffnen" + (app.windows.length ? " …" : "")})
            if (app.entry || app.pinned) result.push({kind: "pin", label: app.pinned ? "Vom Dock lösen" : "Im Dock behalten"})
            if (app.windows.length === 1) result.push({kind: "close", window: app.windows[0], label: "Schließen"})
            else if (app.windows.length > 1) result.push({kind: "chooseCloseTarget", label: "Schließen …"})
          }
          return result
        }
        function openFor(cell, contextMenu) {
          hint.dismiss()
          menu.targetAction = ""
          menu.appId = cell.modelData.id
          menu.contextMenu = contextMenu
          var p = cell.mapToItem(win.contentItem, cell.width / 2, 0)
          menu.anchor.rect.x = Math.round(p.x)
          menu.anchor.rect.y = Math.round(p.y - 7)
          menu.visible = true
          list.positionViewAtBeginning()
          list.currentIndex = -1
          list.forceActiveFocus()
        }
        function choose(entry) {
          var app = menu.app
          if (!app || !entry || entry.enabled === false) return
          if (entry.kind === "chooseCloseTarget" || entry.kind === "chooseWorkspaceTarget") {
            menu.targetAction = entry.kind === "chooseCloseTarget" ? "close" : "place"
            list.positionViewAtBeginning()
            list.currentIndex = -1
            return
          }
          menu.visible = false
          if (entry.kind.startsWith("music")) music.trigger(entry.kind)
          else if (entry.kind === "window" && entry.window && app.windows.includes(entry.window)) entry.window.activate()
          else if (entry.kind === "close" && entry.window && app.windows.includes(entry.window)) entry.window.close()
          else if (entry.kind === "launchOnWorkspace" && app.entry) workspaceLauncher.launch(app)
          else if (entry.kind === "place" && app.windows.includes(entry.window)) {
            if (!workspaceLauncher.place(entry.window)) workspaceLauncher.notify("Fenster ist nicht mehr verfügbar.")
          }
          else if (entry.kind === "launch") root.launch(app.id)
          else if (entry.kind === "pin") root.togglePin(app.id)
        }
        onEntriesChanged: { if (visible && !entries.length) visible = false }
        anchor.window: win
        anchor.rect.width: 1
        anchor.rect.height: 1
        anchor.edges: Edges.Top
        anchor.gravity: Edges.Top
        grabFocus: true
        visible: false
        color: "transparent"
        implicitWidth: Math.min(380, win.screen.width - 16)
        implicitHeight: header.height + list.height + 12

        Rectangle {
          anchors.fill: parent
          radius: 10
          color: root.tone(root.bg, 0.97)
          border.color: root.tone(root.accent, 0.6)

          Text {
            id: header
            x: 16
            y: 6
            width: parent.width - 32
            height: 28
            verticalAlignment: Text.AlignVCenter
            text: menu.targetAction === "close" ? "Welches Fenster schließen?"
                  : menu.targetAction === "place" ? "Welches Fenster auf dem Arbeitsbereich öffnen?"
                  : (menu.app ? root.appName(menu.app) : "")
            color: root.tone(root.fg, 0.7)
            font.family: Style.font.family
            font.pixelSize: 12
            elide: Text.ElideRight
          }
          ListView {
            id: list
            anchors.top: header.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 0
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            height: Math.min(menu.entries.length * 32, Math.floor(win.screen.height * 0.55 / 32) * 32)
            clip: true
            model: menu.entries
            boundsBehavior: Flickable.StopAtBounds
            Keys.onEscapePressed: menu.visible = false
            Keys.onReturnPressed: { if (currentItem) menu.choose(currentItem.modelData) }
            delegate: Rectangle {
              id: option
              enabled: modelData.enabled !== false
              opacity: enabled ? 1 : 0.45
              required property var modelData
              width: list.width
              height: 32
              radius: 6
              color: hover.containsMouse || ListView.isCurrentItem ? root.tone(root.fg, 0.12) : "transparent"
              Rectangle {
                x: 7
                anchors.verticalCenter: parent.verticalCenter
                width: 5
                height: 5
                radius: 3
                color: root.accent
                visible: !!(option.modelData.window && option.modelData.window.activated)
              }
              Text {
                anchors.fill: parent
                anchors.leftMargin: 19
                anchors.rightMargin: 8
                verticalAlignment: Text.AlignVCenter
                text: option.modelData.label
                color: root.fg
                font.family: Style.font.family
                font.pixelSize: 13
                elide: Text.ElideRight
              }
              MouseArea {
                id: hover
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton
                cursorShape: Qt.PointingHandCursor
                onClicked: menu.choose(option.modelData)
              }
            }
          }
        }
      }
    }
  }
}
