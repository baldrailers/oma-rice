import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// CPU / RAM / GPU load.
//
// One long-lived `sh` loop emits raw counters; the arithmetic happens here. That
// is deliberately cheaper than spawning a process per sample, and avoids reading
// /proc through FileView (procfs reports size 0, which file-watchers dislike).
//
// GPU is the awkward one. amdgpu exposes real utilisation as gpu_busy_percent,
// but Intel's i915 exposes no engine-busy counter in sysfs -- only frequency --
// so on Intel this reports act/max frequency as a *proxy* for load, flagged as
// such in the tooltip. NVIDIA exposes neither, so it is read through a
// long-lived nvidia-smi -- but only when it is the GPU Hyprland renders on
// (AQ_DRM_DEVICES, as on the Nitro) or the only one. The card is discovered by
// driver name rather than a hardcoded index, so this survives a different machine.
//
// Click it for a panel in Omarchy's own style (KeyboardPanel, as the battery
// and network widgets use): CPU, memory and GPU meters with detail, every
// temperature sensor, and the busiest processes. Those details come from
// details.sh, run only while the panel is open.
Panel {
  id: root
  moduleName: "jaf.sysmon"
  ipcTarget: "jaf.sysmon"

  // Panel, unlike BarWidget, has no orientation helpers of its own.
  readonly property bool vertical: bar ? bar.vertical : false
  readonly property int barSize: bar ? bar.barSize : Style.bar.sizeHorizontal

  readonly property int intervalSec: Number(setting("interval", 2))
  // Show the GPU figure at all? Meaningless on machines with no usable counter.
  readonly property bool showGpu: Style.boolToken(setting("gpu", true), true)
  // CPU temperature, shown only once a sensor has actually reported.
  readonly property bool showTemp: Style.boolToken(setting("temp", true), true) && root.cpuTemp > 0
  // GPU temperature, likewise only once the GPU has reported one.
  readonly property bool showGpuTemp: root.showGpu && Style.boolToken(setting("gpuTemp", true), true) && root.gpuTemp > 0

  property int cpuPct: 0
  property int ramPct: 0
  property int gpuPct: 0
  property bool gpuIsUtil: false      // true = real utilisation, false = freq proxy
  property string gpuSource: ""       // "nvidia" when read through nvidia-smi
  property real ramUsedGb: 0
  property real ramTotalGb: 0
  property int gpuFreq: 0
  property int gpuFreqMax: 0
  property int cpuTemp: 0             // degrees C; 0 = no sensor found
  property int gpuTemp: 0             // degrees C; 0 = no sensor found

  // Previous /proc/stat jiffies, for the delta.
  property real prevTotal: -1
  property real prevIdle: -1

  // Smooth the GPU proxy: Intel's frequency slams between its floor and max, so
  // the raw value reads as a strobe rather than a load level.
  property real gpuSmoothed: 0

  function clampPct(v) {
    return Math.max(0, Math.min(100, Math.round(v)))
  }

  // Color exposes only foreground/background/accent/urgent/muted at the top
  // level -- there is no Color.yellow -- and on Lightgrid bar.text is already the
  // accent, so an "accent = medium" tier would be invisible. Two tiers it is.
  readonly property int warnAt: Number(setting("warnAt", 85))
  // Temperature has its own threshold, in degrees C. Ryzen mobile chips run up
  // to ~95 C by design, so 85 flags "hot" well before the chip throttles.
  readonly property int tempWarnAt: Number(setting("tempWarnAt", 85))

  // Nerd Font glyphs, overridable per-instance from shell.json -- set them to
  // emoji if you prefer. Chips for CPU and RAM were indistinguishable at bar
  // size, so RAM uses the stacked-database glyph instead.
  readonly property string cpuGlyph: setting("cpuGlyph", "\uf2db")          // microchip
  readonly property string ramGlyph: setting("ramGlyph", "\udb80\uddbc")    // database
  readonly property string gpuGlyph: setting("gpuGlyph", "\udb82\udcae")    // expansion card
  readonly property string tempGlyph: setting("tempGlyph", "\uf2c9")        // thermometer
  readonly property string gpuTempGlyph: setting("gpuTempGlyph", "\uf2c9")  // thermometer, sits after GPU
  // Glyphs come from the icon font, not the bar's UI font: under a proportional
  // face like Orbitron they would only resolve through per-glyph fallback.
  readonly property bool useGlyphs: Style.boolToken(setting("glyphs", true), true)

  function colorFor(pct) {
    if (pct >= root.warnAt) return Color.bar.active
    return bar ? bar.barForeground : Color.foreground
  }

  function tempColor(deg) {
    if (deg >= root.tempWarnAt) return Color.bar.active
    return bar ? bar.barForeground : Color.foreground
  }

  // One readout per metric, for the horizontal and vertical layouts alike.
  // Each temperature follows the load it belongs to (CPU, CPU°, RAM, GPU,
  // GPU°), so the two thermometers read apart by position.
  readonly property var metrics: {
    var m = ["CPU"]
    if (root.showTemp) m.push("TEMP")
    m.push("RAM")
    if (root.showGpu) m.push("GPU")
    if (root.showGpuTemp) m.push("GTEMP")
    return m
  }
  // A side rail shows fewer gauges ("railMetrics", default CPU and RAM); the
  // rest are in the rail popout (the tooltip), the panel and the dashboard.
  readonly property var railMetrics: {
    var want = setting("railMetrics", ["CPU", "RAM"])
    var list = Array.isArray(want) ? want : ["CPU", "RAM"]
    return root.metrics.filter(function(k) { return list.indexOf(k) !== -1 })
  }
  function isTemp(k) { return k === "TEMP" || k === "GTEMP" }
  function valueOf(k) {
    return k === "CPU" ? root.cpuPct : k === "RAM" ? root.ramPct : k === "GPU" ? root.gpuPct
         : k === "GTEMP" ? root.gpuTemp : root.cpuTemp
  }
  function glyphOf(k) {
    return k === "CPU" ? root.cpuGlyph : k === "RAM" ? root.ramGlyph : k === "GPU" ? root.gpuGlyph
         : k === "GTEMP" ? root.gpuTempGlyph : root.tempGlyph
  }
  function colorOf(k) {
    return root.isTemp(k) ? root.tempColor(root.valueOf(k)) : root.colorFor(root.valueOf(k))
  }
  function unitOf(k) { return root.isTemp(k) ? "\u00b0" : "%" }

  function handleLine(line) {
    var f = line.split(" ")
    if (f[0] === "CPU" && f.length >= 3) {
      var total = Number(f[1])
      var idle = Number(f[2])
      if (root.prevTotal >= 0) {
        var dt = total - root.prevTotal
        var di = idle - root.prevIdle
        if (dt > 0) root.cpuPct = root.clampPct((1 - di / dt) * 100)
      }
      root.prevTotal = total
      root.prevIdle = idle
    } else if (f[0] === "MEM" && f.length >= 3) {
      var kbTotal = Number(f[1])
      var kbAvail = Number(f[2])
      if (kbTotal > 0) {
        root.ramPct = root.clampPct((1 - kbAvail / kbTotal) * 100)
        root.ramTotalGb = kbTotal / 1048576
        root.ramUsedGb = (kbTotal - kbAvail) / 1048576
      }
    } else if (f[0] === "GPUBUSY" && f.length >= 2) {
      root.gpuIsUtil = true
      root.gpuSmoothed = Number(f[1])
      root.gpuPct = root.clampPct(root.gpuSmoothed)
    } else if (f[0] === "GPUFREQ" && f.length >= 3) {
      root.gpuIsUtil = false
      root.gpuFreq = Number(f[1])
      root.gpuFreqMax = Number(f[2])
      var pct = root.gpuFreqMax > 0 ? (root.gpuFreq / root.gpuFreqMax) * 100 : 0
      // Exponential moving average, so a single spike does not dominate.
      root.gpuSmoothed = root.gpuSmoothed * 0.6 + pct * 0.4
      root.gpuPct = root.clampPct(root.gpuSmoothed)
    } else if (f[0] === "GPUSRC" && f.length >= 2) {
      root.gpuSource = f[1]
    } else if (f[0] === "TEMP" && f.length >= 2) {
      root.cpuTemp = Math.round(Number(f[1]) / 1000)
    } else if (f[0] === "GTEMP" && f.length >= 2) {
      root.gpuTemp = Math.round(Number(f[1]) / 1000)
    }
  }

  // ------------------------------------------------------------ panel details
  property string hostName: ""
  property real uptimeSec: 0
  property var loadAvg: []
  property int threads: 0
  property int freqMhz: 0
  property real swapUsedGb: 0
  property real swapTotalGb: 0
  property real vramUsedMb: 0
  property real vramTotalMb: 0
  property real gttUsedGb: 0
  property real gttTotalGb: 0
  property var sensors: []        // [{ label, deg }]
  property var fans: []           // [{ label, rpm }]
  property var procs: []          // [{ cpu, mem, name }]

  function uptimeText(sec) {
    var d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600), m = Math.floor(sec % 3600 / 60)
    return (d > 0 ? d + "d " : "") + (d > 0 || h > 0 ? h + "h " : "") + m + "m"
  }

  function parseDetails(text) {
    var sensors = [], procs = [], fans = []
    var order = ["CPU", "GPU", "SSD", "Wi-Fi"]
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var f = lines[i].trim().split(/\s+/)
      switch (f[0]) {
      case "HOST": root.hostName = f[1] || ""; break
      case "UP": root.uptimeSec = Number(f[1]); break
      case "LOAD": root.loadAvg = f.slice(1, 4); break
      case "THREADS": root.threads = Number(f[1]); break
      case "FREQ": root.freqMhz = Number(f[1]); break
      case "SWAP":
        root.swapUsedGb = Number(f[1]) / 1048576
        root.swapTotalGb = Number(f[2]) / 1048576
        break
      case "VRAM":
        root.vramUsedMb = Number(f[1]) / 1048576
        root.vramTotalMb = Number(f[2]) / 1048576
        break
      case "GTT":
        root.gttUsedGb = Number(f[1]) / 1073741824
        root.gttTotalGb = Number(f[2]) / 1073741824
        break
      case "SENSOR": sensors.push({ label: f[1], deg: Math.round(Number(f[2]) / 1000) }); break
      case "FAN": fans.push({ rpm: Number(f[1]), label: f.slice(2).join(" ") }); break
      case "PROC": procs.push({ cpu: Number(f[1]), mem: Number(f[2]), name: f.slice(3).join(" ") }); break
      }
    }
    sensors.sort(function(a, b) { return order.indexOf(a.label) - order.indexOf(b.label) })
    root.sensors = sensors
    root.fans = fans
    root.procs = procs
  }

  Process {
    id: detailsProc
    command: ["sh", String(Qt.resolvedUrl("details.sh")).replace(/^file:\/\//, ""), root.gpuSource]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.parseDetails(text) }
  }

  // Refresh only while the panel is open; the bar itself never pays for this.
  Timer {
    interval: 2000
    repeat: true
    triggeredOnStart: true
    running: root.opened
    onTriggered: if (!detailsProc.running) detailsProc.running = true
  }

  Process {
    running: true
    command: ["sh", "-c",
      // Find a GPU whose driver we know how to read, by driver name rather than
      // card index.
      'gpudir=""; nvdir=""; ' +
      'for c in /sys/class/drm/card*/; do ' +
      '  d=$(readlink -f "$c/device/driver" 2>/dev/null); d=${d##*/}; ' +
      '  case "$d" in ' +
      '    amdgpu|i915|xe) [ -z "$gpudir" ] && gpudir="$c";; ' +
      '    nvidia) [ -z "$nvdir" ] && nvdir="$c";; ' +
      '  esac; ' +
      'done; ' +
      // NVIDIA has no busy counter in sysfs; nvidia-smi reports real
      // utilisation. Read it only when NVIDIA is what Hyprland renders on (first
      // entry of AQ_DRM_DEVICES, as on the Nitro) or the only GPU: polling an
      // idle hybrid dGPU would keep it from runtime-suspending.
      'nv=""; ' +
      'if [ -n "$nvdir" ] && command -v nvidia-smi >/dev/null 2>&1; then ' +
      '  primary=$(readlink -f "${AQ_DRM_DEVICES%%:*}" 2>/dev/null); ' +
      '  if [ -z "$gpudir" ] || [ "${primary##*/}" = "$(basename "$nvdir")" ]; then nv=1; fi; ' +
      'fi; ' +
      // One long-lived nvidia-smi rather than one per sample (~35 ms each).
      // When this loop is stopped the trap kills awk, and nvidia-smi then dies
      // of SIGPIPE on its next write; if the loop is SIGKILLed, awk gets the
      // SIGPIPE instead once the shell closes the read end.
      'if [ -n "$nv" ]; then ' +
      '  echo "GPUSRC nvidia"; ' +
      '  nvidia-smi --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits -l ' + root.intervalSec +
      '    | awk -F", *" \'{ print "GPUBUSY", $1 + 0; if ($2 + 0 > 0) print "GTEMP", ($2 + 0) * 1000; fflush() }\' & ' +
      '  nvpid=$!; trap \'kill $nvpid 2>/dev/null; exit\' INT TERM HUP; ' +
      'fi; ' +
      // CPU temperature, likewise found by driver name: k10temp/zenpower on AMD
      // (temp1 is Tctl), coretemp on Intel (temp1 is the package).
      'tempfile=""; ' +
      'for h in /sys/class/hwmon/hwmon*; do ' +
      '  case "$(cat "$h/name" 2>/dev/null)" in k10temp|zenpower|coretemp|cpu_thermal) ' +
      '    [ -r "$h/temp1_input" ] && { tempfile="$h/temp1_input"; break; };; esac; ' +
      'done; ' +
      // GPU temperature (non-NVIDIA) from the GPU driver's hwmon sensor.
      'gtempfile=""; ' +
      'for h in /sys/class/hwmon/hwmon*; do ' +
      '  case "$(cat "$h/name" 2>/dev/null)" in amdgpu|i915|xe|nouveau) ' +
      '    [ -r "$h/temp1_input" ] && { gtempfile="$h/temp1_input"; break; };; esac; ' +
      'done; ' +
      'while :; do ' +
      '  awk \'/^cpu /{t=0; for(i=2;i<=NF;i++) t+=$i; print "CPU", t, $5+$6; exit}\' /proc/stat; ' +
      '  awk \'/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} END{print "MEM", t, a}\' /proc/meminfo; ' +
      '  if [ -z "$nv" ] && [ -n "$gpudir" ]; then ' +
      '    if [ -r "$gpudir/device/gpu_busy_percent" ]; then ' +
      '      printf "GPUBUSY %s\\n" "$(cat "$gpudir/device/gpu_busy_percent")"; ' +
      '    elif [ -r "$gpudir/gt_act_freq_mhz" ]; then ' +
      '      printf "GPUFREQ %s %s\\n" "$(cat "$gpudir/gt_act_freq_mhz")" "$(cat "$gpudir/gt_max_freq_mhz")"; ' +
      '    fi; ' +
      '  fi; ' +
      '  [ -n "$tempfile" ] && printf "TEMP %s\\n" "$(cat "$tempfile")"; ' +
      '  [ -z "$nv" ] && [ -n "$gtempfile" ] && printf "GTEMP %s\\n" "$(cat "$gtempfile")"; ' +
      '  sleep ' + root.intervalSec + '; ' +
      'done']

    stdout: SplitParser {
      onRead: function(data) { root.handleLine(data) }
    }
  }

  readonly property real trailingGap: root.vertical ? 0 : Style.spaceReal(2)

  implicitWidth: vertical ? barSize : row.implicitWidth + trailingGap
  implicitHeight: vertical ? col.implicitHeight : barSize

  // The readout sits inside a WidgetButton for hover, tooltip and the click
  // that opens the panel; the tooltip steps aside while the panel is open.
  WidgetButton {
    id: hoverHost
    anchors.fill: parent
    bar: root.bar
    text: ""
    hasVisualContent: true
    labelVisible: false
    pressable: true
    onPressed: function(b) { root.toggle() }
    tooltipText: root.opened ? "" : "CPU " + root.cpuPct + "%\n"
                 + "RAM " + root.ramPct + "%  (" + root.ramUsedGb.toFixed(1) + " / "
                 + root.ramTotalGb.toFixed(1) + " GiB)"
                 + (root.showGpu
                    ? "\n" + (root.gpuIsUtil
                       ? "GPU " + root.gpuPct + "%  (utilisation)"
                       : "GPU " + root.gpuPct + "%  (" + root.gpuFreq + " / " + root.gpuFreqMax
                         + " MHz \u2014 frequency proxy, not utilisation)")
                    : "")
                 + (root.showTemp ? "\nCPU temperature " + root.cpuTemp + "\u00b0C" : "")
                 + (root.showGpuTemp ? "\nGPU temperature " + root.gpuTemp + "\u00b0C" : "")
  }

  // Horizontal bars get one line; vertical bars stack.
  Row {
    id: row
    visible: !root.vertical
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(7)

    Repeater {
      model: root.metrics

      Row {
        required property string modelData
        spacing: Style.space(3)

        readonly property int value: root.valueOf(modelData)
        readonly property string glyph: root.glyphOf(modelData)
        readonly property color tint: root.colorOf(modelData)

        Text {
          text: root.useGlyphs ? parent.glyph : parent.modelData
          color: root.useGlyphs
                 ? parent.tint
                 : Qt.alpha(root.bar ? root.bar.barForeground : Color.foreground, 0.45)
          // Icon font for glyphs; the bar's UI font for the text fallback.
          font.family: root.useGlyphs ? Style.font.family
                                      : (root.bar ? root.bar.fontFamily : Style.font.family)
          font.pixelSize: root.useGlyphs ? Style.font.icon : Style.font.caption
          anchors.verticalCenter: parent.verticalCenter
          Behavior on color { ColorAnimation { duration: 200 } }
        }

        Text {
          text: parent.value + root.unitOf(parent.modelData)
          color: parent.tint
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.bodySmall
          anchors.verticalCenter: parent.verticalCenter
          Behavior on color { ColorAnimation { duration: 200 } }
        }
      }
    }
  }

  // On a side rail there is no room for "43%": each metric is a ring gauge
  // round its glyph instead, filling clockwise from the top. Loads read 0-100%;
  // temperatures 30-100 C. Exact figures are in the tooltip and the panel.
  Column {
    id: col
    visible: root.vertical
    anchors.horizontalCenter: parent.horizontalCenter
    topPadding: Style.space(2)
    bottomPadding: Style.space(2)
    spacing: Style.space(3)

    Repeater {
      model: root.railMetrics

      Item {
        id: gauge
        required property string modelData
        readonly property int value: root.valueOf(modelData)
        readonly property real fraction: root.isTemp(modelData)
          ? Math.max(0, Math.min(1, (value - 30) / 70))
          : Math.max(0, Math.min(1, value / 100))
        readonly property color tint: root.colorOf(modelData)
        readonly property real ring: Math.max(14, Math.min(root.barSize - Style.space(5), 24))
        readonly property real stroke: Math.max(2, Math.round(ring / 9))

        width: root.barSize
        height: ring

        Shape {
          anchors.centerIn: parent
          width: gauge.ring
          height: gauge.ring
          preferredRendererType: Shape.CurveRenderer

          ShapePath {
            fillColor: "transparent"
            strokeColor: Qt.alpha(root.bar ? root.bar.barForeground : Color.foreground, 0.18)
            strokeWidth: gauge.stroke
            PathAngleArc {
              centerX: gauge.ring / 2; centerY: gauge.ring / 2
              radiusX: (gauge.ring - gauge.stroke) / 2; radiusY: radiusX
              startAngle: 0; sweepAngle: 360
            }
          }
          ShapePath {
            fillColor: "transparent"
            // Accent while fine, the alert colour past the warn threshold.
            strokeColor: gauge.value >= (root.isTemp(gauge.modelData) ? root.tempWarnAt : root.warnAt)
                         ? Color.bar.active : Color.accent
            strokeWidth: gauge.stroke
            capStyle: ShapePath.FlatCap
            PathAngleArc {
              centerX: gauge.ring / 2; centerY: gauge.ring / 2
              radiusX: (gauge.ring - gauge.stroke) / 2; radiusY: radiusX
              startAngle: -90
              sweepAngle: Math.max(0.001, 360 * gauge.fraction)
              Behavior on sweepAngle { NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic } }
            }
          }
        }

        Text {
          anchors.centerIn: parent
          text: root.glyphOf(gauge.modelData)
          color: gauge.tint
          font.family: Style.font.family
          font.pixelSize: Math.round(gauge.ring * 0.46)
          Behavior on color { ColorAnimation { duration: 200 } }
        }
      }
    }
  }

  // ------------------------------------------------------------------ panel
  KeyboardPanel {
    id: panel
    anchorItem: hoverHost
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(340))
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

        PanelHero {
          width: parent.width
          title: root.hostName || "System"
          meta: root.uptimeSec > 0 ? "up " + root.uptimeText(root.uptimeSec) : ""
          foreground: root.barForeground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          iconComponent: Component {
            Text {
              text: root.cpuGlyph
              color: root.barForeground
              font.family: Style.font.family
              font.pixelSize: Style.font.display
            }
          }
        }

        PanelSeparator { foreground: root.barForeground }

        // CPU
        Section {
          title: "CPU"
          value: root.cpuPct + "%"
          fraction: root.cpuPct / 100
          warn: root.cpuPct >= root.warnAt
        }
        Pairs {
          rows: [
            ["Load", root.loadAvg.length ? root.loadAvg.join("  ") : "—"],
            ["Clock", root.freqMhz > 0 ? (root.freqMhz / 1000).toFixed(2) + " GHz" : "—"],
            ["Threads", root.threads > 0 ? String(root.threads) : "—"],
            ["Temperature", root.cpuTemp > 0 ? root.cpuTemp + "°C" : "—"]
          ]
        }

        PanelSeparator { foreground: root.barForeground }

        // Memory
        Section {
          title: "MEMORY"
          value: root.ramUsedGb.toFixed(1) + " / " + root.ramTotalGb.toFixed(1) + " GiB"
          fraction: root.ramPct / 100
          warn: root.ramPct >= root.warnAt
        }
        Pairs {
          rows: [["Swap", root.swapTotalGb > 0
                  ? root.swapUsedGb.toFixed(1) + " / " + root.swapTotalGb.toFixed(1) + " GiB" : "none"]]
        }

        PanelSeparator { foreground: root.barForeground; visible: root.showGpu }

        // GPU
        Section {
          visible: root.showGpu
          title: root.gpuIsUtil ? "GPU" : "GPU (clock)"
          value: root.gpuPct + "%"
          fraction: root.gpuPct / 100
          warn: root.gpuPct >= root.warnAt
        }
        Pairs {
          visible: root.showGpu && (root.vramTotalMb > 0 || root.gpuTemp > 0)
          // NVIDIA reports no shared (GTT) figure, so that row only shows on amdgpu.
          rows: (root.vramTotalMb > 0
                 ? [["Dedicated", Math.round(root.vramUsedMb) + " / " + Math.round(root.vramTotalMb) + " MiB"]] : [])
                .concat(root.gpuTemp > 0 ? [["Temperature", root.gpuTemp + "°C"]] : [])
                .concat(root.gttTotalGb > 0
                        ? [["Shared", root.gttUsedGb.toFixed(1) + " / " + root.gttTotalGb.toFixed(1) + " GiB"]] : [])
        }

        PanelSeparator { foreground: root.barForeground; visible: root.sensors.length > 0 }

        // Temperatures
        PanelSectionHeader {
          visible: root.sensors.length > 0
          text: "TEMPERATURES"
          foreground: root.barForeground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
        }
        Pairs {
          visible: root.sensors.length > 0
          rows: root.sensors.map(function(t) { return [t.label, t.deg + "°C", t.deg >= root.tempWarnAt] })
        }

        PanelSeparator { foreground: root.barForeground; visible: root.fans.length > 0 }

        // Fans, where a driver reports them (see details.sh)
        PanelSectionHeader {
          visible: root.fans.length > 0
          text: "FANS"
          foreground: root.barForeground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
        }
        Pairs {
          visible: root.fans.length > 0
          rows: root.fans.map(function(f) { return [f.label, f.rpm + " RPM"] })
        }

        PanelSeparator { foreground: root.barForeground; visible: root.procs.length > 0 }

        // Busiest processes
        PanelSectionHeader {
          visible: root.procs.length > 0
          text: "TOP PROCESSES"
          foreground: root.barForeground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
        }
        Pairs {
          visible: root.procs.length > 0
          rows: root.procs.map(function(p) { return [p.name, p.cpu.toFixed(1) + "% CPU  " + p.mem.toFixed(1) + "% RAM"] })
        }
      }
    }
  }

  // A section title with its headline figure on the right and a meter below.
  component Section: Column {
    property string title: ""
    property string value: ""
    property real fraction: 0
    property bool warn: false
    readonly property color tint: warn ? Color.bar.active : root.barForeground

    width: parent ? parent.width : 0
    spacing: Style.space(6)

    Item {
      width: parent.width
      implicitHeight: sectionTitle.implicitHeight
      PanelSectionHeader {
        id: sectionTitle
        text: title
        foreground: root.barForeground
        fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
      }
      Text {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: value
        color: tint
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
        anchors.verticalCenter: track.verticalCenter
        height: track.height
        radius: track.radius
        color: tint
        width: Math.max(track.height, track.width * Math.max(0, Math.min(1, fraction)))
        Behavior on width { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 220 } }
      }
    }
  }

  // Label / value rows; an optional third element flags the value as hot.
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
          elide: Text.ElideRight
          width: parent.width * 0.5
        }
        Text {
          anchors.right: parent.right
          text: modelData[1]
          color: modelData[2] ? Color.bar.active : root.barForeground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.bodySmall
        }
      }
    }
  }
}
