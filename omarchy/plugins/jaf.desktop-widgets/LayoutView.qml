// Draws a layout: what a command widget prints as JSON (PROVIDERS.md,
// "Layouts"), or its plain label<TAB>value lines turned into one.
//
//   { "title": "…", "layout": "list|row|grid|stack", "columns": 3, "gap": 8,
//     "items": [ { "type": "text|stat|ring|bar|graph|image|icon|divider|kv", … } ] }
//
// Every item may carry "open" (an https:// URL or a file path) to open it on
// click. Text is always plain; images go through kit/Picture's source rules.
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import "kit"

Item {
  id: view
  property var spec: ({})
  property real s: 1
  property bool editing: false
  property string fallbackTitle: ""

  readonly property string layout: ["list", "row", "grid", "stack"].indexOf(spec.layout) >= 0 ? spec.layout : "list"
  readonly property var items: Array.isArray(spec.items) ? spec.items.slice(0, 40) : []
  readonly property int columns: layout === "row" ? Math.max(1, items.length)
                               : layout === "grid" ? Math.max(1, Math.min(8, Number(spec.columns) || 2)) : 1
  readonly property real gap: Math.max(0, Math.min(40, Number(spec.gap) >= 0 && spec.gap !== undefined ? Number(spec.gap) : 8)) * s
  readonly property string title: spec.title !== undefined ? String(spec.title) : fallbackTitle

  implicitHeight: column.implicitHeight

  function tone(t) {
    if (t === "accent") return Color.accent
    if (t === "urgent") return Color.urgent
    if (t === "dim") return Util.alpha(Color.popups.text, 0.6)
    return Color.popups.text
  }

  function open(target) {
    var v = String(target || "")
    if (/^https:\/\/\S+$/.test(v) || /^(~\/|\/)\S*$/.test(v))
      Quickshell.execDetached(["sh", "-c", 'p=$1; case $p in "~/"*) p=$HOME/${p#\~/};; esac; exec xdg-open "$p"', "sh", v])
  }

  Column {
    id: column
    width: parent.width
    spacing: view.gap

    Label {
      visible: view.title !== ""
      s: view.s
      px: 12
      strong: true
      color: Color.accent
      font.letterSpacing: 1.5 * view.s
      font.capitalization: Font.AllUppercase
      width: parent.width
      text: view.title
    }

    GridLayout {
      width: parent.width
      columns: view.columns
      columnSpacing: view.gap
      rowSpacing: view.gap

      Repeater {
        model: view.items
        Item {
          id: cell
          required property var modelData
          required property int index
          readonly property var it: modelData && typeof modelData === "object" ? modelData : ({ type: "text", value: String(modelData) })
          // stack: the first item spans the width large; the rest follow.
          readonly property bool hero: view.layout === "stack" && index === 0
          Layout.fillWidth: true
          Layout.preferredWidth: (view.width - (view.columns - 1) * view.gap) / view.columns
          Layout.columnSpan: 1
          implicitHeight: loader.item ? loader.item.implicitHeight : 0
          Layout.preferredHeight: implicitHeight

          Loader {
            id: loader
            width: parent.width
            sourceComponent: ({ text: textC, stat: statC, ring: ringC, bar: barC, graph: graphC, image: imageC, icon: iconC, divider: dividerC, kv: kvC })[cell.it.type] || textC
          }

          MouseArea {
            anchors.fill: parent
            visible: !!cell.it.open
            enabled: !view.editing
            cursorShape: Qt.PointingHandCursor
            onClicked: view.open(cell.it.open)
          }

          Component {
            id: textC
            Label {
              s: view.s
              px: Math.max(8, Math.min(72, Number(cell.it.size) || (cell.hero ? 24 : 14)))
              strong: !!cell.it.bold || cell.hero
              color: view.tone(cell.it.tone)
              horizontalAlignment: cell.it.align === "center" ? Text.AlignHCenter : cell.it.align === "right" ? Text.AlignRight : Text.AlignLeft
              wrapMode: cell.it.wrap ? Text.Wrap : Text.NoWrap
              maximumLineCount: cell.it.wrap ? 4 : 1
              text: String(cell.it.value === undefined ? "" : cell.it.value)
            }
          }

          Component {
            id: statC
            Column {
              spacing: 0
              Label {
                s: view.s
                px: Math.max(12, Math.min(72, Number(cell.it.size) || (cell.hero ? 44 : 28)))
                strong: true
                color: view.tone(cell.it.tone)
                width: parent ? parent.width : 0
                text: String(cell.it.value === undefined ? "" : cell.it.value)
              }
              Label {
                visible: !!cell.it.label
                s: view.s
                px: 11
                dim: true
                width: parent ? parent.width : 0
                text: String(cell.it.label || "")
              }
            }
          }

          Component {
            id: ringC
            Item {
              implicitHeight: ring.implicitHeight
              Ring {
                id: ring
                anchors.horizontalCenter: parent.horizontalCenter
                s: view.s
                d: Math.min(parent.width, (Number(cell.it.size) || (cell.hero ? 80 : 52)) * view.s)
                value: Number(cell.it.value) || 0
                warnAt: cell.it.warnAt !== undefined ? Number(cell.it.warnAt) : 85
                centre: cell.it.centre !== undefined ? String(cell.it.centre) : Math.round(Number(cell.it.value) || 0) + "%"
                caption: String(cell.it.label || "")
              }
            }
          }

          Component {
            id: barC
            Column {
              spacing: 3 * view.s
              Item {
                width: parent ? parent.width : 0
                height: barLabel.implicitHeight
                visible: !!cell.it.label || cell.it.text !== undefined
                Label { id: barLabel; s: view.s; px: 12; text: String(cell.it.label || ""); width: parent.width * 0.6 }
                Label {
                  anchors.right: parent.right
                  s: view.s
                  px: 12
                  dim: true
                  text: cell.it.text !== undefined ? String(cell.it.text) : Math.round(Number(cell.it.value) || 0) + "%"
                }
              }
              Bar {
                width: parent ? parent.width : 0
                s: view.s
                value: Number(cell.it.value) || 0
                warnAt: cell.it.warnAt !== undefined ? Number(cell.it.warnAt) : 101
                tone: view.tone(cell.it.tone || "accent")
              }
            }
          }

          Component {
            id: graphC
            Column {
              spacing: 3 * view.s
              // Copied by index: a list in model data isn't a JavaScript array.
              readonly property var values: {
                var v = cell.it.values, out = []
                var n = v && typeof v === "object" ? Math.min(Number(v.length) || 0, 100000) : 0
                for (var i = Math.max(0, n - 240); i < n; ++i) out.push(Number(v[i]))
                return out
              }
              Item {
                width: parent ? parent.width : 0
                height: graphLabel.implicitHeight
                visible: !!cell.it.label || cell.it.text !== undefined || parent.values.length > 0
                Label { id: graphLabel; s: view.s; px: 12; text: String(cell.it.label || ""); width: parent.width * 0.6 }
                Label {
                  anchors.right: parent.right
                  s: view.s
                  px: 12
                  dim: true
                  text: {
                    if (cell.it.text !== undefined) return String(cell.it.text)
                    var v = parent.parent.values
                    return v.length ? String(Math.round(Number(v[v.length - 1]) * 10) / 10) : ""
                  }
                }
              }
              Graph {
                width: parent ? parent.width : 0
                height: Math.max(12, Math.min(200, Number(cell.it.height) || (cell.hero ? 56 : 32))) * view.s
                s: view.s
                values: parent.values
                points: Math.max(2, Math.min(240, Number(cell.it.points) || Math.max(parent.values.length, 2)))
                min: Number(cell.it.min) || 0
                max: cell.it.max !== undefined && isFinite(Number(cell.it.max)) ? Number(cell.it.max) : undefined
                warnAt: cell.it.warnAt !== undefined ? Number(cell.it.warnAt) : Infinity
                tone: view.tone(cell.it.tone || "accent")
                fill: cell.it.fill !== false
              }
            }
          }

          Component {
            id: imageC
            Column {
              spacing: 3 * view.s
              Picture {
                width: parent ? parent.width : 0
                // "height" in px, else from "ratio" (width / height, default 1.5).
                height: Number(cell.it.height) > 0 ? Number(cell.it.height) * view.s
                      : width / Math.max(0.2, Math.min(5, Number(cell.it.ratio) || 1.5))
                s: view.s
                src: String(cell.it.src || "")
                fit: cell.it.fit === "contain" ? "contain" : "cover"
                radius: (cell.it.radius !== undefined ? Number(cell.it.radius) : 8) * view.s
              }
              Label {
                visible: !!cell.it.caption
                s: view.s
                px: 11
                dim: true
                width: parent ? parent.width : 0
                text: String(cell.it.caption || "")
              }
            }
          }

          Component {
            id: iconC
            Label {
              s: view.s
              px: Math.max(8, Math.min(96, Number(cell.it.size) || (cell.hero ? 40 : 22)))
              color: view.tone(cell.it.tone || "accent")
              horizontalAlignment: cell.it.align === "center" ? Text.AlignHCenter : cell.it.align === "right" ? Text.AlignRight : Text.AlignLeft
              // "glyph": the character itself, or "f0493" / "U+F0493".
              text: {
                var g = String(cell.it.glyph || cell.it.value || "")
                var m = /^(?:U\+)?([0-9a-fA-F]{4,6})$/.exec(g)
                return m ? String.fromCodePoint(parseInt(m[1], 16)) : g.slice(0, 4)
              }
            }
          }

          Component {
            id: dividerC
            Item {
              implicitHeight: 1
              Rectangle { width: parent.width; height: 1; color: Util.alpha(Color.popups.text, 0.15) }
            }
          }

          Component {
            id: kvC
            Item {
              implicitHeight: Math.max(kvLabel.implicitHeight, kvValue.implicitHeight)
              Label {
                id: kvLabel
                s: view.s
                px: 13
                dim: true
                visible: text !== ""
                width: parent.width * 0.5
                text: String(cell.it.label || "")
              }
              Label {
                id: kvValue
                s: view.s
                px: 13
                strong: kvLabel.text !== ""
                color: view.tone(cell.it.tone)
                x: kvLabel.text !== "" ? parent.width * 0.5 : 0
                width: kvLabel.text !== "" ? parent.width * 0.5 : parent.width
                horizontalAlignment: kvLabel.text !== "" ? Text.AlignRight : Text.AlignLeft
                text: String(cell.it.value === undefined ? "" : cell.it.value)
              }
            }
          }
        }
      }
    }
  }
}
