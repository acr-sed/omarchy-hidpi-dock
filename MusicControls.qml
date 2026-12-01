import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Mpris

QtObject {
  required property var app
  required property string origin
  readonly property string service: {
    if (!app) return ""
    var ids = [app.id, app.entry?.name, app.entry?.startupClass].map(id => String(id || "").toLowerCase().replace(/\.desktop$/, ""))
    if (ids.includes("spotifast")) return "spotifast"
    if (ids.includes("spotify") || ids.includes("com.spotify.client") || origin === "https://open.spotify.com") return "spotify"
    return ""
  }
  readonly property bool web: service === "spotify" && origin === "https://open.spotify.com"
  readonly property var player: {
    if (!service) return null
    var candidates = Mpris.players.values.filter(p => {
      var bus = p.dbusName.toLowerCase().replace(/^org\.mpris\.mediaplayer2\./, "").split(".")[0]
      var identity = p.identity.toLowerCase()
      var desktop = p.desktopEntry.toLowerCase().replace(/\.desktop$/, "")
      if (web) {
        if (bus === "spotifast" || identity === "spotifast" || bus === "spotify") return false
        var url = String((p.metadata || {})["xesam:url"] || "")
        return /^https:\/\/open\.spotify\.com\//i.test(url) || desktop === app.id.toLowerCase() && identity !== "spotify"
      }
      return bus === service || identity === service || desktop === service || (service === "spotify" && desktop === "com.spotify.client")
    })
    return candidates.find(p => p.isPlaying) || candidates[0] || null
  }
  readonly property string webAddress: {
    if (!web || !Hyprland.usingLua) return ""
    var window = app.windows.find(w => w.activated) || app.windows[0]
    var address = window ? String(window.HyprlandToplevel.address || "").replace(/^0x/, "") : ""
    return /^[a-f0-9]+$/i.test(address) && !/^0+$/.test(address) ? address : ""
  }
  function available(kind) {
    if (player) {
      if (kind === "musicToggle") return player.canTogglePlaying
      return kind === "musicBack" ? player.canGoPrevious : player.canGoNext
    }
    return !!webAddress
  }
  function trigger(kind) {
    if (!available(kind)) return
    if (player) {
      if (kind === "musicToggle") player.togglePlaying()
      else if (kind === "musicBack") player.previous()
      else player.next()
    } else {
      var key = kind === "musicToggle" ? "space" : kind === "musicBack" ? "Up" : "Down"
      Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.send_shortcut({ mods = "", key = "' + key + '", window = "address:0x' + webAddress + '" })'])
    }
  }
}
