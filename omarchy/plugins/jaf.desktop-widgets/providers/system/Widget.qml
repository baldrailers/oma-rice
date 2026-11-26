// CPU and GPU load, memory, CPU and GPU temperature, root disk and (on a
// laptop) battery, drawn in one of four styles (the "style" setting):
//
//   rings    a gauge per reading, side by side (the default)
//   bars     one line each: name, a bar, the value
//   numbers  big figures in a grid
//   graphs   the last five minutes of each as a small line graph
//
// Which readings appear is also a setting; the GPU ones and the battery hide
// anyway where the machine has none.
import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../../kit"

Card {
  id: w
  // Set by the host (see PROVIDERS.md); source is this folder's Source.qml.
  property var host
  property var source
  property var manifest
  property var settings: ({})
  s: host ? host.s : 1
  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  readonly property var st: source ? source.stats : ({ battery: -1, gpu: -1, gpuTemp: -1 })
  readonly property var hist: source && source.history ? source.history : ({})
  readonly property var locale: Qt.locale(I18n.formatLocale)
  function n(v) { return Number(Math.round(v || 0)).toLocaleString(w.locale, "f", 0) }

  readonly property string style: ["rings", "bars", "numbers", "graphs"].indexOf(settings.style) >= 0 ? settings.style : "rings"
  function on(key) { return settings[key] !== false }

  // The readings to draw, in order: { key, caption, value (0-100 for the
  // gauge), text, warnAt }.
  readonly property var metrics: {
    var m = []
    function add(key, caption, value, text, warnAt) {
      m.push({ key: key, caption: caption, value: Math.max(0, Math.min(100, value || 0)), text: text, warnAt: warnAt })
    }
    add("cpu", strings.t("cpu"), st.cpu, n(st.cpu) + "%", 85)
    if (on("showGpu") && st.gpu >= 0) add("gpu", strings.t("gpu"), st.gpu, n(st.gpu) + "%", 85)
    add("mem", strings.t("ram"), st.mem, n(st.mem) + "%", 85)
    if (on("showTemps")) {
      add("temp", strings.t("cpuTemp"), st.temp, st.temp > 0 ? n(st.temp) + "°" : "–", 85)
      if (on("showGpu") && st.gpuTemp >= 0) add("gpuTemp", strings.t("gpuTemp"), st.gpuTemp, n(st.gpuTemp) + "°", 85)
    }
    if (on("showDisk")) add("disk", strings.t("disk"), st.disk, n(st.disk) + "%", 90)
    if (on("showBattery") && st.battery >= 0) add("battery", strings.t("battery"), st.battery, n(st.battery) + "%", 101)
    return m
  }
  readonly property int count: Math.max(1, metrics.length)

  // Rings keep widget.json's height; the other styles grow to fit.
  readonly property real chrome: 2 * pad + shadowY + (bare ? 0 : 2 * borderWidth)
  readonly property real preferredHeight: {
    switch (style) {
    case "bars": return bars.implicitHeight + chrome
    case "numbers": return numbers.implicitHeight + chrome
    case "graphs": return graphs.implicitHeight + chrome
    default: return ringD + 22 * s + chrome
    }
  }

  // ------------------------------------------------------------------ rings
  readonly property real gap: 8 * s
  readonly property real ringD: Math.min(52 * s, (contentWidth - (count - 1) * gap) / count)

  Row {
    visible: w.style === "rings"
    anchors.centerIn: parent
    spacing: w.count > 1 ? (parent.width - w.count * w.ringD) / (w.count - 1) : 0
    Repeater {
      model: w.style === "rings" ? w.metrics : []
      Ring {
        required property var modelData
        s: w.s
        d: w.ringD
        value: modelData.value
        warnAt: modelData.warnAt
        centre: modelData.text
        caption: modelData.caption
      }
    }
  }

  // ------------------------------------------------------------------- bars
  Column {
    id: bars
    visible: w.style === "bars"
    width: parent.width
    spacing: 7 * w.s
    Repeater {
      model: w.style === "bars" ? w.metrics : []
      Item {
        required property var modelData
        width: bars.width
        height: barLabel.implicitHeight
        Label {
          id: barLabel
          s: w.s
          px: 12
          dim: true
          width: 54 * w.s
          text: modelData.caption
        }
        Bar {
          x: 58 * w.s
          width: parent.width - x - 48 * w.s
          anchors.verticalCenter: parent.verticalCenter
          s: w.s
          value: modelData.value
          warnAt: modelData.warnAt
        }
        Label {
          anchors.right: parent.right
          s: w.s
          px: 12
          strong: true
          horizontalAlignment: Text.AlignRight
          width: 44 * w.s
          text: modelData.text
        }
      }
    }
  }

  // ---------------------------------------------------------------- numbers
  Grid {
    id: numbers
    visible: w.style === "numbers"
    width: parent.width
    columns: w.count <= 4 ? w.count : Math.ceil(w.count / 2)
    rowSpacing: 10 * w.s
    Repeater {
      model: w.style === "numbers" ? w.metrics : []
      Column {
        required property var modelData
        width: numbers.width / numbers.columns
        Label {
          s: w.s
          px: 24
          strong: true
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          color: modelData.value >= modelData.warnAt ? Color.urgent : Color.popups.text
          text: modelData.text
        }
        Label {
          s: w.s
          px: 11
          dim: true
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          text: modelData.caption
        }
      }
    }
  }

  // ----------------------------------------------------------------- graphs
  Grid {
    id: graphs
    visible: w.style === "graphs"
    width: parent.width
    columns: w.count > 4 ? 3 : 2
    columnSpacing: 14 * w.s
    rowSpacing: 10 * w.s
    Repeater {
      model: w.style === "graphs" ? w.metrics : []
      Column {
        id: cell
        required property var modelData
        width: (graphs.width - (graphs.columns - 1) * graphs.columnSpacing) / graphs.columns
        spacing: 3 * w.s
        Item {
          width: parent.width
          height: valueLabel.implicitHeight
          Label { s: w.s; px: 11; dim: true; text: cell.modelData.caption; anchors.baseline: valueLabel.baseline }
          Label { id: valueLabel; anchors.right: parent.right; s: w.s; px: 13; strong: true; text: cell.modelData.text }
        }
        Graph {
          width: parent.width
          height: 26 * w.s
          s: w.s
          values: w.hist[cell.modelData.key] || []
          max: 100
          warnAt: cell.modelData.warnAt
        }
      }
    }
  }
}
