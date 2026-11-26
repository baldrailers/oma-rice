import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// Battery charge limit, with a panel in Omarchy's own style.
//
// UPower owns the limit: EnableChargeThreshold writes the hwdb CHARGE_LIMIT
// (75,80 on the T14) to charge_control_{start,end}_threshold, and remembers the
// choice across boots. Going through UPower rather than sysfs keeps the two in
// agreement and needs no root -- the active session is allowed by polkit.
//
// On/off is read from sysfs, i.e. what the battery is actually doing: the limit
// is on when the end threshold is below 100. A ThinkPad's EC takes a second or
// two to settle after a write (reads flicker through 0-100 / 95-100 meanwhile),
// so a toggle re-reads a few seconds later rather than immediately.
//
// Switching on does NOT rely on UPower alone. UPower takes its start value from
// sysfs when it starts, which after a battery swap -- or a reboot with the
// limit off -- is the firmware default 95; enabling then writes start 95 / end
// 80, the EC rejects an end below the start, and the limit silently never
// applies. So after telling UPower (which keeps its flag in step), the widget
// writes limitStart then limitEnd itself, an order the EC always accepts. That
// needs hardware/udev/90-battery-charge-threshold.rules (wheel may write the
// two files); without it the panel says so. Switching off goes through UPower,
// which handles that direction fine.
//
// Left click opens the panel (switch, battery health, charge state); right
// click flips the limit straight from the bar, as the old one-click widget did.
// Hidden on machines without a threshold-capable battery.
Panel {
  id: root
  moduleName: "jaf.charge-limit"
  ipcTarget: "jaf.charge-limit"

  readonly property string device: setting("device", "/org/freedesktop/UPower/devices/battery_BAT0")
  readonly property string battery: setting("battery", "BAT0")
  readonly property int intervalSec: Number(setting("interval", 15))
  // The limit to apply: recharge below limitStart, stop at limitEnd.
  readonly property int limitStart: Number(setting("limitStart", 75))
  readonly property int limitEnd: Number(setting("limitEnd", 80))

  // Nerd Font glyphs: half-full shield while limited, power plug when charging
  // to full. Deliberately not battery shapes -- omarchy.power sits right next to
  // this and already draws the battery.
  readonly property string limitedGlyph: setting("limitedGlyph", "󰞀")  // md-shield_half_full
  readonly property string fullGlyph: setting("fullGlyph", "󰚥")        // md-power_plug

  property bool supported: false
  property bool enabled: false
  property bool busy: false
  property int startPct: 0
  property int endPct: 0
  property bool writable: true        // sysfs thresholds writable (udev rule installed)

  // Battery detail, read alongside the limit.
  property int capacity: 0
  property string status: ""
  property real watts: 0
  property int cycles: 0
  property real fullWh: 0
  property real designWh: 0
  readonly property real healthPct: designWh > 0 ? fullWh / designWh * 100 : 0

  function handleLine(line) {
    var f = line.trim().split(/\s+/)
    if (f[0] === "STATE" && f.length >= 6) {
      root.supported = f[1] === "true"
      root.startPct = Number(f[3])
      root.endPct = Number(f[4])
      // The battery's own end threshold decides, not UPower's flag (f[2]).
      root.enabled = root.endPct > 0 && root.endPct < 100
      root.writable = f[5] === "1"
    } else if (f[0] === "BATT" && f.length >= 7) {
      root.capacity = Number(f[1])
      root.status = f[2]
      root.watts = Number(f[3]) / 1e6
      root.cycles = Number(f[4])
      root.fullWh = Number(f[5]) / 1e6
      root.designWh = Number(f[6]) / 1e6
    }
  }

  // One shot of: supported, enabled, start, end; then the battery's own state.
  readonly property string readScript:
    'p() { busctl get-property org.freedesktop.UPower "$1" org.freedesktop.UPower.Device "$2" 2>/dev/null | cut -d" " -f2; }; ' +
    'b=/sys/class/power_supply/' + root.battery + '; ' +
    'r() { cat "$b/$1" 2>/dev/null || echo 0; }; ' +
    'printf "STATE %s %s %s %s %s\\n" "$(p ' + root.device + ' ChargeThresholdSupported)" ' +
    '"$(p ' + root.device + ' ChargeThresholdEnabled)" ' +
    '"$(r charge_control_start_threshold)" "$(r charge_control_end_threshold)" ' +
    '"$([ -w "$b/charge_control_end_threshold" ] && echo 1 || echo 0)"; ' +
    'printf "BATT %s %s %s %s %s %s\\n" "$(r capacity)" "$(r status | tr " " _)" "$(r power_now)" ' +
    '"$(r cycle_count)" "$(r energy_full)" "$(r energy_full_design)"'

  Process {
    running: true
    command: ["sh", "-c", "while :; do " + root.readScript + "; sleep " + root.intervalSec + "; done"]
    stdout: SplitParser {
      onRead: function(data) { root.handleLine(data) }
    }
  }

  // A fresh read whenever the panel opens, rather than waiting up to a minute.
  Process {
    id: refreshProc
    command: ["sh", "-c", root.readScript]
    stdout: SplitParser {
      onRead: function(data) { root.handleLine(data) }
    }
  }
  onOpenedChanged: if (opened && !refreshProc.running) refreshProc.running = true

  Process {
    id: toggleProc
    command: ["sh", "-c",
      "busctl call org.freedesktop.UPower " + root.device +
      " org.freedesktop.UPower.Device EnableChargeThreshold b " + (!root.enabled) + "; " +
      (root.enabled ? "" :
        // Switching on: overwrite whatever UPower wrote with the real limit,
        // start before end so the EC never sees end <= start.
        "sleep 1; b=/sys/class/power_supply/" + root.battery + "; " +
        "echo " + root.limitStart + " > $b/charge_control_start_threshold && " +
        "echo " + root.limitEnd + " > $b/charge_control_end_threshold; ") +
      "sleep 3; " + root.readScript]
    stdout: SplitParser {
      onRead: function(data) { root.handleLine(data) }
    }
    onExited: root.busy = false
  }

  // Not named toggle(): Panel.toggle() opens and closes the panel.
  function toggleLimit() {
    if (root.busy || !root.supported) return
    // Switching on needs the threshold files writable; open the panel to
    // explain rather than fail silently.
    if (!root.enabled && !root.writable) { root.open(); return }
    root.busy = true
    toggleProc.running = true
  }

  function stateText() {
    if (root.enabled && root.status === "Not_charging") return "Holding at the limit"
    if (root.status === "Not_charging") return "Not charging"
    return root.status.replace(/_/g, " ") || "—"
  }

  visible: supported
  implicitWidth: supported ? button.implicitWidth : 0
  implicitHeight: supported ? button.implicitHeight : 0
  onSupportedChanged: if (!supported) close()

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.enabled ? root.limitedGlyph : root.fullGlyph
    dimmed: root.busy
    tooltipText: root.opened ? "" : root.busy
      ? "Charge limit: switching..."
      : (root.enabled
         ? "Charge limit on: holds at " + root.endPct + "%, recharges below " + root.startPct + "%"
         : "Charge limit off: charges to 100%")
        + "\nClick for details, right-click to switch"
    onPressed: function(b) {
      if (b === Qt.RightButton) root.toggleLimit()
      else root.toggle()
    }
  }

  // ------------------------------------------------------------------ panel
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened && root.supported
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(320))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onActivateRequested: root.toggleLimit()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(12)

        PanelHero {
          id: hero
          width: parent.width
          title: "Charge limit"
          meta: root.busy ? "Switching..."
                : root.enabled ? "On · holds at " + root.endPct + "%"
                : "Off · charges to 100%"
          foreground: root.barForeground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          iconComponent: Component {
            Text {
              text: root.enabled ? root.limitedGlyph : root.fullGlyph
              color: root.barForeground
              font.family: Style.font.family
              font.pixelSize: Style.font.display
            }
          }
          trailingControl: Component {
            ToggleSwitch {
              checked: root.enabled
              busy: root.busy
              foreground: hero.foreground
              onToggled: root.toggleLimit()
            }
          }
        }

        PanelSeparator { foreground: root.barForeground }

        // Charge, with the limit drawn as a mark on the meter.
        Column {
          width: parent.width
          spacing: Style.space(6)

          Item {
            width: parent.width
            implicitHeight: chargeTitle.implicitHeight
            PanelSectionHeader {
              id: chargeTitle
              text: "CHARGE"
              foreground: root.barForeground
              fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
            }
            Text {
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              text: root.capacity + "%"
              color: root.barForeground
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.body
              font.bold: true
            }
          }

          Item {
            width: parent.width
            implicitHeight: Style.space(6)
            Rectangle {
              id: track
              anchors.fill: parent
              radius: height / 2
              color: Qt.alpha(root.barForeground, 0.12)
            }
            Rectangle {
              anchors.left: track.left
              height: track.height
              radius: track.radius
              color: root.barForeground
              width: Math.max(track.height, track.width * Math.min(1, root.capacity / 100))
              Behavior on width { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
            }
            // Where charging stops while the limit is on.
            Rectangle {
              visible: root.enabled && root.endPct > 0 && root.endPct < 100
              x: track.width * root.endPct / 100 - width / 2
              anchors.verticalCenter: track.verticalCenter
              width: Math.max(2, Style.space(2))
              height: track.height * 2.4
              color: Color.bar.active
            }
          }
        }

        Pairs {
          rows: [
            ["State", root.stateText()],
            ["Power", root.watts > 0.05 ? root.watts.toFixed(1) + " W" : "—"],
            ["Limit", root.enabled ? root.startPct + "–" + root.endPct + "%" : "off (" + root.limitStart + "–" + root.limitEnd + "% when on)"]
          ]
        }

        PanelSeparator { foreground: root.barForeground }

        PanelSectionHeader {
          text: "HEALTH"
          foreground: root.barForeground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
        }
        Pairs {
          rows: [
            ["Capacity", root.healthPct > 0 ? root.healthPct.toFixed(0) + "% of new" : "—"],
            ["Full charge", root.fullWh > 0 ? root.fullWh.toFixed(1) + " / " + root.designWh.toFixed(1) + " Wh" : "—"],
            ["Cycles", root.cycles > 0 ? String(root.cycles) : "—"]
          ]
        }

        Text {
          visible: !root.writable
          width: parent.width
          wrapMode: Text.WordWrap
          text: "Switching the limit on needs a one-time setup. Run:\n"
                + "sudo cp ~/Work/omarchy-config/hardware/udev/90-battery-charge-threshold.rules /etc/udev/rules.d/ "
                + "&& sudo udevadm control --reload && sudo udevadm trigger -s power_supply"
          color: Color.bar.active
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
          textFormat: Text.PlainText
        }

        Text {
          width: parent.width
          wrapMode: Text.WordWrap
          text: root.enabled
            ? "Holding below full slows wear while plugged in. Switch off before a trip to charge to 100%."
            : "Charging to 100%. Switch the limit back on once you're plugged in for the day."
          color: root.barForeground
          opacity: 0.6
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
        }
      }
    }
  }

  component Pairs: Column {
    property var rows: []
    width: parent ? parent.width : 0
    spacing: Style.spacing.labelGap

    Repeater {
      model: rows
      Item {
        required property var modelData
        width: parent.width
        implicitHeight: label.implicitHeight
        Text {
          id: label
          text: modelData[0]
          color: root.barForeground
          opacity: 0.6
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.bodySmall
        }
        Text {
          anchors.right: parent.right
          text: modelData[1]
          color: root.barForeground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.bodySmall
        }
      }
    }
  }
}
