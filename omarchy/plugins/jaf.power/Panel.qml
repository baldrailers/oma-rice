import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  // jaf.power: omarchy.power plus a "Screensaver & lock" section that sets
  // idle.screensaver / idle.lock in shell.json (through jaf-idle-set). The
  // IPC target stays omarchy.power so the stock keybindings still open it.
  moduleName: "jaf.power"
  ipcTarget: "omarchy.power"
  // manageIpc: false so this panel can own the single IpcHandler the target
  // permits — needed for the togglePercentage method below.
  manageIpc: false
  property var batteryInfo: ({})
  property var systemInfo: ({})
  property var profiles: []
  property string activeProfile: ""
  property int profileIndex: 0
  property bool cursorActive: false
  readonly property bool showPercentage: setting("showPercentage", false) === true
  // With the percentage shown the button paints a text block wider than an
  // icon, so the open-panel mark takes the painted width instead of the
  // icon-sized fraction of the slot the fallback assumes.
  readonly property real openPanelIndicatorWidth: showPercentage && !button.vertical ? button.glyphPaintedWidth : 0
  readonly property bool batteryPresent: {
    var device = UPower.displayDevice
    return !!(device && device.isPresent)
  }

  function upowerStates() {
    return {
      Charging: UPowerDeviceState.Charging,
      Discharging: UPowerDeviceState.Discharging,
      FullyCharged: UPowerDeviceState.FullyCharged,
      PendingCharge: UPowerDeviceState.PendingCharge
    }
  }

  function selectProfileByDelta(delta) {
    profileIndex = Model.selectProfileIndex(profileIndex, delta, profiles)
  }

  function activateSelectedProfile() {
    if (profileIndex < 0 || profileIndex >= profiles.length) return
    setProfile(profiles[profileIndex])
  }

  function batteryIcon() {
    var device = UPower.displayDevice
    return Model.batteryIcon(device, root.discharging, upowerStates())
  }

  function modeLabel() {
    var device = UPower.displayDevice
    return Model.modeLabel(device, root.discharging, upowerStates(), Commons.I18n.t)
  }

  function profileIcon(name) {
    return Model.profileIcon(name)
  }

  readonly property bool fullyCharged: {
    var device = UPower.displayDevice
    return device && device.isPresent && device.state === UPowerDeviceState.FullyCharged && !root.chargeThresholdActive
  }
  readonly property bool discharging: {
    var device = UPower.displayDevice
    return !!(device && device.isPresent && UPower.onBattery)
  }
  readonly property bool chargeThresholdActive: {
    var device = UPower.displayDevice
    return Model.chargeThresholdActive(device, root.discharging, upowerStates())
  }
  readonly property bool batteryFull: fullyCharged || (!root.discharging && batteryFraction >= 1)
  readonly property bool batteryFlowIdle: batteryFull || chargeThresholdActive

  // 0..1 charge level, used by the visual progress bar.
  readonly property real batteryFraction: {
    var d = UPower.displayDevice
    return Model.batteryFraction(d)
  }

  readonly property bool charging: {
    var d = UPower.displayDevice
    return d && d.isPresent && !UPower.onBattery && !root.batteryFlowIdle
  }

  readonly property color batteryFillColor: {
    return root.bar ? root.bar.foreground : Commons.Color.foreground
  }

  // Cute agent-flavored phrases shown in the hero status line, rotated on a
  // timer so the panel feels alive when current is flowing (either direction).
  readonly property var chargingPhrases: [
    Commons.I18n.t("power.chargingPhrase1"),
    Commons.I18n.t("power.chargingPhrase2"),
    Commons.I18n.t("power.chargingPhrase3"),
    Commons.I18n.t("power.chargingPhrase4"),
    Commons.I18n.t("power.chargingPhrase5"),
    Commons.I18n.t("power.chargingPhrase6"),
    Commons.I18n.t("power.chargingPhrase7"),
    Commons.I18n.t("power.chargingPhrase8"),
    Commons.I18n.t("power.chargingPhrase9")
  ]
  readonly property var onBatteryPhrases: [
    Commons.I18n.t("power.dischargingPhrase1"),
    Commons.I18n.t("power.dischargingPhrase2"),
    Commons.I18n.t("power.dischargingPhrase3"),
    Commons.I18n.t("power.dischargingPhrase4"),
    Commons.I18n.t("power.dischargingPhrase5"),
    Commons.I18n.t("power.dischargingPhrase6"),
    Commons.I18n.t("power.dischargingPhrase7"),
    Commons.I18n.t("power.dischargingPhrase8"),
    Commons.I18n.t("power.dischargingPhrase9")
  ]
  property int phraseIndex: 0

  // Whichever list is "active" given the current power state.
  readonly property var activePhrases: {
    if (fullyCharged) return []
    if (charging) return chargingPhrases
    if (discharging) return onBatteryPhrases
    return []
  }
  readonly property bool rotatingPhrases: activePhrases.length > 0

  // The battery script's readings in the current language's digits; the
  // time field already comes translated, so it is shown as it arrives.
  function reading(raw) {
    return Model.localizeReading(raw, Commons.I18n.formatNumber)
  }

  readonly property string heroStatusText: {
    if (fullyCharged) return Commons.I18n.t("power.fullyCharged")
    if (rotatingPhrases) return activePhrases[phraseIndex % activePhrases.length]
    return modeLabel()
  }

  function refresh() {
    if (!batteryPresent) return

    if (!batteryProc.running) batteryProc.running = true
    if (!profilesProc.running) profilesProc.running = true
    if (!systemProc.running) systemProc.running = true
    if (!limitProc.running && !limitToggleProc.running) limitProc.running = true
  }

  function updateKeyValue(raw, targetName) {
    var next = Model.parseKeyValue(raw)
    // Keep last known good data if a refresh briefly returns nothing — happens
    // around AC plug/unplug events. Avoids the section collapsing mid-transition.
    if (Object.keys(next).length === 0) return
    if (targetName === "battery") batteryInfo = next
    else systemInfo = next
  }

  function updateProfiles(raw) {
    var parsed = Model.parseProfiles(raw, profileIndex)
    // Same guard as battery: preserve the last known profile list across
    // transient empty payloads so the buttons don't blink out.
    if (parsed.profiles.length === 0) return
    profiles = parsed.profiles
    activeProfile = parsed.activeProfile
    profileIndex = parsed.profileIndex
    if (opened && !cursorActive) {
      var idx = profiles.indexOf(activeProfile)
      if (idx >= 0) profileIndex = idx
    }
  }

  function setProfile(profile) {
    if (!profile || actionProc.running) return
    actionProc.command = ["omarchy-powerprofiles-set", root.discharging ? "battery" : "ac", profile]
    actionProc.running = true
  }

  function togglePercentage() {
    root.settings = Object.assign({}, root.settings, { showPercentage: !root.showPercentage })
    if (root.bar && root.bar.shell) root.bar.shell.updateEntryInline(root.moduleName, root.settings)
  }

  ShellIpc {
    target: "omarchy.power"

    function open() { root.open() }
    function close() { root.close() }
    function show() { root.open() }
    function hide() { root.close() }
    function toggle() { root.toggle() }
    function togglePercentage() { root.togglePercentage() }
  }

  onOpenedChanged: {
    if (opened) {
      if (!batteryPresent) {
        // Deferred: closing here writes the very property whose change
        // is being notified, which QML reports as a binding loop for
        // Panel.opened on every open attempt without a battery.
        Qt.callLater(function() { root.close() })
        return
      }

      refresh()
      var idx = profiles.indexOf(activeProfile)
      profileIndex = idx >= 0 ? idx : 0
      cursorActive = false
    }
  }

  onBatteryPresentChanged: if (!batteryPresent) close()

  visible: batteryPresent
  implicitWidth: batteryPresent ? button.implicitWidth : 0
  implicitHeight: batteryPresent ? button.implicitHeight : 0

  Process {
    id: batteryProc
    command: ["omarchy-battery-status", "--shell"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateKeyValue(text, "battery") }
  }

  Process {
    id: profilesProc
    command: ["omarchy-powerprofiles-list", "--active-state"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateProfiles(text) }
  }

  Process {
    id: systemProc
    command: ["omarchy-system-stats"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateKeyValue(text, "system") }
  }

  Process {
    id: actionProc
    onExited: root.refresh()
  }

  Timer { interval: 5000; running: root.opened; repeat: true; onTriggered: root.refresh() }

  // ---------- Charge limit ----------
  // UPower owns the limit: EnableChargeThreshold writes the hwdb CHARGE_LIMIT
  // (75,80 on the T14) to charge_control_{start,end}_threshold and remembers it
  // across boots, with no root (polkit allows the active session).
  //
  // On/off is read from sysfs, i.e. what the battery is actually doing: on
  // when the end threshold is below 100. A ThinkPad's EC takes a second or two
  // to settle after a write, so a switch re-reads a few seconds later.
  //
  // Switching on does NOT rely on UPower alone. UPower takes its start value
  // from sysfs when it starts, which after a battery swap -- or a reboot with
  // the limit off -- is the firmware default 95; enabling then writes start 95
  // / end 80, the EC rejects an end below the start, and the limit silently
  // never applies. So after telling UPower, the panel writes limitStart then
  // limitEnd itself, an order the EC always accepts. That needs a udev rule
  // letting you write the two files; without it the panel says so. Switching
  // off goes through UPower, which handles that direction fine.
  //
  // The section only shows with a threshold-capable battery.
  readonly property string limitDevice: setting("limitDevice", "/org/freedesktop/UPower/devices/battery_BAT0")
  readonly property string limitBattery: setting("limitBattery", "BAT0")
  readonly property int limitStart: Number(setting("limitStart", 75))
  readonly property int limitEnd: Number(setting("limitEnd", 80))
  property bool limitSupported: false
  property bool limitOn: false
  property bool limitBusy: false
  property bool limitWritable: true
  property int limitStartPct: 0
  property int limitEndPct: 0
  property real fullWh: 0
  property real designWh: 0
  readonly property real healthPct: designWh > 0 ? fullWh / designWh * 100 : 0

  function handleLimitLine(line) {
    var f = line.trim().split(/\s+/)
    if (f[0] === "STATE" && f.length >= 6) {
      root.limitSupported = f[1] === "true"
      root.limitStartPct = Number(f[3])
      root.limitEndPct = Number(f[4])
      // The battery's own end threshold decides, not UPower's flag (f[2]).
      root.limitOn = root.limitEndPct > 0 && root.limitEndPct < 100
      root.limitWritable = f[5] === "1"
    } else if (f[0] === "HEALTH" && f.length >= 3) {
      root.fullWh = Number(f[1]) / 1e6
      root.designWh = Number(f[2]) / 1e6
    }
  }

  readonly property string limitReadScript:
    'p() { busctl get-property org.freedesktop.UPower "$1" org.freedesktop.UPower.Device "$2" 2>/dev/null | cut -d" " -f2; }; ' +
    'b=/sys/class/power_supply/' + root.limitBattery + '; ' +
    'r() { cat "$b/$1" 2>/dev/null || echo 0; }; ' +
    'printf "STATE %s %s %s %s %s\\n" "$(p ' + root.limitDevice + ' ChargeThresholdSupported)" ' +
    '"$(p ' + root.limitDevice + ' ChargeThresholdEnabled)" ' +
    '"$(r charge_control_start_threshold)" "$(r charge_control_end_threshold)" ' +
    '"$([ -w "$b/charge_control_end_threshold" ] && echo 1 || echo 0)"; ' +
    'printf "HEALTH %s %s\\n" "$(r energy_full)" "$(r energy_full_design)"'

  Process {
    id: limitProc
    running: true
    command: ["sh", "-c", root.limitReadScript]
    stdout: SplitParser { onRead: function(data) { root.handleLimitLine(data) } }
  }

  Process {
    id: limitToggleProc
    command: ["sh", "-c",
      "busctl call org.freedesktop.UPower " + root.limitDevice +
      " org.freedesktop.UPower.Device EnableChargeThreshold b " + (!root.limitOn) + "; " +
      (root.limitOn ? "" :
        // Switching on: overwrite whatever UPower wrote with the real limit,
        // start before end so the EC never sees end <= start.
        "sleep 1; b=/sys/class/power_supply/" + root.limitBattery + "; " +
        "echo " + root.limitStart + " > $b/charge_control_start_threshold && " +
        "echo " + root.limitEnd + " > $b/charge_control_end_threshold; ") +
      "sleep 3; " + root.limitReadScript]
    stdout: SplitParser { onRead: function(data) { root.handleLimitLine(data) } }
    onExited: {
      root.limitBusy = false
      root.refresh()
    }
  }

  function toggleLimit() {
    if (root.limitBusy || !root.limitSupported) return
    // Switching on needs the threshold files writable; the panel explains.
    if (!root.limitOn && !root.limitWritable) return
    root.limitBusy = true
    limitToggleProc.running = true
  }

  // ---------- Idle timers ----------
  // Plugins aren't handed shellConfig, so read idle.* from shell.json
  // directly. The defaults match the idle service's own.
  property int screensaverSeconds: 150
  property int lockSeconds: 300
  readonly property var screensaverChoices: [0, 60, 150, 300, 600, 900]
  readonly property var lockChoices: [0, 300, 600, 900, 1800, 3600]
  readonly property bool lockBeforeScreensaver: screensaverSeconds > 0 && lockSeconds > 0 && lockSeconds <= screensaverSeconds

  function applyIdleConfig(raw) {
    try {
      var idle = (JSON.parse(raw) || {}).idle || {}
      screensaverSeconds = idleNumber(idle.screensaver, 150)
      lockSeconds = idleNumber(idle.lock, 300)
    } catch (e) {}
  }

  function idleNumber(value, fallback) {
    var n = Number(value)
    return value === undefined || value === null || isNaN(n) ? fallback : Math.max(0, Math.round(n))
  }

  function setIdle(key, seconds) {
    if (key === "screensaver") screensaverSeconds = seconds
    else lockSeconds = seconds
    Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/jaf-idle-set", key, String(seconds)])
  }

  function idleLabel(s, long) {
    if (s <= 0) return long ? "never" : "Off"
    var text
    if (s === 150) text = "2½m"
    else if (s < 60) text = s + "s"
    else if (s % 3600 === 0) text = (s / 3600) + "h"
    else if (s % 60 === 0) text = (s / 60) + "m"
    else text = (Math.round(s / 6) / 10) + "m"
    if (!long) return text
    return "after " + text.replace(/m$/, " min").replace(/h$/, s === 3600 ? " hour" : " hours").replace(/s$/, " sec")
  }

  FileView {
    path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
    watchChanges: true
    printErrors: false
    onLoaded: root.applyIdleConfig(text())
    onFileChanged: reload()
  }

  // Rotate the status phrase while the panel is open and we're in a
  // rotating state (charging or on battery). The text swap is wrapped in a
  // fade so the changeover reads as one organism rather than a hard cut.
  Timer {
    id: phraseTimer
    interval: 2800
    running: root.opened && root.rotatingPhrases
    repeat: true
    triggeredOnStart: false
    onTriggered: phraseSwap.restart()
  }

  SequentialAnimation {
    id: phraseSwap
    PropertyAnimation {
      target: panel.loadedContent ? panel.loadedContent.heroStatus : null; property: "opacity"
      to: 0.0; duration: Style.duration(150); easing.type: Easing.OutCubic
    }
    ScriptAction {
      script: {
        var n = root.activePhrases.length
        if (n > 0) root.phraseIndex = (root.phraseIndex + 1) % n
      }
    }
    PropertyAnimation {
      target: panel.loadedContent ? panel.loadedContent.heroStatus : null; property: "opacity"
      to: 1.0; duration: Style.duration(200); easing.type: Easing.OutCubic
    }
  }

  // If we leave a rotating state mid-swap, halt the animation and snap back
  // to full opacity so "FULLY CHARGED" is legible immediately rather than
  // appearing dimmed.
  Connections {
    target: root
    function onRotatingPhrasesChanged() {
      if (!root.rotatingPhrases) {
        phraseSwap.stop()
        if (panel.loadedContent) panel.loadedContent.heroStatus.opacity = 1.0
      }
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.batteryIcon()
    labelText: root.showPercentage && !vertical ? Commons.I18n.formatNumber(Math.round(root.batteryFraction * 100)) + "%" : ""
    slotSize: Style.bar.iconSlot * (root.showPercentage && !vertical ? 2 : 1)
    tooltipText: ""
    onPressed: function(b) {
      if (!root.batteryPresent) return
      if (b === Qt.RightButton) root.togglePercentage()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened && root.batteryPresent
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      id: keyCatcher
      property alias heroStatus: heroStatus
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        if (dx !== 0) root.selectProfileByDelta(dx)
        else if (dy !== 0) root.selectProfileByDelta(dy)
      }
      onActivateRequested: if (root.cursorActive) root.activateSelectedProfile()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(14)

        // ---------- Hero: battery icon · title/status · percentage ----------
        Item {
          width: parent.width
          implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, heroPercent.implicitHeight)

          Text {
            id: heroIcon
            textFormat: Text.PlainText
            text: root.batteryIcon()
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.display
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            Behavior on color { ColorAnimation { duration: Style.duration(200) } }
          }

          Column {
            id: heroLabels
            anchors.left: heroIcon.right
            anchors.leftMargin: Style.space(14)
            anchors.right: heroPercent.left
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Text {
              text: Commons.I18n.t("power.battery")
              textFormat: Text.PlainText
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.title
              font.bold: true
              elide: Text.ElideRight
              width: parent.width
            }

            Text {
              id: heroStatus
              textFormat: Text.PlainText
              text: root.heroStatusText.toUpperCase()
              color: Qt.darker(root.bar.foreground, 1.4)
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 1.2
              elide: Text.ElideRight
              width: parent.width
            }
          }

          Text {
            id: heroPercent
            textFormat: Text.PlainText
            text: root.reading(root.batteryInfo.percentage) || "—"
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.displayLarge
            font.bold: true
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            Behavior on color { ColorAnimation { duration: Style.duration(200) } }
          }
        }

        // ---------- Battery progress bar ----------
        Item {
          width: parent.width
          implicitHeight: Style.space(8)

          Rectangle {
            id: barTrack
            anchors.fill: parent
            radius: height / 2
            color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.12)
          }

          Rectangle {
            id: barFill
            anchors.left: barTrack.left
            anchors.verticalCenter: barTrack.verticalCenter
            height: barTrack.height
            radius: barTrack.radius
            color: root.batteryFillColor
            width: Math.max(barTrack.height, barTrack.width * root.batteryFraction)

            Behavior on width { NumberAnimation { duration: Style.duration(320); easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Style.duration(220) } }

            // Subtle pulse while charging — visible signal that energy is flowing in.
            SequentialAnimation on opacity {
              running: root.charging && !root.fullyCharged && root.opened && !Style.reduceMotion
              loops: Animation.Infinite
              alwaysRunToEnd: true
              NumberAnimation { from: 1.0; to: 0.55; duration: Style.duration(950); easing.type: Easing.InOutSine }
              NumberAnimation { from: 0.55; to: 1.0; duration: Style.duration(950); easing.type: Easing.InOutSine }
            }
          }

          // Where charging stops while the charge limit is on.
          Rectangle {
            visible: root.limitOn && root.limitEndPct > 0 && root.limitEndPct < 100
            x: barTrack.width * root.limitEndPct / 100 - width / 2
            anchors.verticalCenter: barTrack.verticalCenter
            width: Math.max(2, Style.space(2))
            height: barTrack.height * 2
            color: Commons.Color.bar.active
          }
        }

        // ---------- Stats ----------
        // Visibility is intentionally only gated by "we've ever loaded data" so
        // the section never collapses mid-transition. fullyCharged is *not* part
        // of the condition: UPower briefly reports FullyCharged on plug-in when
        // the battery sits above the charge-control start threshold, and we
        // refuse to flicker the whole panel for that ~1s window.
        Row {
          visible: root.batteryInfo.percentage !== undefined
          width: parent.width
          spacing: Style.space(20)

          Column {
            width: (parent.width - parent.spacing) / 2
            spacing: Style.spacing.labelGap
            InfoPair { label: Commons.I18n.t("power.batterySize"); value: root.reading(root.batteryInfo.size) }
            InfoPair { label: Commons.I18n.t("power.chargeCycles"); value: root.reading(root.batteryInfo.cycles) || "—" }
          }

          Column {
            width: (parent.width - parent.spacing) / 2
            spacing: Style.spacing.labelGap
            InfoPair {
              label: root.chargeThresholdActive ? Commons.I18n.t("power.chargeLimit") : (root.discharging ? Commons.I18n.t("power.timeLeft") : Commons.I18n.t("power.timeToFull"))
              value: root.chargeThresholdActive ? (root.reading(root.batteryInfo.threshold) || "-") : (root.batteryFlowIdle ? "-" : (root.batteryInfo.time || "—"))
            }
            InfoPair {
              label: root.chargeThresholdActive ? Commons.I18n.t("power.batteryState") : (root.discharging ? Commons.I18n.t("power.discharging") : Commons.I18n.t("power.charging"))
              value: root.chargeThresholdActive ? Commons.I18n.t("power.holding") : (root.batteryFull ? "-" : root.reading(root.batteryInfo.rate))
            }
          }
        }

        // ---------- Charge limit ----------
        PanelSeparator {
          visible: root.limitSupported
          foreground: root.bar.foreground
        }

        Column {
          visible: root.limitSupported
          width: parent.width
          spacing: Style.space(10)

          Item {
            width: parent.width
            implicitHeight: Math.max(limitTitle.implicitHeight, limitSwitch.implicitHeight)

            PanelSectionHeader {
              id: limitTitle
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              text: "CHARGE LIMIT"
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
            }

            ToggleSwitch {
              id: limitSwitch
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              checked: root.limitOn
              busy: root.limitBusy
              interactive: root.limitOn || root.limitWritable
              foreground: root.bar.foreground
              onToggled: root.toggleLimit()
            }
          }

          Column {
            width: parent.width
            spacing: Style.spacing.labelGap
            InfoPair {
              label: "Limit"
              value: root.limitBusy ? "switching..."
                : root.limitOn ? "holds at " + root.limitEndPct + "%, recharges below " + root.limitStartPct + "%"
                : "off, charges to 100%"
            }
            InfoPair {
              label: "Health"
              value: root.healthPct > 0
                ? root.healthPct.toFixed(0) + "% of new (" + root.fullWh.toFixed(1) + " / " + root.designWh.toFixed(1) + " Wh)"
                : "—"
            }
          }

          Text {
            visible: !root.limitOn && !root.limitWritable
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: "Switching the limit on needs write access to the battery's charge_control_*_threshold files (a udev rule for the wheel group)."
            color: Commons.Color.bar.active
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.caption
          }

          Text {
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: root.limitOn
              ? "Holding below full slows wear while plugged in. Switch off before a trip to charge to 100%."
              : "Charging to 100%. Switch the limit back on once you're plugged in for the day."
            color: root.bar.foreground
            opacity: 0.6
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.caption
          }
        }

        // ---------- Power profile picker ----------
        PanelSeparator {
          foreground: root.bar.foreground
        }

        Column {
          width: parent.width
          spacing: Style.space(10)

          PanelSectionHeader {
            text: Commons.I18n.t("power.powerProfile")
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
          }

          Row {
            id: profileRow
            width: parent.width
            spacing: Style.space(6)

            readonly property real cellWidth: root.profiles.length > 0
              ? (width - spacing * (root.profiles.length - 1)) / root.profiles.length
              : 0

            Repeater {
              model: root.profiles
              Button {
                required property var modelData
                required property int index
                width: profileRow.cellWidth
                iconText: root.profileIcon(String(modelData))
                iconSize: Style.font.title
                text: Model.profileLabel(modelData, Commons.I18n.t)
                fontSize: Style.font.bodySmall
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                horizontalPadding: Style.spacing.controlPaddingX
                verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
                bordered: true
                active: root.activeProfile === modelData
                hasCursor: root.cursorActive && root.profileIndex === index
                onClicked: root.setProfile(modelData)
                onHovered: function(h) {
                  if (h) {
                    root.cursorActive = true
                    root.profileIndex = index
                  }
                }
              }
            }
          }
        }

        // ---------- Screensaver & lock timers ----------
        PanelSeparator {
          foreground: root.bar.foreground
        }

        Column {
          width: parent.width
          spacing: Style.space(10)

          PanelSectionHeader {
            text: "SCREENSAVER & LOCK"
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
          }

          IdleRow {
            label: "Screensaver"
            key: "screensaver"
            seconds: root.screensaverSeconds
            choices: root.screensaverChoices
          }

          IdleRow {
            label: "Lock"
            key: "lock"
            seconds: root.lockSeconds
            choices: root.lockChoices
          }

          Text {
            visible: root.lockBeforeScreensaver
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: "The lock comes first, so the screensaver won't show. Set the lock later than the screensaver."
            color: root.bar.foreground
            opacity: 0.6
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.caption
          }
        }
      }
    }
  }

  // One timer: "Screensaver   after 2½ min" over a row of preset chips.
  component IdleRow: Column {
    id: idleRow
    property string label: ""
    property string key: ""
    property int seconds: 0
    property var choices: []

    width: parent.width
    spacing: Style.space(6)

    InfoPair { label: idleRow.label; value: root.idleLabel(idleRow.seconds, true) }

    Row {
      id: chipRow
      width: parent.width
      spacing: Style.space(4)
      readonly property real cellWidth: (width - spacing * (idleRow.choices.length - 1)) / Math.max(1, idleRow.choices.length)

      Repeater {
        model: idleRow.choices
        Button {
          required property var modelData
          width: chipRow.cellWidth
          text: root.idleLabel(modelData, false)
          fontSize: Style.font.bodySmall
          foreground: root.bar.foreground
          fontFamily: root.bar.fontFamily
          horizontalPadding: Style.space(2)
          bordered: true
          active: idleRow.seconds === modelData
          onClicked: root.setIdle(idleRow.key, modelData)
        }
      }
    }
  }

  component InfoPair: Row {
    property string label: ""
    property string value: ""

    width: parent.width
    spacing: Style.space(8)

    InfoLabel { text: label }
    Item { width: Math.max(0, parent.width - parent.children[0].implicitWidth - parent.children[2].implicitWidth - parent.spacing * 2); height: 1 }
    InfoValue { text: value }
  }

  component InfoLabel: Text {
    textFormat: Text.PlainText
    color: root.bar.foreground
    opacity: 0.6
    font.family: root.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
  }

  component InfoValue: Text {
    textFormat: Text.PlainText
    color: root.bar.foreground
    font.family: root.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
  }
}
