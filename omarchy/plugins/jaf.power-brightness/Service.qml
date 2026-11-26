import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.UPower

// Laptop screen brightness follows the power source: brighter on the charger,
// dimmer on battery.
//
// Omarchy has no power-source hook, but its own battery service reacts to
// UPower.onBattery to switch power profiles; this does the same for
// brightness. It acts only on a *change* of power source, never at startup,
// so brightness you set by hand stays put until you next plug in or unplug.
//
// Levels are set inline on this plugin's entry in shell.json:
//   { "id": "jaf.power-brightness", "ac": 100, "battery": 55 }
Item {
  id: root

  // Injected by the shell host.
  property var shell: null
  property var manifest: null

  readonly property var config: {
    var list = shell && shell.shellConfig ? shell.shellConfig.plugins : null
    if (Array.isArray(list))
      for (var i = 0; i < list.length; i++)
        if (list[i] && list[i].id === "jaf.power-brightness") return list[i]
    return ({})
  }
  function level(key, fallback) {
    var n = Number(config[key])
    return n > 0 && n <= 100 ? Math.round(n) : fallback
  }
  readonly property int acLevel: level("ac", 100)
  readonly property int batteryLevel: level("battery", 55)

  // The built-in panel; external monitors are left alone.
  readonly property string panel: {
    var mons = Hyprland.monitors ? Hyprland.monitors.values : []
    for (var i = 0; i < mons.length; i++)
      if (/^(eDP|LVDS|DSI)-/.test(String(mons[i].name))) return String(mons[i].name)
    return ""
  }

  // A machine without a battery reports onBattery false forever; there is
  // nothing to follow there.
  readonly property bool hasBattery: !!(UPower.displayDevice && UPower.displayDevice.isPresent)
  property bool lastOnBattery: UPower.onBattery
  property bool primed: false

  Component.onCompleted: {
    lastOnBattery = UPower.onBattery
    primed = true
  }

  Connections {
    target: UPower
    function onOnBatteryChanged() {
      if (!root.primed || UPower.onBattery === root.lastOnBattery) return
      root.lastOnBattery = UPower.onBattery
      if (!root.hasBattery || root.panel === "") return
      var pct = UPower.onBattery ? root.batteryLevel : root.acLevel
      // Through Omarchy's own command, so the brightness OSD shows the change.
      setter.command = ["omarchy", "brightness", "display", "--monitor", root.panel, pct + "%"]
      setter.running = true
    }
  }

  Process { id: setter }
}
