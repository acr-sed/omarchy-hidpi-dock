import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

Item {
  id: launcher

  required property var dock
  readonly property bool available: !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") && Hyprland.usingLua
  property var pending: []

  function place(window) {
    var address = String(window.HyprlandToplevel.address || "").replace(/^0x/, "")
    if (!/^[0-9a-f]+$/i.test(address) || /^0+$/.test(address)) return false

    // Resolve the target and place this exact window in one compositor request.
    // A simultaneous launch sees the workspace occupied by the previous one.
    var command = `
      local win = hl.get_window("address:0x${address}")
      if not win then return end
      local used = {}
      for _, ws in ipairs(hl.get_workspaces()) do
        if ws.visible or ws.windows > 0 then used[ws.id] = true end
      end
      local id = 1
      while used[id] do id = id + 1 end
      hl.dispatch(hl.dsp.window.move({ window = win, workspace = tostring(id), follow = true }))
      if win.workspace and win.workspace.id == id then
        hl.dispatch(hl.dsp.focus({ window = win }))
        hl.dispatch(hl.dsp.window.fullscreen_state({ window = win, internal = 0, client = 0 }))
        if win.floating then
          hl.dispatch(hl.dsp.window.float({ window = win, action = "disable" }))
        end
      end`
    Quickshell.execDetached(["hyprctl", "eval", command])
    return true
  }

  function notify(message) {
    Quickshell.execDetached(["omarchy-notification-send", "HiDPI Dock", message])
  }

  function launch(app) {
    if (pending.some(request => request.id === app.id)) return
    pending = pending.concat([{
      id: app.id, name: dock.appName(app), before: ToplevelManager.toplevels.values.slice(),
      deadline: Date.now() + 30000
    }])
    var action = app.entry.actions.find(action => /^new[-_]?window$/i.test(action.id))
    if (app.windows.length && action) action.execute()
    else dock.launch(app.id)
  }

  Timer {
    interval: 100
    running: launcher.pending.length > 0
    repeat: true
    onTriggered: {
      launcher.pending = launcher.pending.filter(request => {
        var app = launcher.dock.items.find(item => item.id === request.id)
        var window = app && app.windows.find(w => !w.parent && !request.before.includes(w))
        if (window && launcher.place(window)) return false
        if (Date.now() < request.deadline) return true
        launcher.notify(request.name + ": Kein neues Fenster erkannt.")
        return false
      })
    }
  }
}
