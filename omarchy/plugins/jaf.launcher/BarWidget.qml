import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Logos.js" as Logos

// The launcher button (a clone of omarchy.menu's), with a logo per theme.
//
// Left click opens the Omarchy menu, right click a terminal, as before. The
// logo is drawn from Logos.js in the bar's text colour, so it follows every
// palette; a theme with no logo there keeps Omarchy's own glyph.
BarWidget {
  id: root
  moduleName: "jaf.launcher"

  property string themeName: ""
  readonly property var logo: Logos.forTheme(themeName)
  readonly property real logoSize: Math.round(Style.font.body * 1.25)

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // With a logo the label is hidden; a space keeps the button "visible".
    text: root.logo ? " " : ""
    labelVisible: !root.logo
    fontFamily: "omarchy"
    horizontalMargin: 7.5
    fixedWidth: root.logo && !vertical ? root.logoSize + scaledHorizontalMargin * 2 : -1
    fixedHeight: root.logo && vertical ? root.logoSize + scaledVerticalPadding * 2 : -1
    onPressed: function(button) {
      if (!root.bar) return
      if (button === Qt.RightButton) root.bar.run("xdg-terminal-exec")
      else root.bar.run("omarchy-shell shell toggle omarchy.menu '{\"menu\":\"root\"}'")
    }

    Item {
      anchors.centerIn: parent
      width: 24
      height: 24
      scale: root.logoSize / 24
      visible: !!root.logo

      Repeater {
        model: root.logo || []

        Shape {
          anchors.fill: parent
          preferredRendererType: Shape.CurveRenderer

          ShapePath {
            strokeColor: modelData.stroke ? button.foreground : "transparent"
            strokeWidth: modelData.stroke || 0
            fillColor: modelData.fill ? button.foreground : "transparent"
            fillRule: ShapePath.OddEvenFill
            capStyle: ShapePath.FlatCap
            joinStyle: ShapePath.MiterJoin
            PathSvg { path: modelData.d }
          }
        }
      }
    }
  }

  // omarchy-theme-set writes the active slug here on every switch; watched so
  // the logo follows the theme live (same pattern as jaf.ui-font).
  FileView {
    path: Quickshell.env("HOME") + "/.local/state/omarchy/current/theme.name"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.themeName = text().replace(/^\s+|\s+$/g, "")
    onLoadFailed: root.themeName = ""
  }
}
