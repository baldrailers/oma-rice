// The frame every widget sits in, in one of three styles (the host sets
// `frame` and `decor` on a widget whose root is a Card):
//
//   theme  framed like the theme's windows: Hyprland's corner rounding, its
//          active-border colours and width, and its shadow (the hard offset
//          one on most themes), read live from Hyprland so a theme switch
//          follows. The default.
//   card   the theme's popup colours, a softer radius and a hairline border.
//   none   no background, border or shadow: the content on the wallpaper.
//
// Children go inside the padding either way.
import QtQuick
import qs.Commons

Item {
  id: card
  default property alias content: inner.data
  property real s: 1
  property string frame: "card"
  // { rounding, border, colors: [color], angle, shadow: { enabled, x, y, color, range } }
  property var decor: null
  readonly property real pad: Math.round(18 * s)
  // The space inside the padding, which is what a widget lays out in.
  readonly property real contentWidth: inner.width
  readonly property real contentHeight: inner.height

  readonly property bool themed: frame === "theme" && decor !== null
  readonly property bool bare: frame === "none"
  readonly property var shadow: themed && decor.shadow && decor.shadow.enabled ? decor.shadow : null
  // Room kept for an offset shadow, so the frame and its shadow both fit.
  readonly property real shadowX: shadow ? Math.max(0, shadow.x) : 0
  readonly property real shadowY: shadow ? Math.max(0, shadow.y) : 0
  readonly property real borderWidth: themed ? Math.max(0, decor.border) : (bare ? 0 : 1)
  readonly property real radius: themed ? Math.max(0, decor.rounding) : Math.min(Style.cornerRadius * 1.6, 22 * s)
  readonly property var borderColors: themed && decor.colors.length > 0 ? decor.colors : [Util.alpha(Color.popups.border, 0.45)]
  // Hyprland's angle: 0 runs left to right, 90 top to bottom.
  readonly property bool verticalBorder: themed && (Math.round(decor.angle) % 180) === 90

  // The shadow: a copy of the frame's shape, offset (sharp, or soft for a glow).
  Rectangle {
    visible: card.shadow !== null
    x: card.shadow ? card.shadow.x : 0
    y: card.shadow ? card.shadow.y : 0
    width: body.width
    height: body.height
    radius: card.radius
    color: card.shadow ? card.shadow.color : "transparent"
    opacity: card.shadow && card.shadow.range > 1 ? 0.5 : 1
  }

  // Border: the frame filled with the border colours, the body inset by its width.
  Rectangle {
    id: body
    width: card.width - card.shadowX
    height: card.height - card.shadowY
    radius: card.radius
    visible: !card.bare
    antialiasing: true
    color: card.borderColors[0]
    gradient: card.borderColors.length > 1 ? borderGradient : null

    Gradient {
      id: borderGradient
      orientation: card.verticalBorder ? Gradient.Vertical : Gradient.Horizontal
      GradientStop { position: 0; color: card.borderColors[0] }
      GradientStop { position: 1; color: card.borderColors[card.borderColors.length - 1] }
    }

    Rectangle {
      anchors.fill: parent
      anchors.margins: card.borderWidth
      radius: Math.max(0, card.radius - card.borderWidth)
      antialiasing: true
      color: card.themed ? Color.popups.background : Util.alpha(Color.popups.background, 0.9)
    }
  }

  Item {
    id: inner
    x: card.pad
    y: card.pad
    width: body.width - 2 * card.pad
    height: body.height - 2 * card.pad
  }
}
