// Plain-text label in the shell's font: track titles and place names come from
// outside, so nothing here is ever read as markup.
import QtQuick
import qs.Commons

Text {
  property real s: 1
  property real px: 14
  property bool strong: false
  property bool dim: false

  textFormat: Text.PlainText
  color: dim ? Util.alpha(Color.popups.text, 0.6) : Color.popups.text
  font.family: Style.font.family
  font.pixelSize: Math.round(px * s)
  font.weight: strong ? Font.Bold : Font.Normal
  elide: Text.ElideRight
  maximumLineCount: 1
}
