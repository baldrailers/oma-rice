import QtQuick
import Quickshell
import Quickshell.Services.UPower

// The focused window's border gradient turns for good (hypr/looknfeel.lua,
// borderangle "loop"), which redraws every frame. That's fine on the charger
// and a waste on battery, so this flips it when the power source changes.
// looknfeel.lua owns the logic in jaf_border_spin(ac), which also keeps the
// grid themes (no border) still; a Hyprland reload re-reads the power state
// on its own, so this only has to catch plug and unplug.
Item {
  id: root

  // Injected by the shell host.
  property var shell: null
  property var manifest: null

  // A machine without a battery reports onBattery false forever: always on.
  function apply() {
    var ac = UPower.onBattery ? "false" : "true"
    Quickshell.execDetached(["hyprctl", "eval",
      "if jaf_border_spin then jaf_border_spin(" + ac + ") end"])
  }

  Connections {
    target: UPower
    function onOnBatteryChanged() { root.apply() }
  }

  Component.onCompleted: apply()
}
