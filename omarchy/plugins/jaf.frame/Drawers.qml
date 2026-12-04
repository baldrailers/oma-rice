import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// The frame's drawers on one screen (after Caelestia): panels that slide out
// of the frame in its colour, joined to it by inward-curving corners, so
// frame and panel read as one shape.
//
//   dashboard  top edge: clock and world clocks, month, media, weather and
//              load. SUPER + ALT + D.
//   session    bottom-right corner: lock, suspend, log out, reboot, shut
//              down. SUPER + CTRL + ESCAPE.
//
// Which edge or corner opens what (by default the top edge's middle opens the
// dashboard and the bottom-right corner the session drawer) is the frame's
// "zones" map; see Service.qml. Either drawer opens in its own place,
// whichever zone calls it.
//
// Hover-opened drawers close once the pointer has left them for a moment.
// Key-opened ones ("pinned") take the keyboard and close on Esc or a click
// outside. Each drawer window is placed by the compositor inside the bar's
// and strips' exclusive zones, so it hangs off whichever of them holds that
// edge -- under a top bar on Nitro, under the top strip on the T14.
Scope {
  id: drawers

  required property var screen
  required property var frame          // the jaf.frame service
  readonly property bool mine: frame.drawerScreen === screen.name
  readonly property color fill: frame.color
  readonly property color ink: Commons.Color.bar.text
  readonly property color dim: Qt.alpha(Commons.Color.bar.text, 0.55)
  readonly property color wash: Qt.alpha(Commons.Color.bar.text, 0.07)
  // Every curve follows the theme's window rounding (Hyprland's
  // decoration:rounding, mirrored in Style.cornerRadius): a square theme gets
  // square drawers and square joins, so nothing is round on a sharp desktop.
  readonly property int round: Math.max(0, Style.cornerRadius)
  // Joined to the frame only while the frame is up; otherwise the drawers
  // are plain rounded panels set a gap in from the edge.
  readonly property bool joined: frame.frameOn && !frame.zenActive(screen)
  readonly property int fillet: joined ? round : 0
  readonly property int gap: joined ? 0 : Math.max(4, Style.gapsOut)
  readonly property int innerRound: Math.round(round * 0.7)

  // ------------------------------------------------------------ hot zones
  // Thin strips along the edges (the middle "span" of each) and small squares
  // in the corners, one per zone that has an action (frame.zoneAction).
  // ExclusionMode.Ignore puts them at the very edge, on top of the frame
  // strip. A zone is left out where it would sit over the bar (it would eat
  // the bar's clicks) and on a side that borders another screen (the pointer
  // crossing over must not open anything).
  function sides(zone) {
    return zone.indexOf("-") === -1 ? [zone] : zone.split("-")
  }
  // Another screen directly beyond this screen's `side`.
  function inner(side) {
    var s = drawers.screen, all = Quickshell.screens, slack = 2
    for (var i = 0; i < all.length; i++) {
      var o = all[i]
      if (o.name === s.name) continue
      var overlapX = o.x < s.x + s.width && o.x + o.width > s.x
      var overlapY = o.y < s.y + s.height && o.y + o.height > s.y
      if (side === "left" && overlapY && Math.abs(o.x + o.width - s.x) <= slack) return true
      if (side === "right" && overlapY && Math.abs(s.x + s.width - o.x) <= slack) return true
      if (side === "top" && overlapX && Math.abs(o.y + o.height - s.y) <= slack) return true
      if (side === "bottom" && overlapX && Math.abs(s.y + s.height - o.y) <= slack) return true
    }
    return false
  }
  function zoneFree(zone) {
    var list = sides(zone)
    var barSide = drawers.frame.barShownOn(drawers.screen) ? drawers.frame.barPosition : ""
    for (var i = 0; i < list.length; i++)
      if (list[i] === barSide || inner(list[i])) return false
    return true
  }

  component Sensor: PanelWindow {
    id: sensor
    property string zone: "top"
    readonly property string action: drawers.frame.zoneAction(zone, drawers.screen)
    // What the drawer checks to stay open while the pointer rests here.
    readonly property string hoverKey: action === "bar-dashboard" ? "dashboard" : (drawers.frame.isDrawer(action) ? action : "zone:" + zone)
    readonly property bool corner: zone.indexOf("-") !== -1
    readonly property bool across: zone === "top" || zone === "bottom"
    readonly property bool upright: zone === "left" || zone === "right"
    readonly property real span: zone === "top" ? drawers.frame.topSpan : drawers.frame.edgeSpan
    screen: drawers.screen
    anchors {
      top: across ? zone === "top" : (upright || zone.indexOf("top") === 0)
      bottom: across ? zone === "bottom" : (upright || zone.indexOf("bottom") === 0)
      left: upright ? zone === "left" : (across || /left$/.test(zone))
      right: upright ? zone === "right" : (across || /right$/.test(zone))
    }
    margins.left: across ? Math.round(drawers.screen.width * (1 - span) / 2) : 0
    margins.right: across ? Math.round(drawers.screen.width * (1 - span) / 2) : 0
    margins.top: upright ? Math.round(drawers.screen.height * (1 - span) / 2) : 0
    margins.bottom: upright ? Math.round(drawers.screen.height * (1 - span) / 2) : 0
    implicitWidth: corner ? drawers.frame.hotCorner : (upright ? 3 : 0)
    implicitHeight: corner ? drawers.frame.hotCorner : (across ? 3 : 0)
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "jaf-frame-sensor"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    HoverHandler {
      onHoveredChanged: {
        // A drawer stays open while the pointer rests on the sensor that
        // opened it: a drawer appearing under a still pointer gets no hover
        // of its own until the pointer moves.
        drawers.frame.sensorHover = hovered ? sensor.hoverKey : (drawers.frame.sensorHover === sensor.hoverKey ? "" : drawers.frame.sensorHover)
        // Once per visit: leave the zone and come back to fire again.
        if (hovered) openTimer.restart()
        else openTimer.stop()
      }
    }
    Timer {
      id: openTimer
      interval: drawers.frame.hoverDelay
      onTriggered: drawers.frame.triggerZone(sensor.zone, drawers.screen.name)
    }
  }

  // Variants, not Repeater: this Scope isn't an Item, so a Repeater would
  // have nowhere to put its delegates.
  Variants {
    model: drawers.frame.zoneIds
    delegate: Component {
      Scope {
        id: zoneScope
        required property var modelData
        LazyLoader {
          active: drawers.frame.zoneAction(zoneScope.modelData, drawers.screen) !== "" && drawers.zoneFree(zoneScope.modelData)
          Sensor { zone: zoneScope.modelData }
        }
      }
    }
  }

  // ------------------------------------------------------------ outline
  // A border round the free area (inside the frame, or the screen's edge in
  // zen) in the theme's accent, that follows an open drawer out: where the
  // drawer meets the edge the border curves out round a fillet, wraps the
  // drawer and curves back, so screen and drawer read as one shape. One SVG
  // path, rebuilt as the drawer slides. Plain drawers get their fillets filled
  // here; the frame-joined ones draw their own.
  // With the frame only: zen keeps a clean screen with no border.
  readonly property bool outlineOn: frame.outline && frame.frameOn && !frame.zenActive(screen)
  readonly property var drawerList: [dash, session, overview, notes, apps]
  readonly property var shown: {
    var best = null
    for (var i = 0; i < drawerList.length; i++) {
      var d = drawerList[i]
      if (d && d.reveal > 0.001 && (!best || d.reveal > best.reveal)) best = d
    }
    return best
  }

  // Where a drawer's visible body is, in the free area's coordinates.
  function bodyRect(d, W, H) {
    var bw = d.bodyWidth, bh = d.plain && d.side && d.tall ? H : d.bodyHeight, x, y
    var rv = Math.max(0, Math.min(1, d.reveal))
    if (d.edge === "top") {
      x = Math.round((screen.width - d.implicitWidth) / 2) + d.f
      return { x: x, y: 0, w: bw, h: bh * rv }
    }
    if (d.edge === "corner")
      return { x: W - bw * rv, y: H - bh, w: bw * rv, h: bh }
    x = d.onLeft ? 0 : d.onRight ? W - bw : (W - bw) / 2
    y = d.onTop ? 0 : d.onBottom ? H - bh : (H - bh) / 2
    if (d.side) {
      if (d.tall) y = 0
      return d.onLeft ? { x: 0, y: y, w: bw * rv, h: bh } : { x: W - bw * rv, y: y, w: bw * rv, h: bh }
    }
    return d.onTop ? { x: x, y: 0, w: bw, h: bh * rv } : { x: x, y: H - bh * rv, w: bw, h: bh * rv }
  }

  // The border path and the fillet wedges, for the free area W x H with
  // corner radius R and half-stroke s, pulled out round each bulge: a list of
  // {b: rect in free-area coordinates, f: fillet radius, fill: draw the
  // fillet wedges here}. One bulge per edge and per corner (the first wins);
  // one touching both ends of a side edge is a full-height column.
  function outlinePaths(W, H, R, s, bulges) {
    var ox = 0, oy = 0, w = W, h = H
    var rad = { tl: R, tr: R, br: R, bl: R }
    var concave = { tl: false, tr: false, br: false, bl: false }
    var cfill = { tl: false, tr: false, br: false, bl: false }
    var corners = {}, sides = {}, rr = round
    var list = bulges || []
    for (var n = 0; n < list.length; n++) {
      var bg = list[n], b = bg ? bg.b : null
      if (!b || !(b.w > 0.5 && b.h > 0.5)) continue
      var T = b.y <= 0.5, B = b.y + b.h >= H - 0.5, L = b.x <= 0.5, Rt = b.x + b.w >= W - 0.5
      if (T && B && (L || Rt)) {
        var f0 = Math.min(bg.f, b.w)
        if (L) { ox = b.w; w = W - b.w; rad.tl = rad.bl = f0; concave.tl = concave.bl = true; cfill.tl = cfill.bl = bg.fill }
        else { w = W - b.w; rad.tr = rad.br = f0; concave.tr = concave.br = true; cfill.tr = cfill.br = bg.fill }
      } else if ((T || B) && (L || Rt)) {
        var ck = T ? (L ? "tl" : "tr") : (L ? "bl" : "br")
        if (!corners[ck]) corners[ck] = bg
      } else if (T || B || L || Rt) {
        var sk = T ? "top" : B ? "bottom" : L ? "left" : "right"
        if (!sides[sk]) sides[sk] = bg
      }
    }
    function P(k, u, v) {
      if (k === "top") return [ox + u, oy + v]
      if (k === "right") return [ox + w - v, oy + u]
      if (k === "bottom") return [ox + w - u, oy + h - v]
      return [ox + v, oy + h - u]
    }
    var cmds = [], wedges = []
    function pt(p) { return p[0].toFixed(2) + " " + p[1].toFixed(2) }
    function L_(k, u, v) { cmds.push((cmds.length ? "L " : "M ") + pt(P(k, u, v))) }
    function A_(k, r, sweep, u, v) { cmds.push("A " + r.toFixed(2) + " " + r.toFixed(2) + " 0 0 " + sweep + " " + pt(P(k, u, v))) }
    // The wedge behind a fillet: from the corner point (cu, cv) where the
    // bulge meets the edge, along the edge to (du, dv), round the fillet to
    // (eu, ev) on the bulge's side.
    function wedge(k, cu, cv, du, dv, eu, ev, f) {
      wedges.push("M " + pt(P(k, cu, cv)) + " L " + pt(P(k, du, dv)) + " A " + f.toFixed(2) + " " + f.toFixed(2) + " 0 0 1 " + pt(P(k, eu, ev)) + " Z")
    }
    var order = [["tl", "top"], ["tr", "right"], ["br", "bottom"], ["bl", "left"]]
    for (var i = 0; i < order.length; i++) {
      var c = order[i][0], k = order[i][1]
      var cg = corners[c]
      if (cg) {
        var cb = cg.b
        var du = (c === "tl" || c === "br") ? cb.w : cb.h
        var dv = (c === "tl" || c === "br") ? cb.h : cb.w
        var f = Math.min(cg.f, du, dv), r = Math.min(rr, du / 2, dv / 2)
        if (f > s) { L_(k, s, dv + f); A_(k, f - s, 1, f, dv + s) } else L_(k, s, dv + s)
        // A convex corner: round with the theme, a sharp point on square ones.
        if (r > 0) { L_(k, du - r, dv + s); A_(k, r + s, 0, du + s, dv - r) } else L_(k, du + s, dv + s)
        if (f > s) { L_(k, du + s, f); A_(k, f - s, 1, du + f, s) } else L_(k, du + s, s)
        if (cg.fill && f > 0) {
          wedge(k, 0, dv, 0, dv + f, f, dv, f)
          wedge(k, du, 0, du, f, du + f, 0, f)
        }
      } else {
        var rc = rad[c]
        if (rc > s) { L_(k, s, rc); A_(k, rc - s, 1, rc, s) } else L_(k, s, s)
        if (concave[c] && cfill[c] && rc > 0) wedge(k, 0, 0, 0, rc, rc, 0, rc)
      }
      var sg = sides[k]
      if (sg) {
        var sb = sg.b, x0, x1, depth
        if (k === "top") { x0 = sb.x - ox; depth = sb.h; x1 = x0 + sb.w }
        else if (k === "bottom") { x0 = w - (sb.x - ox + sb.w); depth = sb.h; x1 = x0 + sb.w }
        else if (k === "right") { x0 = sb.y - oy; depth = sb.w; x1 = x0 + sb.h }
        else { x0 = h - (sb.y - oy + sb.h); depth = sb.w; x1 = x0 + sb.h }
        var sf = Math.min(sg.f, depth), sr = Math.min(rr, depth / 2, (x1 - x0) / 2)
        if (sf > s) { L_(k, x0 - sf, s); A_(k, sf - s, 1, x0 - s, sf) } else L_(k, x0 - s, s)
        if (sr > 0) {
          L_(k, x0 - s, depth - sr); A_(k, sr + s, 0, x0 + sr, depth + s)
          L_(k, x1 - sr, depth + s); A_(k, sr + s, 0, x1 + s, depth - sr)
        } else {
          L_(k, x0 - s, depth + s); L_(k, x1 + s, depth + s)
        }
        if (sf > s) { L_(k, x1 + s, sf); A_(k, sf - s, 1, x1 + sf, s) } else L_(k, x1 + s, s)
        if (sg.fill && sf > 0) {
          wedge(k, x0, 0, x0 - sf, 0, x0, sf, sf)
          wedge(k, x1, 0, x1, sf, x1 + sf, 0, sf)
        }
      }
    }
    cmds.push("Z")
    return { line: cmds.join(" "), wedges: wedges.join(" ") }
  }
  // The joins of drawers that have none of their own (plain ones): the theme's
  // rounding, at least a little so the curve shows on square themes too.
  readonly property int fillet0: round   // square themes get square joins

  PanelWindow {
    id: outlineWindow
    screen: drawers.screen
    visible: drawers.outlineOn
    color: "transparent"
    surfaceFormat.opaque: false
    // Placed by the compositor in the free area, like the drawers.
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    anchors { top: true; bottom: true; left: true; right: true }
    mask: Region {}
    WlrLayershell.namespace: "jaf-frame-outline"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property real s: drawers.frame.outlineWidth / 2
    // What pulls the border out, first come first served per edge and
    // corner: an open drawer, then (in zen) the toast sheet in its corner and
    // jaf.bar's notch on the top edge. Both of those send their rectangles;
    // in zen the free area is the whole screen, so their coordinates carry
    // over. The notch draws its own joins; the sheet's are filled here.
    readonly property bool zen: drawers.frame.zenActive(drawers.screen)
    readonly property var toast: drawers.frame.toastRects[drawers.screen.name] || null
    readonly property var notch: drawers.frame.notchRects[drawers.screen.name] || null
    readonly property var bulges: {
      var out = []
      if (drawers.shown)
        out.push({ b: drawers.bodyRect(drawers.shown, width, height), f: drawers.shown.f > 0 ? drawers.shown.f : drawers.fillet0, fill: drawers.shown.plain })
      if (zen && toast) out.push({ b: toast, f: drawers.fillet0, fill: true })
      if (zen && notch) out.push({ b: notch, f: drawers.fillet0, fill: false })
      return out
    }
    readonly property var paths: drawers.outlinePaths(width, height,
      // In zen the screen's corners take the window rounding, so the outline
      // traces a zen window's rounded corners.
      drawers.frame.frameOn && !zen ? drawers.frame.radius : (zen ? drawers.round : 0), s, bulges)

    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer
      ShapePath {
        strokeWidth: -1
        fillColor: drawers.fill
        PathSvg { path: outlineWindow.paths.wedges }
      }
      // The glow: the same path, wider and fainter, under the border
      // (ShapePaths aren't Items, so no Repeater).
      ShapePath {
        strokeColor: drawers.frame.outlineGlow ? Qt.alpha(Commons.Color.accent, 0.06) : "transparent"
        strokeWidth: drawers.frame.outlineWidth + 16
        fillColor: "transparent"
        joinStyle: drawers.round > 0 ? ShapePath.RoundJoin : ShapePath.MiterJoin
        PathSvg { path: outlineWindow.paths.line }
      }
      ShapePath {
        strokeColor: drawers.frame.outlineGlow ? Qt.alpha(Commons.Color.accent, 0.11) : "transparent"
        strokeWidth: drawers.frame.outlineWidth + 9
        fillColor: "transparent"
        joinStyle: drawers.round > 0 ? ShapePath.RoundJoin : ShapePath.MiterJoin
        PathSvg { path: outlineWindow.paths.line }
      }
      ShapePath {
        strokeColor: drawers.frame.outlineGlow ? Qt.alpha(Commons.Color.accent, 0.2) : "transparent"
        strokeWidth: drawers.frame.outlineWidth + 4
        fillColor: "transparent"
        joinStyle: drawers.round > 0 ? ShapePath.RoundJoin : ShapePath.MiterJoin
        PathSvg { path: outlineWindow.paths.line }
      }
      ShapePath {
        strokeColor: Commons.Color.accent
        strokeWidth: drawers.frame.outlineWidth
        fillColor: "transparent"
        joinStyle: drawers.round > 0 ? ShapePath.RoundJoin : ShapePath.MiterJoin
        PathSvg { path: outlineWindow.paths.line }
      }
    }
  }

  // ------------------------------------------------------------ drawer shell
  // A panel fused to the frame: body plus inward fillets where it leaves the
  // frame, sliding out from it. `edge` is "top" (hangs from the top edge,
  // centred) or "corner" (sits in the bottom-right corner, against both the
  // right and bottom edges).
  component Drawer: PanelWindow {
    id: drawer
    property string name: ""
    // The zone a drawer belongs to (where a key opens it), and the zone it is
    // at now: the edge or corner that opened it, so it comes out right where
    // the pointer is.
    property string home: "top"
    property string at: home
    // A full-height column when it's at a side edge (the notifications).
    property bool tall: false
    property real bodyWidth: 300
    property real bodyHeight: 200
    default property alias content: body.data
    readonly property bool open: drawers.mine && drawers.frame.drawer === name
    readonly property bool pinned: open && drawers.frame.drawerPinned
    onOpenChanged: if (open) at = drawers.frame.drawerZone || home
    // At home with the frame up, the dashboard and the session drawer hang off
    // the frame with fillets ("top", "corner"). Everywhere else a drawer is
    // "plain": flush against the edge or corner it is at, square where it
    // touches the screen and rounded on its free corners.
    readonly property string edge: drawers.joined && at === home && (home === "top" || home === "bottom-right")
      ? (home === "top" ? "top" : "corner") : "plain"
    readonly property bool topEdge: edge === "top"
    readonly property bool plain: edge === "plain"
    readonly property bool onTop: at === "top" || at === "top-left" || at === "top-right"
    readonly property bool onBottom: at === "bottom" || at === "bottom-left" || at === "bottom-right"
    readonly property bool onLeft: at === "left" || at === "top-left" || at === "bottom-left"
    readonly property bool onRight: at === "right" || at === "top-right" || at === "bottom-right"
    readonly property bool side: at === "left" || at === "right"
    readonly property int pad: plain ? 0 : drawers.gap
    readonly property int f: plain ? 0 : drawers.fillet
    // A plain drawer casts a soft shadow, which needs transparent room on its
    // free sides (none on a side touching the screen). The room is outside
    // the input mask, so it never takes a click from the app underneath.
    readonly property int shadowPad: plain ? 22 : 0
    readonly property int padL: onLeft ? 0 : shadowPad
    readonly property int padR: onRight ? 0 : shadowPad
    readonly property int padT: onTop || (side && tall) ? 0 : shadowPad
    readonly property int padB: onBottom || (side && tall) ? 0 : shadowPad
    property real reveal: open ? 1 : 0
    Behavior on reveal { NumberAnimation { duration: Style.duration(drawer.open ? 200 : 140); easing.type: Easing.OutCubic } }

    signal keyPressed(var event)

    screen: drawers.screen
    visible: reveal > 0.001
    // Anchored to one edge only, layer-shell centres the surface along it:
    // "top" sits in the middle of the top edge, "left" halfway down.
    anchors {
      top: topEdge || (plain && (onTop || (side && tall)))
      bottom: edge === "corner" || (plain && (onBottom || (side && tall)))
      left: topEdge || (plain && onLeft)
      right: edge === "corner" || (plain && onRight)
    }
    margins.left: topEdge ? Math.round((drawers.screen.width - implicitWidth) / 2) : 0
    margins.top: topEdge ? drawers.gap : 0
    margins.right: edge === "corner" ? drawers.gap : 0
    margins.bottom: edge === "corner" ? drawers.gap : 0
    implicitWidth: topEdge ? bodyWidth + f * 2 : bodyWidth + f + padL + padR
    // A tall drawer at a side edge takes the screen's height.
    implicitHeight: plain && side && tall ? 0 : (topEdge ? bodyHeight : bodyHeight + f + padT + padB)
    // The input area: the body as it slides, not the shadow round it. The
    // Region follows maskArea, whose own x/y move with the sheet; a Region on
    // bodyBg itself stays where the body was before the sheet slid in (its
    // x/y never change), so the pointer and clicks fell through to the app
    // and a hover-opened drawer closed under the pointer.
    mask: Region { item: maskArea }
    exclusiveZone: 0
    color: "transparent"
    surfaceFormat.opaque: false
    WlrLayershell.namespace: "jaf-frame-drawer"
    // Overlay: above jaf.bar's zen notch, which a top drawer covers.
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: pinned ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Pinned drawers close on a click anywhere else.
    HyprlandFocusGrab {
      windows: [drawer]
      active: drawer.pinned && drawer.visible
      onCleared: drawers.frame.closeDrawer()
    }

    // Hover-opened drawers close a beat after the pointer has left both the
    // drawer and the sensor that opened it.
    HoverHandler {
      id: hover
      onHoveredChanged: if (hovered) closeTimer.stop()
    }
    readonly property bool pointerHere: hover.hovered || drawers.frame.sensorHover === name
    Timer {
      id: closeTimer
      interval: drawers.frame.closeDelay
      onTriggered: if (!drawer.pointerHere && !drawer.pinned && drawer.open) drawers.frame.closeDrawer()
    }
    onPointerHereChanged: if (!pointerHere && open && !pinned) closeTimer.restart()

    Item {
      id: maskArea
      x: sheet.x + bodyBg.x
      y: sheet.y + bodyBg.y
      width: bodyBg.width
      height: bodyBg.height
    }

    Item {
      id: sheet
      width: drawer.width
      height: drawer.height
      // Out of the edge it is attached to: top and bottom (corners too)
      // vertically, the side edges sideways.
      x: drawer.edge === "corner" ? (1 - drawer.reveal) * drawer.width
        : drawer.plain && drawer.side ? (drawer.onLeft ? -1 : 1) * (1 - drawer.reveal) * drawer.width : 0
      y: drawer.topEdge ? -(1 - drawer.reveal) * drawer.height
        : drawer.plain && !drawer.side ? (drawer.onTop ? -1 : 1) * (1 - drawer.reveal) * drawer.height : 0
      focus: drawer.pinned
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) { drawers.frame.closeDrawer(); event.accepted = true; return }
        drawer.keyPressed(event)
      }

      RectangularShadow {
        visible: drawer.plain
        anchors.fill: bodyBg
        radius: drawers.round
        blur: 24
        spread: -2
        offset.y: drawer.onBottom ? -3 : 3
        color: Qt.rgba(0, 0, 0, 0.5)
      }
      // Body: rounded only on the corners away from the frame.
      Rectangle {
        id: bodyBg
        x: drawer.f + drawer.padL
        y: drawer.topEdge ? 0 : drawer.f + drawer.padT
        width: drawer.bodyWidth
        height: drawer.bodyHeight
        radius: drawers.round
        // Square where a plain drawer meets the screen's edge.
        topLeftRadius: drawer.plain && (drawer.onTop || drawer.onLeft) ? 0 : drawers.round
        topRightRadius: drawer.plain && (drawer.onTop || drawer.onRight) ? 0 : drawers.round
        bottomLeftRadius: drawer.plain && (drawer.onBottom || drawer.onLeft) ? 0 : drawers.round
        bottomRightRadius: drawer.plain && (drawer.onBottom || drawer.onRight) ? 0 : drawers.round
        color: drawers.fill
      }
      // Square the corners that touch the frame.
      Rectangle {   // the top edge (top drawer) or the right edge (corner)
        visible: drawers.joined && !drawer.plain
        x: drawer.topEdge ? bodyBg.x : bodyBg.x + bodyBg.width - width
        y: bodyBg.y
        width: drawer.topEdge ? bodyBg.width : Math.max(1, drawers.round + 2)
        height: drawer.topEdge ? Math.max(1, drawers.round + 2) : bodyBg.height
        color: drawers.fill
      }
      Rectangle {   // the bottom edge (corner)
        visible: !drawer.topEdge && !drawer.plain && drawers.joined
        x: bodyBg.x
        y: bodyBg.y + bodyBg.height - height
        width: bodyBg.width
        height: Math.max(1, drawers.round + 2)
        color: drawers.fill
      }
      Fillet {
        visible: !drawer.plain && drawers.fillet > 0
        x: 0
        y: drawer.topEdge ? 0 : parent.height - drawer.f
        fillX: drawer.topEdge ? "right" : "right"
        fillY: drawer.topEdge ? "top" : "bottom"
      }
      Fillet {
        visible: !drawer.plain && drawers.fillet > 0
        x: parent.width - drawer.f
        y: 0
        fillX: drawer.topEdge ? "left" : "right"
        fillY: drawer.topEdge ? "top" : "bottom"
      }

      Item {
        id: body
        x: bodyBg.x
        y: bodyBg.y
        width: drawer.bodyWidth
        height: drawer.bodyHeight
      }
    }
  }

  // Inside corner joining a drawer to the frame: the fillet colour fills a
  // quarter square toward (fillX, fillY), with a quarter circle taken out.
  component Fillet: Shape {
    id: f
    property string fillX: "left"
    property string fillY: "top"
    readonly property int r: drawers.fillet
    visible: r > 0
    width: r
    height: r
    preferredRendererType: Shape.CurveRenderer
    transform: Scale {
      origin.x: f.r / 2
      origin.y: f.r / 2
      xScale: f.fillX === "left" ? 1 : -1
      yScale: f.fillY === "top" ? 1 : -1
    }
    ShapePath {
      strokeWidth: -1
      fillColor: drawers.fill
      startX: 0; startY: 0
      PathLine { x: f.r; y: 0 }
      PathArc { x: 0; y: f.r; radiusX: f.r; radiusY: f.r; direction: PathArc.Counterclockwise }
      PathLine { x: 0; y: 0 }
    }
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: drawers.ink
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  // A pill slider: the fill carries the icon (clickable: the volume's mutes),
  // the reading sits at the far end. Drag or click anywhere else to set it.
  component PillSlider: Item {
    id: pill
    property string glyph: ""
    property real value: 0
    property string readout: ""
    signal moved(real v)
    signal glyphClicked()
    width: parent ? parent.width : 0
    height: 24
    Rectangle {
      id: track
      anchors.fill: parent
      radius: drawers.round > 0 ? height / 2 : 0
      color: drawers.wash
      clip: true
      Rectangle {
        height: parent.height
        width: Math.max(parent.height, parent.width * Math.max(0, Math.min(1, pill.value)))
        radius: parent.radius
        color: Commons.Color.accent
        Behavior on width { enabled: !dragArea.pressed; NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
      }
    }
    Label {
      id: pillGlyph
      x: 8
      anchors.verticalCenter: parent.verticalCenter
      text: pill.glyph
      font.pixelSize: Style.font.icon
      color: Commons.Color.bar.background
    }
    Label {
      anchors.right: parent.right
      anchors.rightMargin: 10
      anchors.verticalCenter: parent.verticalCenter
      text: pill.readout
      font.pixelSize: Style.font.caption
      font.bold: true
      color: pill.value > 0.88 ? Commons.Color.bar.background : drawers.ink
    }
    MouseArea {
      id: dragArea
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      property bool onGlyph: false
      function at(x) { return Math.max(0, Math.min(1, x / width)) }
      onPressed: function(e) {
        onGlyph = e.x < pillGlyph.x + pillGlyph.width + 6
        if (!onGlyph) pill.moved(at(e.x))
      }
      onPositionChanged: function(e) { if (pressed && !onGlyph) pill.moved(at(e.x)) }
      onClicked: if (onGlyph) pill.glyphClicked()
    }
  }

  // A ring gauge: the track, the value arc from twelve o'clock, the reading
  // in the middle. Square caps on square themes.
  component Ring: Item {
    id: ring
    property real frac: 0        // 0..1; below 0: no reading
    property string text: ""
    property color tint: Commons.Color.accent
    property real size: 48
    readonly property real stroke: Math.max(4, size / 10)
    width: size
    height: size
    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer
      ShapePath {
        strokeColor: drawers.wash
        strokeWidth: ring.stroke
        fillColor: "transparent"
        PathAngleArc {
          centerX: ring.size / 2; centerY: ring.size / 2
          radiusX: (ring.size - ring.stroke) / 2; radiusY: radiusX
          startAngle: 0; sweepAngle: 360
        }
      }
      ShapePath {
        strokeColor: ring.tint
        strokeWidth: ring.stroke
        fillColor: "transparent"
        capStyle: drawers.round > 0 ? ShapePath.RoundCap : ShapePath.FlatCap
        PathAngleArc {
          centerX: ring.size / 2; centerY: ring.size / 2
          radiusX: (ring.size - ring.stroke) / 2; radiusY: radiusX
          startAngle: -90
          sweepAngle: 360 * Math.max(0, Math.min(1, ring.frac))
          Behavior on sweepAngle { NumberAnimation { duration: Style.duration(400); easing.type: Easing.OutCubic } }
        }
      }
    }
    Label {
      anchors.centerIn: parent
      text: ring.text
      font.bold: true
      font.pixelSize: Style.font.caption * (ring.size >= 50 ? 1.15 : 1)
    }
  }

  // A thin vertical rule between pods of a strip.
  component Divider: Rectangle {
    width: 1
    height: 56
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    color: drawers.wash
  }

  component Card: Rectangle {
    radius: drawers.innerRound
    color: drawers.wash
  }

  // ------------------------------------------------------------ dashboard
  Drawer {
    id: dash
    name: "dashboard"
    home: "top"
    bodyWidth: Math.min(drawers.frame.dashboardWidth, drawers.screen.width * 0.92)
    bodyHeight: Math.min(drawers.screen.height * 0.86, 512)

    property var now: new Date()

    // ---- controls and network state (read only while the dashboard is open)
    property bool wifiOn: false
    property bool btOn: false
    property bool dndOn: false
    property bool nightOn: false
    property bool awakeOn: false
    property real volume: 0
    property bool muted: false
    property string sink: ""             // the default output's name
    property int brightness: -1          // -1: no backlight
    property string netKind: ""          // wifi, ethernet or ""
    property string netName: ""
    property int netSignal: -1
    property var tsPeers: []             // your own machines: {name, online}
    // Capture: whether Omarchy's screen recorder runs, since when, and the
    // options for the next recording, remembered in
    // ~/.local/state/jaf/capture.json.
    property bool recording: false
    property real recSince: 0
    property bool recFull: false
    property bool recDesktop: false
    property bool recMic: false
    FileView {
      id: captureFile
      path: Quickshell.env("HOME") + "/.local/state/jaf/capture.json"
      printErrors: false
      onLoaded: {
        try {
          var o = JSON.parse(text()) || {}
          dash.recFull = o.fullscreen === true
          dash.recDesktop = o.desktopAudio === true
          dash.recMic = o.microphone === true
        } catch (e) {}
      }
    }
    function saveCapture() {
      Quickshell.execDetached(["bash", "-c", "mkdir -p \"$(dirname \"$1\")\" && printf '%s\\n' \"$2\" > \"$1\"", "--",
        captureFile.path, JSON.stringify({ fullscreen: dash.recFull, desktopAudio: dash.recDesktop, microphone: dash.recMic })])
    }
    property bool tsUp: false
    readonly property int tsOnline: tsPeers.filter(function(p) { return p.online }).length
    // The laptop's own panel is on (not the Nitro with its lid shut).
    readonly property bool panelOn: {
      var list = Hyprland.monitors.values
      for (var i = 0; i < list.length; i++) if (/^eDP/.test(list[i].name)) return true
      return false
    }

    Process {
      id: ctlProc
      command: ["bash", "-c",
        'printf "WIFI %s\n" "$(nmcli -t radio wifi 2>/dev/null)"; ' +
        'printf "BT %s\n" "$(bluetoothctl show 2>/dev/null | awk \'/Powered:/ {print $2; exit}\')"; ' +
        'printf "DND %s\n" "$(omarchy-shell notifications isDnd 2>/dev/null)"; ' +
        'printf "NIGHT %s\n" "$(omarchy toggle nightlight --status 2>/dev/null | jq -r .enabled)"; ' +
        'printf "AWAKE %s\n" "$(omarchy toggle idle status 2>/dev/null | jq -r .enabled)"; ' +
        'printf "VOL %s\n" "$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)"; ' +
        'printf "SINK %s\n" "$(wpctl inspect @DEFAULT_AUDIO_SINK@ 2>/dev/null | sed -n \'s/.*node.description = "\\(.*\\)"/\\1/p\' | head -1)"; ' +
        'printf "BRI %s\n" "$(brightnessctl -m 2>/dev/null | head -1 | cut -d, -f4)"; ' +
        'printf "NET %s\n" "$(nmcli -t -f TYPE,STATE,CONNECTION dev 2>/dev/null | grep -E \'^(wifi|ethernet):connected:\' | head -1)"; ' +
        'printf "SIG %s\n" "$(nmcli -t -f IN-USE,SIGNAL dev wifi list --rescan no 2>/dev/null | grep \'^\*\' | head -1 | cut -d: -f2)"; ' +
        'if omarchy-capture-screenrecording --status >/dev/null 2>&1; then ' +
        'p=$(cat "${XDG_RUNTIME_DIR:-/tmp}/omarchy-screenrecord-pid" 2>/dev/null); ' +
        'printf "REC %s\n" "$(ps -o etimes= -p "${p:-0}" 2>/dev/null | tr -d \' \')"; else echo "REC off"; fi']
      stdout: StdioCollector {
        onStreamFinished: {
          text.split("\n").forEach(function(line) {
            var i = line.indexOf(" "), k = line.slice(0, i), v = line.slice(i + 1).trim()
            if (k === "WIFI") dash.wifiOn = v === "enabled"
            else if (k === "BT") dash.btOn = v === "yes"
            else if (k === "DND") dash.dndOn = v === "on"
            else if (k === "NIGHT") dash.nightOn = v === "true"
            else if (k === "AWAKE") dash.awakeOn = v === "true"
            else if (k === "VOL") {
              var m = /([0-9.]+)/.exec(v)
              if (m) dash.volume = Math.max(0, Math.min(1.5, Number(m[1])))
              dash.muted = v.indexOf("MUTED") !== -1
            } else if (k === "SINK") dash.sink = v.replace(/^.*\b(Controller|Audio)\s+/, "")   // "…HD Audio Controller Headphones" -> "Headphones"
            else if (k === "BRI") dash.brightness = v ? parseInt(v) : -1
            else if (k === "NET") {
              var f = v.split(":")
              dash.netKind = f.length >= 3 ? f[0] : ""
              dash.netName = f.length >= 3 ? f.slice(2).join(":") : ""
            } else if (k === "SIG") dash.netSignal = v ? parseInt(v) : -1
            else if (k === "REC") {
              // The start comes from the recorder's own age on every read, so
              // a recording that stopped and started while the dashboard was
              // closed never keeps the old start.
              dash.recording = v !== "off"
              var secs = parseInt(v)
              if (!dash.recording) dash.recSince = 0
              else if (isFinite(secs)) dash.recSince = Date.now() - secs * 1000
              else if (dash.recSince === 0) dash.recSince = Date.now()
            }
          })
        }
      }
    }
    Process {
      id: tsProc
      command: ["bash", "-c", "tailscale status --json 2>/dev/null | jq -c '.Self.UserID as $me | {up: (.BackendState == \"Running\"), peers: [.Peer[]? | select(.UserID == $me) | {name: .HostName, online: .Online}] | sort_by((if .online then 0 else 1 end), (.name | ascii_downcase))}'"]
      stdout: StdioCollector {
        onStreamFinished: {
          try { var t = JSON.parse(text); dash.tsUp = !!t.up; dash.tsPeers = t.peers || [] } catch (e) { dash.tsUp = false; dash.tsPeers = [] }
        }
      }
    }
    Timer {
      interval: 2000
      running: dash.visible
      repeat: true
      triggeredOnStart: true
      onTriggered: if (!ctlProc.running) ctlProc.running = true
    }
    Timer {
      interval: 10000
      running: dash.visible
      repeat: true
      triggeredOnStart: true
      onTriggered: if (!tsProc.running) tsProc.running = true
    }
    // Switch, show the new state at once, and read the real one back.
    Timer { id: ctlReread; interval: 700; onTriggered: if (!ctlProc.running) ctlProc.running = true }
    function run(cmd) {
      Quickshell.execDetached(["bash", "-c", cmd])
      ctlReread.restart()
    }
    // Capture commands run after the dashboard has closed, so it isn't in
    // the shot (the region picker freezes the screen as it is).
    function capture(cmd) {
      drawers.frame.closeDrawer()
      Quickshell.execDetached(["bash", "-c", "sleep 0.35; " + cmd])
    }
    function startRecording() {
      var flags = (dash.recFull ? " --fullscreen" : "") + (dash.recDesktop ? " --with-desktop-audio" : "") + (dash.recMic ? " --with-microphone-audio" : "")
      dash.capture("omarchy-capture-screenrecording" + flags)
    }
    function stopRecording() {
      dash.recording = false
      dash.recSince = 0
      run("omarchy-capture-screenrecording --stop-recording")
    }
    function elapsed() {
      if (!dash.recording || dash.recSince <= 0) return "0:00"
      var t = Math.max(0, Math.floor((dash.now.getTime() - dash.recSince) / 1000))
      var h = Math.floor(t / 3600), m = Math.floor(t % 3600 / 60), sec = t % 60
      return (h > 0 ? h + ":" + (m < 10 ? "0" : "") : "") + m + ":" + (sec < 10 ? "0" : "") + sec
    }
    function toggle(key) {
      if (key === "wifi") { dash.wifiOn = !dash.wifiOn; run("nmcli radio wifi " + (dash.wifiOn ? "on" : "off")) }
      else if (key === "bt") { dash.btOn = !dash.btOn; run("bluetoothctl power " + (dash.btOn ? "on" : "off")) }
      else if (key === "dnd") { dash.dndOn = !dash.dndOn; run("omarchy-shell notifications toggleDnd") }
      else if (key === "night") { dash.nightOn = !dash.nightOn; run("omarchy toggle nightlight") }
      else if (key === "awake") { dash.awakeOn = !dash.awakeOn; run("omarchy toggle idle toggle") }
    }
    Timer {
      interval: 1000
      running: dash.visible
      repeat: true
      triggeredOnStart: true
      onTriggered: dash.now = new Date()
    }

    Row {
      id: topRow
      x: 14
      y: 10
      width: parent.width - 28
      height: 214
      spacing: 10
      readonly property real cardWidth: (width - spacing * 3) / 4

      // Clock, then the other cities: day or night there, time, offset.
      Card {
        id: clockCard
        width: parent.cardWidth
        height: parent.height
        readonly property int localOffset: -dash.now.getTimezoneOffset()
        readonly property var cities: drawers.frame.worldClocks.filter(function(c) {
          var off = drawers.frame.zoneOffsets[String(c.zone || "")]
          return off !== undefined && off !== localOffset
        }).slice(0, 4)
        Column {
          anchors.fill: parent
          anchors.margins: 12
          spacing: 2
          Label {
            text: Qt.formatTime(dash.now, "HH:mm")
            font.pixelSize: Style.font.display * 1.6
            font.bold: true
          }
          Label {
            text: Qt.formatDate(dash.now, "dddd, d MMMM")
            color: drawers.dim
          }
          Item { width: 1; height: 10 }
          Repeater {
            model: clockCard.cities
            Item {
              id: city
              required property var modelData
              readonly property int diff: (drawers.frame.zoneOffsets[String(modelData.zone)] || 0) - (-dash.now.getTimezoneOffset())
              readonly property date there: new Date(dash.now.getTime() + diff * 60000)
              readonly property bool night: there.getHours() < 6 || there.getHours() >= 18
              readonly property string dayShift: there.getDate() === dash.now.getDate() ? ""
                : (there.getTime() > dash.now.getTime() ? "+1" : "−1")
              width: parent.width
              height: 22
              Label {
                id: cityGlyph
                anchors.verticalCenter: parent.verticalCenter
                width: 18
                text: city.night ? "󰖔" : "󰖙"
                color: city.night ? drawers.dim : Commons.Color.accent
              }
              Label {
                anchors.left: cityGlyph.right
                anchors.leftMargin: 4
                anchors.right: cityTime.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: String(city.modelData.name || city.modelData.label || "").split(",")[0]
              }
              Label {
                id: cityTime
                anchors.right: cityOff.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                font.bold: true
                text: Qt.formatTime(city.there, "HH:mm")
              }
              Label {
                id: cityOff
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 40
                horizontalAlignment: Text.AlignRight
                color: drawers.dim
                font.pixelSize: Style.font.caption
                text: (city.diff > 0 ? "+" : "−") + (Math.abs(city.diff) / 60) + "h" + (city.dayShift ? " " + city.dayShift : "")
              }
            }
          }
        }
      }

      // Month
      Card {
        id: month
        width: parent.cardWidth
        height: parent.height
        readonly property int year: dash.now.getFullYear()
        readonly property int monthIndex: dash.now.getMonth()
        readonly property int today: dash.now.getDate()
        readonly property int days: new Date(year, monthIndex + 1, 0).getDate()
        // Monday first.
        readonly property int lead: (new Date(year, monthIndex, 1).getDay() + 6) % 7
        Column {
          anchors.fill: parent
          anchors.margins: 12
          spacing: 6
          Label { text: Qt.formatDate(dash.now, "MMMM yyyy").toUpperCase(); color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true }
          Grid {
            columns: 7
            columnSpacing: 2
            rowSpacing: 2
            readonly property real cell: (parent.width - 12) / 7
            Repeater {
              model: ["M", "T", "W", "T", "F", "S", "S"]
              Label { required property string modelData; text: modelData; width: parent.cell; horizontalAlignment: Text.AlignHCenter; color: drawers.dim; font.pixelSize: Style.font.caption }
            }
            Repeater {
              model: month.lead + month.days
              Rectangle {
                required property int index
                readonly property int day: index - month.lead + 1
                width: parent.cell
                height: parent.cell * 0.78
                radius: Math.min(5, drawers.innerRound)
                color: day === month.today ? Commons.Color.accent : "transparent"
                Label {
                  anchors.centerIn: parent
                  visible: parent.day >= 1
                  text: parent.day
                  font.pixelSize: Style.font.caption
                  font.bold: parent.day === month.today
                  color: parent.day === month.today ? Commons.Color.bar.background : drawers.ink
                }
              }
            }
          }
        }
      }

      // Now playing: art, title, artist, source; progress with times; controls.
      Card {
        id: media
        width: parent.cardWidth
        height: parent.height
        readonly property var player: {
          var list = Mpris.players.values
          for (var i = 0; i < list.length; i++) if (list[i].isPlaying) return list[i]
          return list.length ? list[0] : null
        }
        readonly property bool hasLength: player !== null && player.lengthSupported && player.length > 0
        function clock(sec) {
          sec = Math.max(0, Math.floor(sec || 0))
          var m = Math.floor(sec / 60), s = sec % 60
          return m + ":" + (s < 10 ? "0" : "") + s
        }
        Timer {
          interval: 1000
          running: dash.visible && media.player !== null && media.player.isPlaying
          repeat: true
          onTriggered: if (media.player) media.player.positionChanged()
        }

        Column {
          visible: media.player === null
          anchors.centerIn: parent
          spacing: 6
          Label { anchors.horizontalCenter: parent.horizontalCenter; text: "󰝚"; font.pixelSize: Style.font.display * 1.4; color: drawers.dim }
          Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Nothing playing"; color: drawers.dim }
        }

        Column {
          visible: media.player !== null
          anchors.fill: parent
          anchors.margins: 12
          spacing: 8
          Label { text: "NOW PLAYING"; color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true }
          Row {
            width: parent.width
            spacing: 10
            Rectangle {
              id: art
              width: 64; height: 64
              radius: drawers.innerRound
              color: drawers.wash
              clip: true
              Label {
                anchors.centerIn: parent
                visible: cover.status !== Image.Ready
                text: "󰝚"
                font.pixelSize: Style.font.display
                color: drawers.dim
              }
              Image {
                id: cover
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                source: media.player && media.player.trackArtUrl ? media.player.trackArtUrl : ""
              }
            }
            Column {
              width: parent.width - art.width - 10
              anchors.verticalCenter: art.verticalCenter
              spacing: 2
              Label {
                width: parent.width
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.bold: true
                // A source with no track info (a browser tab, often) says so
                // rather than repeating its own name.
                text: !media.player ? "" : (media.player.trackTitle || ("Playing in " + (media.player.identity || "an app")))
              }
              Label {
                visible: text !== ""
                width: parent.width
                elide: Text.ElideRight
                color: drawers.dim
                text: media.player ? (media.player.trackArtist || "") : ""
              }
              Label {
                visible: media.player !== null && !!media.player.trackTitle
                width: parent.width
                elide: Text.ElideRight
                color: drawers.dim
                font.pixelSize: Style.font.caption
                text: media.player ? String(media.player.identity || "").toUpperCase() : ""
              }
            }
          }
          Column {
            visible: media.hasLength
            width: parent.width
            spacing: 3
            Rectangle {
              width: parent.width
              height: 4
              radius: drawers.round > 0 ? 2 : 0
              color: drawers.wash
              Rectangle {
                height: parent.height
                radius: parent.radius
                color: Commons.Color.accent
                width: media.hasLength ? parent.width * Math.min(1, media.player.position / media.player.length) : 0
              }
            }
            Item {
              width: parent.width
              height: posLabel.implicitHeight
              Label { id: posLabel; text: media.hasLength ? media.clock(media.player.position) : ""; color: drawers.dim; font.pixelSize: Style.font.caption }
              Label { anchors.right: parent.right; text: media.hasLength ? media.clock(media.player.length) : ""; color: drawers.dim; font.pixelSize: Style.font.caption }
            }
          }
          Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 18
            Repeater {
              model: [
                { glyph: "󰒮", act: "prev" },
                { glyph: media.player && media.player.isPlaying ? "󰏤" : "󰐊", act: "toggle" },
                { glyph: "󰒭", act: "next" }
              ]
              Rectangle {
                required property var modelData
                readonly property bool main: modelData.act === "toggle"
                width: main ? 34 : 24
                height: width
                radius: drawers.round > 0 ? width / 2 : 0
                anchors.verticalCenter: parent.verticalCenter
                color: main ? Commons.Color.accent : "transparent"
                Label {
                  anchors.centerIn: parent
                  text: parent.modelData.glyph
                  font.pixelSize: Style.font.icon * (parent.main ? 1.2 : 1.3)
                  color: parent.main ? Commons.Color.bar.background : drawers.ink
                }
                MouseArea {
                  anchors.fill: parent
                  anchors.margins: -4
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    var p = media.player
                    if (!p) return
                    var a = parent.modelData.act
                    if (a === "prev" && p.canGoPrevious) p.previous()
                    else if (a === "next" && p.canGoNext) p.next()
                    else if (a === "toggle" && p.canTogglePlaying) p.togglePlaying()
                  }
                }
              }
            }
          }
        }
      }

      // Weather: now (glyph, temperature, condition, feels/humidity/wind),
      // then three days.
      Card {
        id: wx
        width: parent.cardWidth
        height: parent.height
        readonly property var w: drawers.frame.weatherData
        readonly property bool night: dash.now.getHours() < 6 || dash.now.getHours() >= 18
        Label {
          visible: wx.w === null
          anchors.centerIn: parent
          text: "Fetching weather…"
          color: drawers.dim
        }
        Column {
          visible: wx.w !== null
          anchors.fill: parent
          anchors.margins: 12
          spacing: 4
          Label {
            width: parent.width
            elide: Text.ElideRight
            text: wx.w ? String(wx.w.place).toUpperCase() : ""
            color: drawers.dim
            font.pixelSize: Style.font.caption
            font.bold: true
          }
          Row {
            spacing: 8
            Label {
              anchors.verticalCenter: parent.verticalCenter
              text: wx.w ? drawers.frame.weatherGlyph(wx.w.code, wx.night) : ""
              font.pixelSize: Style.font.display * 1.3
              color: Commons.Color.accent
            }
            Label {
              anchors.verticalCenter: parent.verticalCenter
              text: wx.w ? wx.w.temp + "°" : ""
              font.pixelSize: Style.font.display * 1.4
              font.bold: true
            }
          }
          Label {
            width: parent.width
            elide: Text.ElideRight
            text: wx.w ? wx.w.desc : ""
          }
          Label {
            width: parent.width
            elide: Text.ElideRight
            color: drawers.dim
            font.pixelSize: Style.font.caption
            text: wx.w ? "Feels " + wx.w.feels + "°  ·  " + wx.w.hum + "%  ·  " + wx.w.wind + " km/h" : ""
          }
          Item { width: 1; height: 4 }
          Row {
            width: parent.width
            Repeater {
              model: wx.w ? wx.w.days.slice(0, 3) : []
              Column {
                required property var modelData
                required property int index
                width: parent.width / 3
                spacing: 1
                Label {
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: index === 0 ? "Today" : Qt.formatDate(new Date(modelData.date + "T12:00:00"), "ddd")
                  color: drawers.dim
                  font.pixelSize: Style.font.caption
                }
                Label {
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: drawers.frame.weatherGlyph(modelData.code, false)
                  font.pixelSize: Style.font.icon * 1.2
                }
                Label {
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: modelData.max + "° " + modelData.min + "°"
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }
                Label {
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: "󰖌 " + modelData.rain + "%"
                  color: drawers.dim
                  font.pixelSize: Style.font.caption
                }
              }
            }
          }
        }
      }
    }

    // Controls: quick toggles and sliders, then the network and Tailscale.
    Row {
      id: ctlRow
      x: 14
      y: topRow.y + topRow.height + 10
      width: parent.width - 28
      height: 150
      spacing: 10

      // Quick settings: round toggles, then pill sliders for volume and
      // brightness (the icon rides in the fill; the volume icon mutes).
      Card {
        width: (parent.width - parent.spacing * 2) * 0.46
        height: parent.height
        Column {
          x: 12; y: 10
          width: parent.width - 24
          spacing: 8
          Item {
            width: parent.width
            height: qsTitle.implicitHeight
            Label { id: qsTitle; text: "QUICK SETTINGS"; color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true }
            Label {
              anchors.right: parent.right
              anchors.baseline: qsTitle.baseline
              width: parent.width - qsTitle.width - 12
              horizontalAlignment: Text.AlignRight
              elide: Text.ElideLeft
              visible: dash.sink !== ""
              text: "󰓃  " + dash.sink
              color: drawers.dim
              font.pixelSize: Style.font.caption
            }
          }
          Row {
            id: toggles
            width: parent.width
            readonly property real cellW: width / 5
            Repeater {
              model: [
                { key: "wifi", on: dash.wifiOn, glyph: dash.wifiOn ? "󰖩" : "󰖪", label: "Wi-Fi" },
                { key: "bt", on: dash.btOn, glyph: dash.btOn ? "󰂯" : "󰂲", label: "Bluetooth" },
                { key: "dnd", on: dash.dndOn, glyph: dash.dndOn ? "󰂛" : "󰂚", label: "Silence" },
                { key: "night", on: dash.nightOn, glyph: "󰖔", label: "Night light" },
                { key: "awake", on: dash.awakeOn, glyph: "󰅶", label: "Awake" }
              ]
              Item {
                id: tog
                required property var modelData
                width: toggles.cellW
                height: 58
                Rectangle {
                  id: dot
                  anchors.horizontalCenter: parent.horizontalCenter
                  width: 38; height: 38
                  radius: drawers.round > 0 ? 19 : 0
                  color: tog.modelData.on ? Commons.Color.accent : (togMouse.containsMouse ? Qt.alpha(drawers.ink, 0.12) : "transparent")
                  border.width: tog.modelData.on ? 0 : 1.5
                  border.color: Qt.alpha(drawers.ink, 0.25)
                  scale: togMouse.pressed ? 0.92 : 1
                  Behavior on color { ColorAnimation { duration: Style.duration(140) } }
                  Behavior on scale { NumberAnimation { duration: Style.duration(90) } }
                  Label {
                    anchors.centerIn: parent
                    text: tog.modelData.glyph
                    font.pixelSize: Style.font.icon * 1.15
                    color: tog.modelData.on ? Commons.Color.bar.background : drawers.ink
                  }
                }
                Label {
                  anchors.top: dot.bottom
                  anchors.topMargin: 4
                  anchors.horizontalCenter: parent.horizontalCenter
                  width: parent.width
                  horizontalAlignment: Text.AlignHCenter
                  elide: Text.ElideRight
                  text: tog.modelData.label
                  font.pixelSize: Style.font.caption
                  font.bold: tog.modelData.on
                  color: tog.modelData.on ? drawers.ink : drawers.dim
                }
                MouseArea {
                  id: togMouse
                  anchors.fill: dot
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: dash.toggle(tog.modelData.key)
                }
              }
            }
          }
          PillSlider {
            glyph: dash.muted || dash.volume <= 0 ? "󰝟" : (dash.volume < 0.34 ? "󰕿" : (dash.volume < 0.67 ? "󰖀" : "󰕾"))
            value: dash.muted ? 0 : Math.min(1, dash.volume)
            readout: dash.muted ? "Muted" : Math.round(dash.volume * 100) + "%"
            onGlyphClicked: { dash.muted = !dash.muted; dash.run("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle") }
            onMoved: function(v) { dash.volume = v; dash.muted = false; volSet.pending = v; volSet.restart() }
          }
          PillSlider {
            visible: dash.brightness >= 0 && dash.panelOn
            glyph: dash.brightness < 34 ? "󰃞" : (dash.brightness < 67 ? "󰃟" : "󰃠")
            value: Math.max(0, dash.brightness) / 100
            readout: dash.brightness + "%"
            onMoved: function(v) { dash.brightness = Math.max(1, Math.round(v * 100)); briSet.restart() }
          }
          Timer { id: volSet; property real pending: 0; interval: 60; onTriggered: dash.run("wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume @DEFAULT_AUDIO_SINK@ " + pending.toFixed(2)) }
          Timer { id: briSet; interval: 60; onTriggered: dash.run("brightnessctl -q set " + dash.brightness + "%") }
        }
      }

      Card {
        width: (parent.width - parent.spacing * 2) * 0.24
        height: parent.height
        clip: true
        Column {
          x: 12; y: 10
          width: parent.width - 24
          spacing: 8
          Label { text: "NETWORK"; color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true }
          Row {
            spacing: 8
            Label {
              text: dash.netKind === "ethernet" ? "󰈀" : (dash.netKind === "wifi" ? "󰖩" : "󰖪")
              font.pixelSize: Style.font.icon * 1.2
              anchors.verticalCenter: parent.verticalCenter
            }
            Label {
              anchors.verticalCenter: parent.verticalCenter
              font.bold: true
              text: dash.netKind === "" ? "Offline"
                : (dash.netKind === "ethernet" ? "Ethernet" : dash.netName) + (dash.netKind === "wifi" && dash.netSignal >= 0 ? "  ·  " + dash.netSignal + "%" : "")
            }
          }
          Label {
            text: "TAILSCALE  ·  " + (dash.tsUp ? dash.tsOnline + " of " + dash.tsPeers.length + " online" : "off")
            color: drawers.dim
            font.pixelSize: Style.font.caption
            font.bold: true
          }
          Label {
            visible: dash.tsUp && dash.tsOnline === dash.tsPeers.length
            text: "All your machines are online"
            color: drawers.dim
          }
          // Only the ones that are down: the online ones are the usual state.
          Flow {
            width: parent.width
            spacing: 4
            Repeater {
              model: dash.tsUp ? dash.tsPeers.filter(function(p) { return !p.online }) : []
              Rectangle {
                required property var modelData
                width: chip.implicitWidth + 12
                height: chip.implicitHeight + 4
                radius: drawers.innerRound
                color: modelData.online ? Qt.alpha(Commons.Color.accent, 0.22) : drawers.wash
                Label {
                  id: chip
                  anchors.centerIn: parent
                  text: modelData.name
                  font.pixelSize: Style.font.caption
                  color: modelData.online ? drawers.ink : drawers.dim
                }
              }
            }
          }
        }
      }

      // Capture: round screenshot buttons, then the recorder: a pill record
      // button (red, with the time, while it runs) and round option toggles.
      Card {
        width: (parent.width - parent.spacing * 2) * 0.30
        height: parent.height
        Column {
          x: 12; y: 10
          width: parent.width - 24
          spacing: 8
          Item {
            width: parent.width
            height: capTitle.implicitHeight
            Label { id: capTitle; text: "CAPTURE"; color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true }
            Row {
              anchors.right: parent.right
              anchors.verticalCenter: capTitle.verticalCenter
              spacing: 5
              Rectangle {
                visible: dash.recording
                width: 8; height: 8; radius: drawers.round > 0 ? 4 : 0
                anchors.verticalCenter: parent.verticalCenter
                color: Commons.Color.urgent
                SequentialAnimation on opacity {
                  running: dash.recording && dash.visible
                  loops: Animation.Infinite
                  NumberAnimation { to: 0.25; duration: 600 }
                  NumberAnimation { to: 1; duration: 600 }
                }
              }
              Label {
                text: dash.recording ? "REC " + dash.elapsed() : "Recordings 󰁔"
                color: dash.recording ? Commons.Color.urgent : (folderMouse.containsMouse ? drawers.ink : drawers.dim)
                font.pixelSize: Style.font.caption
                font.bold: dash.recording
                MouseArea {
                  id: folderMouse
                  anchors.fill: parent
                  anchors.margins: -4
                  enabled: !dash.recording
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: dash.capture('xdg-open "${OMARCHY_SCREENRECORD_DIR:-${XDG_VIDEOS_DIR:-$HOME/Videos}}"')
                }
              }
            }
          }
          Row {
            id: shots
            width: parent.width
            readonly property real cellW: width / 5
            Repeater {
              model: [
                { glyph: "󰩭", label: "Region", cmd: "omarchy-capture-screenshot smart" },
                { glyph: "󰖯", label: "Window", cmd: "omarchy-capture-screenshot windows" },
                { glyph: "󰍹", label: "Screen", cmd: "omarchy-capture-screenshot fullscreen" },
                { glyph: "󰊄", label: "Text", cmd: "omarchy-capture-text" },
                { glyph: "󰈊", label: "Colour", cmd: "pkill hyprpicker || hyprpicker -a" }
              ]
              Item {
                id: shot
                required property var modelData
                width: shots.cellW
                height: 54
                Rectangle {
                  id: shotDot
                  anchors.horizontalCenter: parent.horizontalCenter
                  width: 34; height: 34
                  radius: drawers.round > 0 ? 17 : 0
                  color: shotMouse.containsMouse ? Commons.Color.accent : "transparent"
                  border.width: shotMouse.containsMouse ? 0 : 1.5
                  border.color: Qt.alpha(drawers.ink, 0.25)
                  scale: shotMouse.pressed ? 0.92 : 1
                  Behavior on color { ColorAnimation { duration: Style.duration(120) } }
                  Behavior on scale { NumberAnimation { duration: Style.duration(90) } }
                  Label {
                    anchors.centerIn: parent
                    text: shot.modelData.glyph
                    font.pixelSize: Style.font.icon
                    color: shotMouse.containsMouse ? Commons.Color.bar.background : drawers.ink
                  }
                }
                Label {
                  anchors.top: shotDot.bottom
                  anchors.topMargin: 4
                  anchors.horizontalCenter: parent.horizontalCenter
                  width: parent.width
                  horizontalAlignment: Text.AlignHCenter
                  elide: Text.ElideRight
                  text: shot.modelData.label
                  font.pixelSize: Style.font.caption
                  color: shotMouse.containsMouse ? drawers.ink : drawers.dim
                }
                MouseArea {
                  id: shotMouse
                  anchors.fill: shotDot
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: dash.capture(shot.modelData.cmd)
                }
              }
            }
          }
          Row {
            width: parent.width
            spacing: 6
            Rectangle {
              id: recPill
              width: parent.width - 3 * (28 + 6)
              height: 28
              radius: drawers.round > 0 ? height / 2 : 0
              color: dash.recording ? Commons.Color.urgent : (recMouse.containsMouse ? Qt.alpha(Commons.Color.accent, 0.85) : Commons.Color.accent)
              scale: recMouse.pressed ? 0.97 : 1
              Behavior on color { ColorAnimation { duration: Style.duration(140) } }
              Behavior on scale { NumberAnimation { duration: Style.duration(90) } }
              Row {
                anchors.centerIn: parent
                spacing: 7
                Label {
                  anchors.verticalCenter: parent.verticalCenter
                  text: dash.recording ? "󰓛" : "󰑊"
                  color: Commons.Color.bar.background
                  font.pixelSize: Style.font.icon
                }
                Label {
                  anchors.verticalCenter: parent.verticalCenter
                  text: dash.recording ? "Stop  " + dash.elapsed() : (dash.recFull ? "Record screen" : "Record region")
                  color: Commons.Color.bar.background
                  font.bold: true
                  font.pixelSize: Style.font.bodySmall
                }
              }
              MouseArea {
                id: recMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: dash.recording ? dash.stopRecording() : dash.startRecording()
              }
            }
            Repeater {
              model: [
                { key: "full", glyph: "󰊓", on: dash.recFull, tip: "Full screen" },
                { key: "desktop", glyph: dash.recDesktop ? "󰕾" : "󰖁", on: dash.recDesktop, tip: "Desktop audio" },
                { key: "mic", glyph: dash.recMic ? "󰍬" : "󰍭", on: dash.recMic, tip: "Microphone" }
              ]
              Rectangle {
                id: opt
                required property var modelData
                width: 28; height: 28
                radius: drawers.round > 0 ? 14 : 0
                opacity: dash.recording ? 0.4 : 1
                color: modelData.on ? Qt.alpha(Commons.Color.accent, 0.25) : (optMouse.containsMouse ? Qt.alpha(drawers.ink, 0.12) : "transparent")
                border.width: 1.5
                border.color: modelData.on ? Commons.Color.accent : Qt.alpha(drawers.ink, 0.25)
                Label {
                  anchors.centerIn: parent
                  text: opt.modelData.glyph
                  font.pixelSize: Style.font.icon * 0.9
                  color: opt.modelData.on ? Commons.Color.accent : drawers.dim
                }
                MouseArea {
                  id: optMouse
                  anchors.fill: parent
                  enabled: !dash.recording
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (opt.modelData.key === "full") dash.recFull = !dash.recFull
                    else if (opt.modelData.key === "desktop") dash.recDesktop = !dash.recDesktop
                    else dash.recMic = !dash.recMic
                    dash.saveCapture()
                  }
                }
              }
            }
          }
          // What the option toggles do, said in words under them.
          Label {
            width: parent.width
            elide: Text.ElideRight
            color: drawers.dim
            font.pixelSize: Style.font.caption
            text: (dash.recFull ? "Full screen" : "Pick a region") + "  ·  "
              + (dash.recDesktop && dash.recMic ? "desktop + mic audio" : dash.recDesktop ? "desktop audio" : dash.recMic ? "mic audio" : "no audio")
          }
        }
      }
    }

    // System: one compact strip. CPU (ring, clock and temperature, the last
    // minute as a sparkline), then rings for memory, GPU, disk and battery,
    // then the network rates and uptime/load.
    Card {
      id: sys
      x: 14
      y: ctlRow.y + ctlRow.height + 10
      width: parent.width - 28
      height: parent.height - y - 14
      readonly property var fr: drawers.frame
      readonly property real podW: (width - 24 - cpuPod.width - netPod.width - upPod.width - 6 * 13) / 4
      function hot(frac) { return frac >= 0.85 ? Commons.Color.urgent : Commons.Color.accent }

      Row {
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        // CPU
        Item {
          id: cpuPod
          width: Math.max(220, sys.width * 0.28)
          height: sys.height - 20
          Ring {
            id: cpuRing
            size: 52
            anchors.verticalCenter: parent.verticalCenter
            frac: sys.fr.cpu / 100
            tint: sys.hot(sys.fr.cpu / 100)
            text: sys.fr.cpu + "%"
          }
          Column {
            anchors.left: cpuRing.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Label { text: "CPU"; color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true }
            Label {
              text: (sys.fr.cpuMhz > 0 ? (sys.fr.cpuMhz / 1000).toFixed(2) + " GHz" : "—")
                    + (sys.fr.cpuTemp > 0 ? "  ·  " + sys.fr.cpuTemp + "°" : "")
              font.bold: true
              font.pixelSize: Style.font.bodySmall
            }
            Shape {
              id: spark
              width: parent.width
              height: 22
              preferredRendererType: Shape.CurveRenderer
              readonly property var hist: sys.fr.cpuHistory
              // Scaled to the minute's own peak (at least 25%), so a quiet
              // machine still shows its shape rather than a flat line.
              readonly property real peak: Math.max(25, hist.reduce(function(m, v) { return Math.max(m, v) }, 0))
              function pts(closed) {
                var h = spark.hist, n = 60, out = []
                for (var i = 0; i < h.length; i++)
                  out.push(Qt.point(spark.width * (n - h.length + i) / (n - 1), spark.height * (1 - Math.min(1, h[i] / spark.peak))))
                if (closed && out.length) {
                  out.push(Qt.point(out[out.length - 1].x, spark.height))
                  out.push(Qt.point(out[0].x, spark.height))
                }
                return out
              }
              ShapePath {
                strokeWidth: 1
                strokeColor: drawers.wash
                fillColor: "transparent"
                PathPolyline { path: [Qt.point(0, spark.height - 0.5), Qt.point(spark.width, spark.height - 0.5)] }
              }
              ShapePath {
                strokeWidth: -1
                fillColor: Qt.alpha(Commons.Color.accent, 0.18)
                PathPolyline { path: spark.pts(true) }
              }
              ShapePath {
                strokeWidth: 1.5
                strokeColor: Commons.Color.accent
                fillColor: "transparent"
                joinStyle: ShapePath.RoundJoin
                PathPolyline { path: spark.pts(false) }
              }
            }
          }
        }

        Divider {}

        Repeater {
          model: [
            { label: "MEMORY", frac: sys.fr.memTotal > 0 ? sys.fr.memUsed / sys.fr.memTotal : 0,
              sub: sys.fr.memUsed.toFixed(1) + " / " + sys.fr.memTotal.toFixed(0) + " GiB", tint: "" },
            { label: "GPU", frac: sys.fr.gpu >= 0 ? sys.fr.gpu / 100 : -1,
              sub: sys.fr.gpuTemp > 0 ? sys.fr.gpuTemp + "°" : "—", tint: "" },
            { label: "DISK", frac: sys.fr.diskSize > 0 ? sys.fr.diskUsed / sys.fr.diskSize : 0,
              sub: sys.fr.diskUsed.toFixed(0) + " / " + sys.fr.diskSize.toFixed(0) + " GB", tint: "" },
            { label: "BATTERY", frac: sys.fr.batPct >= 0 ? sys.fr.batPct / 100 : -1,
              sub: sys.fr.batPct < 0 ? "mains"
                : (sys.fr.batStatus === "Charging" ? "charging" : (sys.fr.batWatts > 0.05 ? sys.fr.batWatts.toFixed(1) + " W" : sys.fr.batStatus.toLowerCase())),
              tint: sys.fr.batPct >= 0 && sys.fr.batPct < 20 && sys.fr.batStatus === "Discharging" ? "low" : "battery" }
          ]
          Item {
            id: pod
            required property var modelData
            width: sys.podW
            height: sys.height - 20
            Column {
              anchors.centerIn: parent
              spacing: 3
              Ring {
                anchors.horizontalCenter: parent.horizontalCenter
                size: 46
                frac: pod.modelData.frac
                tint: pod.modelData.tint === "low" ? Commons.Color.urgent
                  : pod.modelData.tint === "battery" ? Commons.Color.accent : sys.hot(pod.modelData.frac)
                text: pod.modelData.frac < 0 ? "—"
                  : Math.round(pod.modelData.frac * 100) + "%" + (pod.modelData.label === "BATTERY" && sys.fr.batStatus === "Charging" ? "+" : "")
              }
              Label { anchors.horizontalCenter: parent.horizontalCenter; text: pod.modelData.label; color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true }
              Label {
                anchors.horizontalCenter: parent.horizontalCenter
                width: pod.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: pod.modelData.sub
                font.pixelSize: Style.font.caption
              }
            }
          }
        }

        Divider {}

        // Network
        Column {
          id: netPod
          width: 116
          anchors.verticalCenter: parent.verticalCenter
          spacing: 4
          Label { text: "NETWORK"; color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true }
          Row {
            spacing: 6
            Label { text: "󰁅"; color: Commons.Color.accent }
            Label { text: sys.fr.rate(sys.fr.netRx); font.bold: true; font.pixelSize: Style.font.bodySmall }
          }
          Row {
            spacing: 6
            Label { text: "󰁝"; color: drawers.dim }
            Label { text: sys.fr.rate(sys.fr.netTx); font.bold: true; font.pixelSize: Style.font.bodySmall }
          }
        }

        Divider {}

        // Uptime and load
        Column {
          id: upPod
          width: 120
          anchors.verticalCenter: parent.verticalCenter
          spacing: 4
          Label { text: "UP"; color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true }
          Label { text: sys.fr.uptimeText; font.bold: true; font.pixelSize: Style.font.title }
          Label { text: "load " + sys.fr.loadAvg; color: drawers.dim; font.pixelSize: Style.font.caption }
        }
      }
    }
  }

  // ------------------------------------------------------------ session
  Drawer {
    id: session
    name: "session"
    home: "bottom-right"
    bodyWidth: 186
    bodyHeight: actions.length * 46 + 24

    // Logout, reboot and shutdown close every app, so they take a second
    // click (within three seconds) to go through.
    readonly property var actions: [
      { glyph: "", label: "Lock", cmd: "omarchy-system-lock", confirm: false },
      { glyph: "󰒲", label: "Suspend", cmd: "systemctl suspend", confirm: false },
      { glyph: "󰍃", label: "Log out", cmd: "omarchy-system logout", confirm: true },
      { glyph: "󰜉", label: "Reboot", cmd: "omarchy-system reboot", confirm: true },
      { glyph: "󰐥", label: "Shut down", cmd: "omarchy-system shutdown", confirm: true }
    ]
    property int cursor: 0
    property int armed: -1
    Timer { id: disarm; interval: 3000; onTriggered: session.armed = -1 }
    onOpenChanged: { armed = -1; cursor = 0 }

    function activate(i) {
      var a = actions[i]
      if (a.confirm && armed !== i) { armed = i; disarm.restart(); return }
      drawers.frame.closeDrawer()
      Quickshell.execDetached(["sh", "-c", a.cmd])
    }
    onKeyPressed: function(event) {
      if (event.key === Qt.Key_Down || event.key === Qt.Key_J || event.key === Qt.Key_Tab) { cursor = (cursor + 1) % actions.length; event.accepted = true }
      else if (event.key === Qt.Key_Up || event.key === Qt.Key_K || event.key === Qt.Key_Backtab) { cursor = (cursor + actions.length - 1) % actions.length; event.accepted = true }
      else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) { activate(cursor); event.accepted = true }
    }

    Column {
      anchors.centerIn: parent
      spacing: 6
      Repeater {
        model: session.actions
        Rectangle {
          id: btn
          required property var modelData
          required property int index
          readonly property bool lit: mouse.containsMouse || (session.pinned && session.cursor === index)
          readonly property bool armed: session.armed === index
          width: session.bodyWidth - 20
          height: 40
          radius: drawers.innerRound
          color: armed ? Commons.Color.bar.active : lit ? Commons.Color.accent : drawers.wash
          Behavior on color { ColorAnimation { duration: Style.duration(120) } }
          Row {
            anchors.verticalCenter: parent.verticalCenter
            x: 12
            spacing: 10
            Label {
              text: btn.modelData.glyph
              width: 18
              horizontalAlignment: Text.AlignHCenter
              font.pixelSize: Style.font.icon * 1.15
              color: btn.lit || btn.armed ? Commons.Color.bar.background : drawers.ink
              anchors.verticalCenter: parent.verticalCenter
            }
            Label {
              text: btn.armed ? "Again to confirm" : btn.modelData.label
              color: btn.lit || btn.armed ? Commons.Color.bar.background : drawers.ink
              anchors.verticalCenter: parent.verticalCenter
            }
          }
          MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: session.cursor = btn.index
            onClicked: session.activate(btn.index)
          }
        }
      }
    }
  }

  // ------------------------------------------------------------ helpers
  function appIdOf(t) {
    var w = t ? t.wayland : null
    return String(w && w.appId ? w.appId : ((t && t.lastIpcObject) || {})["class"] || "")
  }
  function appIcon(appId) {
    if (!appId) return ""
    var entry = DesktopEntries.heuristicLookup(appId)
    if (entry && entry.icon) return Quickshell.iconPath(entry.icon, true) || Quickshell.iconPath(entry.icon, "application-x-executable")
    return Quickshell.iconPath(appId, true)
  }
  function appName(t) {
    var id = appIdOf(t)
    var entry = id ? DesktopEntries.heuristicLookup(id) : null
    return entry && entry.name ? entry.name : (id.split(".").pop() || "app")
  }
  function focusWindow(t) {
    if (!t) return
    var addr = "0x" + String(t.address || "").replace(/^0x/, "")
    Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.focus({ window = "address:' + addr + '" })'])
    drawers.frame.closeDrawer()
  }
  function ago(ms) {
    var s = Math.max(0, Math.round((Date.now() - ms) / 1000))
    if (s < 60) return "now"
    if (s < 3600) return Math.floor(s / 60) + " min"
    if (s < 86400) return Math.floor(s / 3600) + " h"
    return Math.floor(s / 86400) + " d"
  }

  // App icon in a rounded tile, or the app's first letter without one.
  component AppTile: Rectangle {
    id: tile
    property string appId: ""
    property real size: 40
    width: size
    height: size
    radius: drawers.innerRound
    color: drawers.wash
    readonly property string icon: drawers.appIcon(appId)
    Image {
      anchors.centerIn: parent
      width: tile.size * 0.66
      height: width
      sourceSize.width: width * 2
      sourceSize.height: height * 2
      source: tile.icon
      visible: tile.icon !== ""
      asynchronous: true
    }
    Label {
      anchors.centerIn: parent
      visible: tile.icon === ""
      text: (tile.appId.split(".").pop() || "?").charAt(0).toUpperCase()
      font.bold: true
      font.pixelSize: tile.size * 0.45
    }
  }

  // ------------------------------------------------------------ overview
  // Every app on every workspace, grouped by workspace, each with a snapshot
  // (taken as the overview opens). Click one to go to it, middle-click (or
  // the x on hover) to close it.
  Drawer {
    id: overview
    name: "overview"
    home: "top-left"
    readonly property var wins: visible
      ? Hyprland.toplevels.values.filter(function(t) { return t.workspace && t.workspace.id > 0 })
          .sort(function(a, b) { return a.workspace.id - b.workspace.id })
      : []
    readonly property var groups: {
      var out = [], at = {}
      for (var i = 0; i < wins.length; i++) {
        var id = wins[i].workspace.id
        if (at[id] === undefined) { at[id] = out.length; out.push({ id: id, wins: [] }) }
        out[at[id]].wins.push(wins[i])
      }
      return out
    }
    readonly property int current: {
      var mon = drawers.frame.zenMonitorOf(drawers.screen)
      return mon && mon.activeWorkspace ? mon.activeWorkspace.id : -1
    }
    readonly property int widest: groups.reduce(function(m, g) { return Math.max(m, g.wins.length) }, 1)
    readonly property int cols: Math.max(1, Math.min(4, widest))
    readonly property real cellW: Math.min(232, (drawers.screen.width * 0.8 - 40) / cols - 12)
    readonly property real shotH: Math.round(cellW * 0.6)
    readonly property real cellH: shotH + 44
    readonly property real contentH: groups.reduce(function(h, g) {
      return h + 28 + Math.ceil(g.wins.length / cols) * (cellH + 12)
    }, 0)
    bodyWidth: Math.max(320, cols * (cellW + 12) + 28)
    bodyHeight: Math.min(drawers.screen.height * 0.86, 64 + contentH + 8)

    function close(t) {
      if (!t) return
      var addr = "0x" + String(t.address || "").replace(/^0x/, "")
      Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.window.close({ window = "address:' + addr + '" })'])
    }

    Item {
      x: 16; y: 12
      width: parent.width - 32
      height: 40
      Label {
        id: ovTitle
        text: "Overview"
        font.pixelSize: Style.font.title
        font.bold: true
      }
      Label {
        anchors.left: ovTitle.right
        anchors.leftMargin: 10
        anchors.baseline: ovTitle.baseline
        color: drawers.dim
        text: overview.wins.length + (overview.wins.length === 1 ? " app" : " apps") + "  ·  "
          + overview.groups.length + (overview.groups.length === 1 ? " workspace" : " workspaces")
      }
      Label {
        anchors.top: ovTitle.bottom
        anchors.topMargin: 2
        color: drawers.dim
        font.pixelSize: Style.font.caption
        text: "Click to go there  ·  middle-click to close"
      }
    }
    Label {
      visible: overview.wins.length === 0
      anchors.centerIn: parent
      text: "No apps open"
      color: drawers.dim
    }

    Flickable {
      x: 16; y: 60
      width: parent.width - 32
      height: parent.height - 68
      contentHeight: groupsCol.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      Column {
        id: groupsCol
        width: parent.width
        spacing: 8
        Repeater {
          model: overview.groups
          Column {
            id: group
            required property var modelData
            width: groupsCol.width
            spacing: 6
            Row {
              spacing: 6
              Rectangle {
                width: wsLabel.implicitWidth + 14
                height: wsLabel.implicitHeight + 4
                radius: drawers.innerRound
                color: group.modelData.id === overview.current ? Commons.Color.accent : drawers.wash
                Label {
                  id: wsLabel
                  anchors.centerIn: parent
                  text: String(group.modelData.id)
                  font.pixelSize: Style.font.caption
                  font.bold: true
                  color: group.modelData.id === overview.current ? Commons.Color.bar.background : drawers.ink
                }
              }
              Label {
                visible: group.modelData.id === overview.current
                anchors.verticalCenter: parent.verticalCenter
                text: "here"
                color: drawers.dim
                font.pixelSize: Style.font.caption
              }
            }
            Flow {
              width: parent.width
              spacing: 12
              Repeater {
                model: group.modelData.wins
                Item {
                  id: cell
                  required property var modelData
                  readonly property bool current: Hyprland.activeToplevel === modelData
                  // A HoverHandler stays hovered over the close button too.
                  readonly property bool hot: cellHover.hovered
                  HoverHandler { id: cellHover }
                  width: overview.cellW
                  height: overview.cellH
                  scale: hot ? 1.03 : 1
                  Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

                  Rectangle {
                    id: shotFrame
                    width: parent.width
                    height: overview.shotH
                    radius: drawers.innerRound
                    color: drawers.wash
                    border.width: cell.current ? 2 : (cell.hot ? 1 : 0)
                    border.color: Commons.Color.accent
                    clip: true
                    ScreencopyView {
                      anchors.centerIn: parent
                      captureSource: cell.modelData.wayland || null
                      live: false
                      readonly property real ar: sourceSize.height > 0 ? sourceSize.width / sourceSize.height : 16 / 10
                      width: Math.min(shotFrame.width - 6, (shotFrame.height - 6) * ar)
                      height: width / ar
                    }
                    // Close, on hover.
                    Rectangle {
                      visible: cell.hot
                      anchors.top: parent.top
                      anchors.right: parent.right
                      anchors.margins: 6
                      width: 22; height: 22
                      radius: drawers.round > 0 ? 11 : 0
                      color: closeMouse.containsMouse ? Commons.Color.urgent : Qt.alpha(drawers.fill, 0.9)
                      Label { anchors.centerIn: parent; text: "󰅖"; font.pixelSize: Style.font.caption }
                      MouseArea {
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: overview.close(cell.modelData)
                      }
                    }
                  }
                  AppTile {
                    size: 28
                    appId: drawers.appIdOf(cell.modelData)
                    x: 8
                    y: overview.shotH - 20
                    border.width: 2
                    border.color: drawers.fill
                  }
                  Column {
                    x: 42
                    y: overview.shotH + 6
                    width: parent.width - 42
                    Label {
                      width: parent.width
                      elide: Text.ElideRight
                      font.pixelSize: Style.font.bodySmall
                      font.bold: cell.current
                      text: cell.modelData.title || drawers.appName(cell.modelData)
                    }
                    Label {
                      width: parent.width
                      elide: Text.ElideRight
                      color: drawers.dim
                      font.pixelSize: Style.font.caption
                      text: drawers.appName(cell.modelData)
                    }
                  }
                  MouseArea {
                    id: cellMouse
                    anchors.fill: parent
                    z: -1
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(e) {
                      if (e.button === Qt.MiddleButton) overview.close(cell.modelData)
                      else drawers.focusWindow(cell.modelData)
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  // ------------------------------------------------------------ notifications
  // Right edge, full height: what you missed (jaf.notifications' history),
  // then today (the date and omarchy-reminder's timers).
  Drawer {
    id: notes
    name: "notifications"
    home: "right"
    tall: true
    bodyWidth: Math.min(380, drawers.screen.width * 0.4)
    // The screen's height as a side column; elsewhere a fixed height.
    bodyHeight: plain && side ? height : Math.min(drawers.screen.height * 0.7, 560)
    property var items: []
    property var reminders: []
    property var now: new Date()

    onVisibleChanged: if (visible) refresh()
    function refresh() {
      now = new Date()
      if (!notesProc.running) notesProc.running = true
      if (!remindProc.running) remindProc.running = true
    }
    Process {
      id: notesProc
      command: ["bash", "-c", "for f in \"$1\"/*.json; do [ -f \"$f\" ] && { tr -d '\\n' < \"$f\"; echo; }; done", "--",
        Quickshell.env("HOME") + "/.local/state/omarchy/notifications/history"]
      stdout: StdioCollector {
        onStreamFinished: {
          var out = []
          text.split("\n").forEach(function(line) {
            try { var o = JSON.parse(line); if (o && (o.summary || o.body)) out.push(o) } catch (e) {}
          })
          out.sort(function(a, b) { return Number(b.timestamp) - Number(a.timestamp) })
          notes.items = out.slice(0, 30)
        }
      }
    }
    Process {
      id: remindProc
      command: ["omarchy-reminder", "show", "--json"]
      stdout: StdioCollector {
        onStreamFinished: { try { notes.reminders = (JSON.parse(text) || {}).reminders || [] } catch (e) { notes.reminders = [] } }
      }
    }

    Column {
      x: 14; y: 12
      width: parent.width - 28
      height: parent.height - 24
      spacing: 10

      Item {
        width: parent.width
        height: 20
        Label { text: "NOTIFICATIONS"; color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
        Label {
          visible: notes.items.length > 0
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: "Clear"
          color: Commons.Color.accent
          font.pixelSize: Style.font.caption
          MouseArea {
            anchors.fill: parent
            anchors.margins: -6
            cursorShape: Qt.PointingHandCursor
            onClicked: { Quickshell.execDetached(["omarchy-shell", "notifications", "clear"]); notes.items = [] }
          }
        }
      }

      Item {
        width: parent.width
        height: Math.max(60, parent.height - today.height - 40)
      Label {
        visible: notes.items.length === 0
        text: "Nothing new"
        color: drawers.dim
      }
      ListView {
        id: noteList
        anchors.fill: parent
        clip: true
        spacing: 6
        model: notes.items
        delegate: Card {
          required property var modelData
          width: noteList.width
          height: noteCol.implicitHeight + 16
          Column {
            id: noteCol
            x: 10; y: 8
            width: parent.width - 20
            spacing: 2
            Item {
              width: parent.width
              height: appLabel.implicitHeight
              Label { id: appLabel; text: modelData.app || ""; color: drawers.dim; font.pixelSize: Style.font.caption; width: parent.width - 50; elide: Text.ElideRight }
              Label { anchors.right: parent.right; text: drawers.ago(Number(modelData.timestamp)); color: drawers.dim; font.pixelSize: Style.font.caption }
            }
            Label { width: parent.width; text: modelData.summary || ""; font.bold: true; elide: Text.ElideRight }
            Label {
              visible: !!modelData.body
              width: parent.width
              text: String(modelData.body || "").replace(/<[^>]*>/g, "")
              color: drawers.dim
              font.pixelSize: Style.font.bodySmall
              wrapMode: Text.WordWrap
              maximumLineCount: 2
              elide: Text.ElideRight
            }
          }
        }
      }

      }

      Column {
        id: today
        width: parent.width
        spacing: 6
        Rectangle { width: parent.width; height: 1; color: drawers.wash }
        Label { text: "TODAY"; color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true }
        Label { text: Qt.formatDate(notes.now, "dddd, d MMMM"); font.bold: true }
        Repeater {
          model: notes.reminders
          Item {
            required property var modelData
            width: today.width
            height: 20
            Label { text: (modelData.atTime || "") + "  " + (modelData.message || modelData.label || "Reminder"); width: parent.width - 70; elide: Text.ElideRight }
            Label { anchors.right: parent.right; text: modelData.remaining || ""; color: drawers.dim; font.pixelSize: Style.font.caption }
          }
        }
        Label {
          visible: notes.reminders.length === 0
          text: "No reminders. Set one"
          color: Commons.Color.accent
          font.pixelSize: Style.font.bodySmall
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: { drawers.frame.closeDrawer(); Quickshell.execDetached(["omarchy-reminder", "-i"]) }
          }
        }
      }
    }
  }

  // ------------------------------------------------------------ apps
  // Bottom edge: the apps on this workspace (on a zen one, the stack behind
  // the one on screen) with the media controls at the end.
  Drawer {
    id: apps
    name: "apps"
    home: "bottom"
    readonly property var ws: {
      var mon = drawers.frame.zenMonitorOf(drawers.screen)
      return mon ? mon.activeWorkspace : null
    }
    readonly property var wins: visible && ws ? ws.toplevels.values : []
    readonly property var player: {
      var list = Mpris.players.values
      for (var i = 0; i < list.length; i++) if (list[i].isPlaying) return list[i]
      return list.length ? list[0] : null
    }
    readonly property real tileW: 84
    bodyWidth: Math.max(220, Math.max(1, wins.length) * tileW + 28 + (player ? 300 : 0))
    bodyHeight: 112

    Row {
      x: 14
      anchors.verticalCenter: parent.verticalCenter
      spacing: 0
      Label {
        visible: apps.wins.length === 0
        width: 180
        anchors.verticalCenter: parent.verticalCenter
        text: "No apps on this workspace"
        color: drawers.dim
      }
      Repeater {
        model: apps.wins
        Item {
          id: appCell
          required property var modelData
          readonly property bool current: Hyprland.activeToplevel === modelData
          width: apps.tileW
          height: 86
          Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            radius: drawers.innerRound
            color: appMouse.containsMouse ? drawers.wash : "transparent"
          }
          AppTile {
            size: 46
            appId: drawers.appIdOf(appCell.modelData)
            anchors.horizontalCenter: parent.horizontalCenter
            y: 8
            border.width: appCell.current ? 2 : 0
            border.color: Commons.Color.accent
          }
          Label {
            width: parent.width - 8
            anchors.horizontalCenter: parent.horizontalCenter
            y: 60
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            font.pixelSize: Style.font.caption
            text: drawers.appName(appCell.modelData)
          }
          MouseArea {
            id: appMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: drawers.focusWindow(appCell.modelData)
          }
        }
      }
      Rectangle { visible: apps.player !== null; width: 1; height: 70; color: drawers.wash; anchors.verticalCenter: parent.verticalCenter }
      Item { visible: apps.player !== null; width: 14; height: 1 }
      Column {
        visible: apps.player !== null
        width: 270
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4
        Label { text: "NOW PLAYING"; color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true }
        Label { width: parent.width; elide: Text.ElideRight; font.bold: true; text: apps.player ? (apps.player.trackTitle || apps.player.identity || "") : "" }
        Label { width: parent.width; elide: Text.ElideRight; color: drawers.dim; text: apps.player ? (apps.player.trackArtist || "") : "" }
        Row {
          spacing: 16
          Repeater {
            model: [
              { glyph: "󰒮", act: "prev" },
              { glyph: apps.player && apps.player.isPlaying ? "󰏤" : "󰐊", act: "toggle" },
              { glyph: "󰒭", act: "next" }
            ]
            Label {
              required property var modelData
              text: modelData.glyph
              font.pixelSize: Style.font.icon * 1.3
              MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  var p = apps.player
                  if (!p) return
                  if (modelData.act === "prev" && p.canGoPrevious) p.previous()
                  else if (modelData.act === "next" && p.canGoNext) p.next()
                  else if (modelData.act === "toggle" && p.canTogglePlaying) p.togglePlaying()
                }
              }
            }
          }
        }
      }
    }
  }
}
