import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// Clone of omarchy.indicators (`omarchy plugin clone`), turned into a Panel:
// the bar row is unchanged, but a left click opens a drop-down in Omarchy's own
// style with every indicator as a switch or action, plus live status. A right
// click on an icon still does that icon's quick action, as the stock widget
// does on any click.
Panel {
  id: root
  moduleName: "jaf.indicators"
  ipcTarget: "jaf.indicators"

  // Panel, unlike BarWidget, has no orientation helpers of its own.
  readonly property bool vertical: bar ? bar.vertical : false
  readonly property int barSize: bar ? bar.barSize : Style.bar.sizeHorizontal

  // ------------------------------------------------- drop-down panel state
  // Night light, do-not-disturb and stay-awake are read and switched through
  // Omarchy's public commands. Omarchy only hands an indicators clone its
  // service objects when the bar is the stock first-party one, and this bar is
  // jaf.bar -- so the services would be null here, and in the icons below.
  property bool dndOn: false
  property bool nightOn: false
  property bool awakeOn: false
  // Pointing devices, through bin/jaf-pointer-toggle: "on", "off" or "none"
  // (no such device on this machine; its row is hidden).
  property string touchpadState: "none"
  property string trackpointState: "none"
  property string buttonsState: "none"

  Process {
    id: stateProc
    command: ["bash", "-c",
      'printf "DND %s\\n" "$(omarchy-shell notifications isDnd 2>/dev/null)"; ' +
      'printf "NIGHT %s\\n" "$(omarchy toggle nightlight --status 2>/dev/null | jq -r .enabled)"; ' +
      'printf "AWAKE %s\\n" "$(omarchy toggle idle status 2>/dev/null | jq -r .enabled)"; ' +
      'command -v jaf-pointer-toggle >/dev/null && jaf-pointer-toggle status']
    stdout: SplitParser {
      onRead: function(line) {
        var f = line.trim().split(" ")
        if (f[0] === "DND") root.dndOn = f[1] === "on"
        else if (f[0] === "NIGHT") root.nightOn = f[1] === "true"
        else if (f[0] === "AWAKE") root.awakeOn = f[1] === "true"
        else if (f[0] === "TOUCHPAD") root.touchpadState = f[1]
        else if (f[0] === "TRACKPOINT") root.trackpointState = f[1]
        else if (f[0] === "BUTTONS") root.buttonsState = f[1]
      }
    }
  }
  function refreshState() { if (!stateProc.running) stateProc.running = true }
  Timer { interval: 3000; repeat: true; running: true; triggeredOnStart: true; onTriggered: root.refreshState() }

  // Switch, then re-read once the change has landed.
  Process { id: actionProc; onExited: settleTimer.restart() }
  Timer { id: settleTimer; interval: 400; onTriggered: root.refreshState() }
  function runAction(argv) {
    if (actionProc.running) return
    actionProc.command = argv
    actionProc.running = true
  }
  function toggleDnd() { runAction(["omarchy-shell", "notifications", "toggleDnd"]) }
  function toggleNight() { runAction(["omarchy", "toggle", "nightlight"]) }
  function toggleAwake() { runAction(["omarchy", "toggle", "idle", "toggle"]) }
  function togglePointer(what) { runAction(["jaf-pointer-toggle", what, "toggle"]) }

  property bool recording: false
  property int reminderCount: 0
  property string reminderText: ""
  property string dictationState: "idle"
  property bool dictationInstalled: false

  function refreshPanel() {
    if (!recProc.running) recProc.running = true
    if (!reminderProc.running) reminderProc.running = true
    if (!dictationProc.running) dictationProc.running = true
  }

  Process {
    id: recProc
    command: ["pgrep", "--quiet", "-f", "^gpu-screen-recorder"]
    onExited: function(code) { root.recording = code === 0 }
  }
  Process {
    id: reminderProc
    command: ["omarchy-reminder", "show", "--json"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var d = JSON.parse(text)
          root.reminderCount = Number(d.count || 0)
          root.reminderText = String(d.tooltip || "")
        } catch (e) { root.reminderCount = 0; root.reminderText = "" }
      }
    }
  }
  Process {
    id: dictationProc
    command: ["bash", "-c", "command -v voxtype >/dev/null && echo INSTALLED; omarchy-voxtype-status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.dictationInstalled = text.indexOf("INSTALLED") === 0
        try {
          var d = JSON.parse(text.replace(/^INSTALLED\n/, ""))
          root.dictationState = String(d.alt || d["class"] || "idle")
        } catch (e) { root.dictationState = "idle" }
      }
    }
  }
  Timer {
    interval: 2000
    repeat: true
    triggeredOnStart: true
    running: root.opened
    onTriggered: root.refreshPanel()
  }

  function run(cmd) {
    if (root.bar && root.bar.run) root.bar.run(cmd)
    else Quickshell.execDetached(["bash", "-c", cmd])
  }

  readonly property var defaultIndicatorEntries: [ "Dictation", "ScreenRecording", "Reminder", "NightLight", "Dnd", "StayAwake", "QuickSettings" ]
  readonly property var indicatorEntries: indicatorEntriesFromSettings(settings)
  property var activeIndicatorIds: []
  property var indicatorActiveStates: ({})
  property bool indicatorAreaHovered: false
  property bool indicatorItemHovered: false
  readonly property bool alwaysShowIndicators: setting("alwaysShow", false) === true
  // The island is one quick-settings icon (indicators/QuickSettings.qml) plus
  // whatever is on; inactive indicators no longer slide out on hover, since
  // the row of six crowded the bar. Their switches live in the panel.
  readonly property bool revealInactiveIndicators: alwaysShowIndicators

  signal refreshRequested()

  ListModel { id: activeIndicatorModel }

  function entryId(entry) {
    if (typeof entry === "string") return entry
    if (Util.isPlainObject(entry)) {
      var id = entry["id"]
      if (id !== undefined && id !== null && String(id) !== "") return String(id)
    }
    return ""
  }

  function entrySettings(entry) {
    if (!Util.isPlainObject(entry)) return {}
    var copy = {}
    for (var key in entry) {
      if (key === "id") continue
      copy[key] = entry[key]
    }
    return copy
  }

  function indicatorEntriesFromSettings(settings) {
    var source = defaultIndicatorEntries
    if (settings.items && typeof settings.items.length === "number" && settings.items.length > 0) source = settings.items
    else if (settings.indicators && typeof settings.indicators.length === "number" && settings.indicators.length > 0) source = settings.indicators

    var result = []
    for (var i = 0; i < source.length; i++) {
      var item = source[i]
      if (typeof item !== "string" && item !== null && typeof item === "object") {
        try {
          item = JSON.parse(JSON.stringify(item))
        } catch (error) {
        }
      }
      var id = entryId(item)
      if (id !== "") result.push(item)
    }
    return result
  }

  function setIndicatorAreaHovered(hovered) {
    indicatorAreaHovered = hovered
    if (hovered) indicatorHideTimer.stop()
    else indicatorHideTimer.restart()
  }

  function setIndicatorItemHovered(hovered) {
    if (hovered) {
      indicatorItemHovered = true
      indicatorHideTimer.stop()
    } else {
      indicatorHideTimer.restart()
    }
  }

  function hasIndicatorId(id) {
    for (var i = 0; i < indicatorEntries.length; i++) {
      if (entryId(indicatorEntries[i]) === id) return true
    }
    return false
  }

  function entryForId(id) {
    for (var i = 0; i < indicatorEntries.length; i++) {
      var entry = indicatorEntries[i]
      if (entryId(entry) === id) return entry
    }

    return { id: id }
  }

  function activeModelIndex(id) {
    for (var i = 0; i < activeIndicatorModel.count; i++) {
      if (activeIndicatorModel.get(i).activeId === id) return i
    }
    return -1
  }

  function copyActiveStates() {
    var states = {}
    for (var id in indicatorActiveStates) {
      if (indicatorActiveStates[id] === true) states[id] = true
    }
    return states
  }

  function orderedActiveIds(states, preferredOrder) {
    var ids = []

    for (var i = 0; i < preferredOrder.length; i++) {
      var id = preferredOrder[i]
      if (ids.indexOf(id) === -1 && hasIndicatorId(id) && states[id] === true) ids.push(id)
    }

    return ids
  }

  function syncActiveIndicatorModel() {
    for (var i = activeIndicatorModel.count - 1; i >= 0; i--) {
      if (activeIndicatorIds.indexOf(activeIndicatorModel.get(i).activeId) === -1)
        activeIndicatorModel.remove(i)
    }

    for (var j = 0; j < activeIndicatorIds.length; j++) {
      var id = activeIndicatorIds[j]
      var index = activeModelIndex(id)
      if (index === -1) activeIndicatorModel.insert(j, { activeId: id })
      else if (index !== j) activeIndicatorModel.move(index, j, 1)
    }
  }

  function setIndicatorActive(entry, active) {
    var id = entryId(entry)
    if (id === "") return

    var states = copyActiveStates()
    if (active) states[id] = true
    else delete states[id]

    indicatorActiveStates = states

    var ids = orderedActiveIds(states, activeIndicatorIds)
    // The active block sits closest to the clock, so newcomers go on the far
    // side of it. Appending would shove everything already showing sideways.
    if (active && ids.indexOf(id) === -1 && hasIndicatorId(id)) ids.unshift(id)
    activeIndicatorIds = ids
    syncActiveIndicatorModel()
  }

  function syncActiveIndicatorOrder() {
    activeIndicatorIds = orderedActiveIds(indicatorActiveStates, activeIndicatorIds)
    syncActiveIndicatorModel()
  }

  function refresh() { root.refreshRequested() }

  // Stock omarchy.indicators gets broadcast() from BarWidget; this clone is a
  // Panel, so it needs its own. Without it the recorder's IPC "refresh" threw
  // and the recording icon never appeared. Reaches every bar's instance, since
  // only one of them owns the IPC handler.
  function broadcast(method) {
    var items = root.bar && typeof root.bar.moduleWidgets === "function"
      ? root.bar.moduleWidgets(root.moduleName) : []
    if (items.indexOf(root) === -1) items.push(root)
    for (var i = 0; i < items.length; i++) {
      if (items[i] && typeof items[i][method] === "function") items[i][method]()
    }
  }

  onIndicatorEntriesChanged: syncActiveIndicatorOrder()

  // Only the tree for the current orientation exists (see orientationLoader
  // below); its wrapper keeps the stock sizing expressions, so the root's
  // implicit size still follows the blocks synchronously rather than waiting
  // on a positioner's polish.
  implicitWidth: orientationLoader.item ? orientationLoader.item.implicitWidth : 0
  implicitHeight: orientationLoader.item ? orientationLoader.item.implicitHeight : 0

  IpcHandler {
    target: "omarchy.indicators"

    function refresh(): void {
      root.broadcast("refresh")
    }
  }

  Timer {
    id: indicatorHideTimer
    interval: 120
    onTriggered: {
      if (!root.indicatorAreaHovered)
        root.indicatorItemHovered = false
    }
  }

  Component.onCompleted: root.refreshRequested()

  // Instantiating both orientation trees and toggling `visible` doubled every
  // indicator per bar (and every process an indicator spawns, once per
  // monitor). Load only the tree that matches the bar orientation instead.
  Loader {
    id: orientationLoader
    sourceComponent: root.vertical ? verticalIndicatorsTree : horizontalIndicatorsTree
  }

  Component {
    id: horizontalIndicatorsTree

    Item {
      implicitWidth: activeHorizontalBlock.implicitWidth + inactiveHorizontalArea.implicitWidth
      implicitHeight: Math.max(activeHorizontalBlock.implicitHeight, inactiveHorizontalArea.implicitHeight)
      width: implicitWidth
      height: implicitHeight

      Row {
        id: horizontalIndicators

        spacing: 0

        HoverHandler {
          onHoveredChanged: root.setIndicatorAreaHovered(hovered)
        }

        Item {
          id: inactiveHorizontalArea

          implicitWidth: root.revealInactiveIndicators ? inactiveHorizontalBlock.implicitWidth : 0
          implicitHeight: Math.max(inactiveHorizontalBlock.implicitHeight, root.barSize)
          width: implicitWidth
          height: implicitHeight
          clip: true

          IndicatorBlock {
            id: inactiveHorizontalBlock
            anchors.verticalCenter: parent.verticalCenter
            indicatorsModule: root
            indicatorEntries: root.indicatorEntries
            indicatorBlock: "inactive"
            horizontal: true
            reportActiveState: !root.vertical
          }

          HoverHandler {
            onHoveredChanged: root.setIndicatorAreaHovered(hovered)
          }
        }

        ActiveIndicatorBlock {
          id: activeHorizontalBlock
          indicatorsModule: root
          indicatorModel: activeIndicatorModel
          horizontal: true
          reportActiveState: !root.vertical
        }
      }
    }
  }

  Component {
    id: verticalIndicatorsTree

    Item {
      implicitWidth: Math.max(activeVerticalBlock.implicitWidth, inactiveVerticalArea.implicitWidth)
      implicitHeight: activeVerticalBlock.implicitHeight + inactiveVerticalArea.implicitHeight
      width: implicitWidth
      height: implicitHeight

      Column {
        id: verticalIndicators

        spacing: 0

        HoverHandler {
          onHoveredChanged: root.setIndicatorAreaHovered(hovered)
        }

        Item {
          id: inactiveVerticalArea

          implicitWidth: Math.max(inactiveVerticalBlock.implicitWidth, root.barSize)
          implicitHeight: root.revealInactiveIndicators ? inactiveVerticalBlock.implicitHeight : 0
          width: implicitWidth
          height: implicitHeight
          clip: true

          IndicatorBlock {
            id: inactiveVerticalBlock
            anchors.horizontalCenter: parent.horizontalCenter
            indicatorsModule: root
            indicatorEntries: root.indicatorEntries
            indicatorBlock: "inactive"
            horizontal: false
            reportActiveState: root.vertical
          }

          HoverHandler {
            onHoveredChanged: root.setIndicatorAreaHovered(hovered)
          }
        }

        ActiveIndicatorBlock {
          id: activeVerticalBlock
          indicatorsModule: root
          indicatorModel: activeIndicatorModel
          horizontal: false
          reportActiveState: root.vertical
        }
      }
    }
  }

  HoverHandler {
    onHoveredChanged: root.setIndicatorAreaHovered(hovered)
  }

  component ActiveIndicatorBlock: Item {
    id: activeIndicatorBlockRoot

    property var indicatorModel: null
    property var indicatorsModule: null
    property bool horizontal: true
    property bool reportActiveState: false

    implicitWidth: blockLoader.item ? blockLoader.item.implicitWidth : 0
    implicitHeight: blockLoader.item ? blockLoader.item.implicitHeight : 0
    width: implicitWidth
    height: implicitHeight

    Loader {
      id: blockLoader

      anchors.centerIn: parent
      sourceComponent: activeIndicatorBlockRoot.horizontal ? horizontalActiveIndicatorBlock : verticalActiveIndicatorBlock
    }

    Component {
      id: horizontalActiveIndicatorBlock

      Row {
        spacing: 0

        Repeater {
          model: activeIndicatorBlockRoot.indicatorModel

          IndicatorLoader {
            required property string activeId
            indicatorsModule: activeIndicatorBlockRoot.indicatorsModule
            entry: activeIndicatorBlockRoot.indicatorsModule.entryForId(activeId)
            indicatorBlock: "active"
            reportActiveState: activeIndicatorBlockRoot.reportActiveState
          }
        }
      }
    }

    Component {
      id: verticalActiveIndicatorBlock

      Column {
        spacing: 0

        Repeater {
          model: activeIndicatorBlockRoot.indicatorModel

          IndicatorLoader {
            required property string activeId
            indicatorsModule: activeIndicatorBlockRoot.indicatorsModule
            entry: activeIndicatorBlockRoot.indicatorsModule.entryForId(activeId)
            indicatorBlock: "active"
            reportActiveState: activeIndicatorBlockRoot.reportActiveState
          }
        }
      }
    }
  }

  component IndicatorBlock: Item {
    id: indicatorBlockRoot

    property var indicatorEntries: []
    property var indicatorsModule: null
    property string indicatorBlock: "active"
    property bool horizontal: true
    property bool reportActiveState: false

    implicitWidth: blockLoader.item ? blockLoader.item.implicitWidth : 0
    implicitHeight: blockLoader.item ? blockLoader.item.implicitHeight : 0
    width: implicitWidth
    height: implicitHeight

    Loader {
      id: blockLoader

      anchors.centerIn: parent
      sourceComponent: indicatorBlockRoot.horizontal ? horizontalIndicatorBlock : verticalIndicatorBlock
    }

    Component {
      id: horizontalIndicatorBlock

      Row {
        spacing: 0

        Repeater {
          model: indicatorBlockRoot.indicatorEntries

          IndicatorLoader {
            required property var modelData
            indicatorsModule: indicatorBlockRoot.indicatorsModule
            entry: modelData
            indicatorBlock: indicatorBlockRoot.indicatorBlock
            reportActiveState: indicatorBlockRoot.reportActiveState
          }
        }
      }
    }

    Component {
      id: verticalIndicatorBlock

      Column {
        spacing: 0

        Repeater {
          model: indicatorBlockRoot.indicatorEntries

          IndicatorLoader {
            required property var modelData
            indicatorsModule: indicatorBlockRoot.indicatorsModule
            entry: modelData
            indicatorBlock: indicatorBlockRoot.indicatorBlock
            reportActiveState: indicatorBlockRoot.reportActiveState
          }
        }
      }
    }
  }

  component IndicatorLoader: Item {
    id: indicatorSlot

    required property var entry
    property var indicatorsModule: null
    required property string indicatorBlock
    property bool reportActiveState: false
    property bool activeStateObserved: false
    readonly property string indicatorId: root.entryId(entry)
    readonly property var indicatorSettings: root.entrySettings(entry)
    readonly property var barRef: root.bar

    implicitWidth: indicatorSource.item && indicatorSource.item.visible ? indicatorSource.item.implicitWidth : 0
    implicitHeight: indicatorSource.item && indicatorSource.item.visible ? indicatorSource.item.implicitHeight : 0
    width: implicitWidth
    height: implicitHeight
    onEntryChanged: {
      activeStateObserved = false
      injectProps()
      syncActiveState()
    }
    onIndicatorBlockChanged: injectProps()
    onIndicatorSettingsChanged: injectProps()
    onIndicatorsModuleChanged: {
      injectProps()
      syncActiveState()
    }
    onReportActiveStateChanged: syncActiveState()
    onBarRefChanged: injectProps()

    Loader {
      id: indicatorSource

      anchors.fill: parent
      source: indicatorSlot.indicatorId ? Qt.resolvedUrl("indicators/" + indicatorSlot.indicatorId + ".qml") : ""
      onLoaded: {
        indicatorSlot.injectProps()
        indicatorSlot.syncActiveState()
      }
      onStatusChanged: if (status === Loader.Error) console.warn("Indicator loader error", indicatorSlot.indicatorId, source)
    }

    Connections {
      target: indicatorSource.item
      ignoreUnknownSignals: true
      function onActiveChanged() { indicatorSlot.syncActiveState() }
    }

    function injectProps() {
      var target = indicatorSource.item
      if (!target) return
      if ("bar" in target) target.bar = root.bar
      if ("moduleName" in target) target.moduleName = indicatorId
      if ("settings" in target) target.settings = indicatorSettings
      if ("indicatorBlock" in target) target.indicatorBlock = indicatorBlock
      if ("indicatorHost" in target) target.indicatorHost = root
      if ("activeOverride" in target) target.activeOverride = indicatorBlock === "active" ? true : null
    }

    function syncActiveState() {
      if (!reportActiveState || !indicatorsModule || !indicatorsModule.setIndicatorActive) return

      var active = !!indicatorSource.item && indicatorSource.item.active === true
      if (indicatorBlock === "active") {
        if (active) activeStateObserved = true
        else if (!activeStateObserved) return
      }

      indicatorsModule.setIndicatorActive(entry, active)
    }
  }

  // Clicks: jaf.bar lays its own click layer over every widget (for drag to
  // reorder) and presses the icon under the cursor itself, so the panel is
  // opened from each icon's onPressed (indicators/*.qml), not from here.

  // ------------------------------------------------------------------ panel
  KeyboardPanel {
    id: panel
    anchorItem: root
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(330))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(12)

        PanelSectionHeader {
          text: "QUICK SETTINGS"
          foreground: root.barForeground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
        }

        SwitchRow {
          glyph: "󰂠"
          title: "Do not disturb"
          status: root.dndOn ? "Notifications silenced" : "Notifications on"
          checked: root.dndOn
          onToggled: root.toggleDnd()
        }
        SwitchRow {
          glyph: "󰖔"
          title: "Night light"
          status: root.nightOn ? "Warm screen" : "Off"
          checked: root.nightOn
          onToggled: root.toggleNight()
        }
        SwitchRow {
          glyph: "󰛐"
          title: "Stay awake"
          status: root.awakeOn ? "Idle lock and screensaver paused" : "Locks when idle"
          checked: root.awakeOn
          onToggled: root.toggleAwake()
        }

        // Pointing devices (jaf-pointer-toggle). Stick and buttons are one
        // device and the stick needs the buttons, so the script couples them:
        // stick on -> buttons on, buttons off -> stick off.
        SwitchRow {
          visible: root.touchpadState !== "none"
          glyph: "󰟸"
          title: "Touchpad"
          status: root.touchpadState === "on" ? "On" : "Off"
          checked: root.touchpadState === "on"
          onToggled: root.togglePointer("touchpad")
        }
        SwitchRow {
          visible: root.trackpointState !== "none"
          glyph: "󰆽"
          title: "TrackPoint"
          status: root.trackpointState === "on" ? "Stick moves the pointer" : "Stick off"
          checked: root.trackpointState === "on"
          onToggled: root.togglePointer("trackpoint")
        }
        SwitchRow {
          visible: root.buttonsState !== "none"
          glyph: "󰍽"
          title: "TrackPoint buttons"
          status: root.buttonsState === "on"
                  ? (root.trackpointState === "on" ? "Left, middle, right · middle + stick scrolls" : "Left, middle, right")
                  : "Off"
          checked: root.buttonsState === "on"
          onToggled: root.togglePointer("buttons")
        }

        PanelSeparator { foreground: root.barForeground }

        PanelSectionHeader {
          text: "ACTIVITY"
          foreground: root.barForeground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
        }

        ActionRow {
          glyph: "󰑋"
          title: "Screen recording"
          status: root.recording ? "Recording now" : "Not recording"
          hot: root.recording
          actions: [root.recording ? "Stop" : "Start"]
          onAction: function(i) {
            root.run(root.recording ? "omarchy-capture-screenrecording --stop-recording"
                                    : "omarchy-menu toggle trigger.capture.screenrecord")
            root.close()
          }
        }
        ActionRow {
          glyph: "󰃰"
          title: "Reminders"
          status: root.reminderCount > 0
                  ? root.reminderCount + (root.reminderCount === 1 ? " pending" : " pending")
                    + (root.reminderText ? " · " + root.reminderText.split("\n")[0] : "")
                  : "None pending"
          actions: root.reminderCount > 0 ? ["Show", "New"] : ["New"]
          onAction: function(i) {
            var name = actions[i]
            Quickshell.execDetached(name === "Show" ? ["omarchy-reminder", "show"] : ["omarchy-reminder", "-i"])
            root.close()
          }
        }
        ActionRow {
          glyph: "󰗋"
          title: "Dictation"
          status: !root.dictationInstalled ? "Not set up"
                  : root.dictationState === "recording" ? "Listening"
                  : root.dictationState === "transcribing" ? "Transcribing" : "Ready"
          hot: root.dictationState === "recording"
          actions: [root.dictationInstalled ? "Settings" : "Set up"]
          onAction: function(i) { root.run("omarchy-voxtype-config"); root.close() }
        }
      }
    }
  }

  // Icon, title and status on the left; a ToggleSwitch on the right.
  component SwitchRow: Item {
    id: switchRow
    property string glyph: ""
    property string title: ""
    property string status: ""
    property bool checked: false
    signal toggled()

    width: parent ? parent.width : 0
    implicitHeight: Math.max(rowLabels.implicitHeight, rowSwitch.implicitHeight)

    RowLabels { id: rowLabels; glyph: switchRow.glyph; title: switchRow.title; status: switchRow.status; hot: switchRow.checked
                width: parent.width - rowSwitch.width - Style.space(10) }
    ToggleSwitch {
      id: rowSwitch
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      checked: switchRow.checked
      foreground: root.barForeground
      onToggled: switchRow.toggled()
    }
  }

  // Icon, title and status on the left; text buttons on the right.
  component ActionRow: Item {
    id: actionRow
    property string glyph: ""
    property string title: ""
    property string status: ""
    property bool hot: false
    property var actions: []
    signal action(int index)

    width: parent ? parent.width : 0
    implicitHeight: Math.max(actionLabels.implicitHeight, buttons.implicitHeight)

    RowLabels { id: actionLabels; glyph: actionRow.glyph; title: actionRow.title; status: actionRow.status; hot: actionRow.hot
                width: parent.width - buttons.width - Style.space(10) }
    Row {
      id: buttons
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(6)
      Repeater {
        model: actionRow.actions
        Rectangle {
          required property string modelData
          required property int index
          implicitWidth: btnText.implicitWidth + Style.space(18)
          implicitHeight: btnText.implicitHeight + Style.space(8)
          radius: Style.cornerRadius > 0 ? height / 2 : 0
          color: btnArea.containsMouse ? Qt.alpha(root.barForeground, 0.14) : "transparent"
          border.width: Math.max(1, Style.space(1))
          border.color: Qt.alpha(root.barForeground, 0.45)
          Text {
            id: btnText
            anchors.centerIn: parent
            text: modelData
            color: root.barForeground
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.caption
            font.bold: true
          }
          MouseArea {
            id: btnArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: actionRow.action(index)
          }
        }
      }
    }
  }

  component RowLabels: Row {
    property string glyph: ""
    property string title: ""
    property string status: ""
    property bool hot: false
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(10)

    Text {
      anchors.verticalCenter: parent.verticalCenter
      width: Style.font.iconLarge + Style.space(4)
      horizontalAlignment: Text.AlignHCenter
      text: glyph
      color: hot ? Color.bar.active : root.barForeground
      opacity: hot ? 1 : 0.75
      font.family: Style.font.family
      font.pixelSize: Style.font.iconLarge
    }
    Column {
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width - Style.font.iconLarge - Style.space(14)
      spacing: Style.space(1)
      Text {
        width: parent.width
        elide: Text.ElideRight
        text: title
        color: root.barForeground
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.bodySmall
        font.bold: true
      }
      Text {
        width: parent.width
        elide: Text.ElideRight
        text: status
        color: hot ? Color.bar.active : root.barForeground
        opacity: hot ? 1 : 0.6
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.caption
      }
    }
  }
}
