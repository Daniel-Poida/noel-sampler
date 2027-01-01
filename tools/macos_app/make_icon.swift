// Generates the Noel Sampler app icon (1024x1024 -> AppIcon.icns).
// Design: flocked pine-green shell with snowflakes, candy-cane trim, deep-green
// Noel brand block with holly sprig, cranberry speaker grille, black display
// with golden Gothic "120" and a Christmas tree/ornament miniature, group keys
// A-D, 3x4 pad matrix, X/Y knobs and play/rec transport keys.
// Usage: swift make_icon.swift <output.icns> <repo-root>
import AppKit
import CoreText
import Foundation

let args = CommandLine.arguments
guard args.count >= 3 else {
  fputs("usage: make_icon.swift <output.icns> <repo-root>\n", stderr)
  exit(1)
}
let outputPath = args[1]
let root = args[2]
let S = 1024.0

for name in ["MountainsOfChristmas-Bold.ttf", "UnifrakturCook-Bold.ttf", "BarlowCondensed-SemiBold.ttf"] {
  let fontURL = URL(fileURLWithPath: "\(root)/apps/sampler/assets/fonts/\(name)")
  CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil)
}

func col(_ hex: UInt32, _ alpha: Double = 1.0) -> NSColor {
  NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
          green: CGFloat((hex >> 8) & 0xFF) / 255.0,
          blue: CGFloat(hex & 0xFF) / 255.0,
          alpha: CGFloat(alpha))
}

/// Rect from top-origin design coordinates.
func R(_ x: Double, _ top: Double, _ w: Double, _ h: Double) -> NSRect {
  NSRect(x: x, y: S - top - h, width: w, height: h)
}

func rr(_ x: Double, _ top: Double, _ w: Double, _ h: Double, _ radius: Double) -> NSBezierPath {
  NSBezierPath(roundedRect: R(x, top, w, h), xRadius: radius, yRadius: radius)
}

func fillGradient(_ path: NSBezierPath, _ colors: [NSColor], angle: Double = -90) {
  NSGraphicsContext.saveGraphicsState()
  path.addClip()
  NSGradient(colors: colors)!.draw(in: path, angle: angle)
  NSGraphicsContext.restoreGraphicsState()
}

func stroke(_ path: NSBezierPath, _ color: NSColor, _ width: Double) {
  color.setStroke()
  path.lineWidth = width
  path.lineCapStyle = .round
  path.lineJoinStyle = .round
  path.stroke()
}

func oval(_ cx: Double, _ cyTop: Double, _ radius: Double, _ color: NSColor) {
  color.setFill()
  NSBezierPath(ovalIn: R(cx - radius, cyTop - radius, radius * 2, radius * 2)).fill()
}

func dot(_ cx: Double, _ cyTop: Double, _ radius: Double, _ color: NSColor) {
  oval(cx, cyTop, radius, color)
}

/// Six-armed snowflake in top-origin coordinates.
func snowflake(_ cx: Double, _ cyTop: Double, _ r: Double, _ color: NSColor, _ width: Double = 2.0) {
  let p = NSBezierPath()
  for i in 0..<6 {
    let a = Double(i) * .pi / 3.0
    let dx = cos(a), dy = sin(a)
    let nx = -dy, ny = dx
    let tip = NSPoint(x: cx + dx * r, y: S - (cyTop + dy * r))
    p.move(to: NSPoint(x: cx, y: S - cyTop))
    p.line(to: tip)
    for t in [0.55, 0.82] {
      let bx = cx + dx * r * t, by = cyTop + dy * r * t
      let l = r * (t < 0.6 ? 0.27 : 0.16)
      for s in [-1.0, 1.0] {
        p.move(to: NSPoint(x: bx, y: S - by))
        p.line(to: NSPoint(x: bx + (dx * 0.6 + nx * 0.8 * s) * l,
                           y: S - (by + (dy * 0.6 + ny * 0.8 * s) * l)))
      }
    }
  }
  stroke(p, color, width)
  oval(cx, cyTop, width * 1.15, color)
}

/// Five-point star path in top-origin coordinates.
func starPath(_ cx: Double, _ cyTop: Double, _ outer: Double, _ inner: Double) -> NSBezierPath {
  let p = NSBezierPath()
  for i in 0..<10 {
    let r = i % 2 == 0 ? outer : inner
    let a = -Double.pi / 2 + Double(i) * Double.pi / 5
    let pt = NSPoint(x: cx + cos(a) * r, y: S - (cyTop + sin(a) * r))
    if i == 0 { p.move(to: pt) } else { p.line(to: pt) }
  }
  p.close()
  return p
}

/// Rounded bulb on the fairy-light strings.
func bulb(_ cx: Double, _ cyTop: Double, _ r: Double, _ color: NSColor) {
  NSGraphicsContext.saveGraphicsState()
  let sh = NSShadow()
  sh.shadowColor = color.withAlphaComponent(0.45)
  sh.shadowBlurRadius = r * 2.6
  sh.shadowOffset = .zero
  sh.set()
  oval(cx, cyTop, r, color)
  NSGraphicsContext.restoreGraphicsState()
  dot(cx - r * 0.3, cyTop - r * 0.2, r * 0.32, col(0xFFFFFF, 0.65))
  col(0x0B241B, 0.9).setFill()
  R(cx - r * 0.42, cyTop - r * 1.42, r * 0.84, r * 0.56).fill()
}

@discardableResult
func text(_ string: String, font: String, size: Double, color: NSColor,
          x: Double, top: Double, width: Double? = nil, align: NSTextAlignment = .left,
          kern: Double = 0, shadow: NSShadow? = nil) -> NSSize {
  let f = NSFont(name: font, size: size) ?? NSFont.boldSystemFont(ofSize: size)
  let style = NSMutableParagraphStyle()
  style.alignment = align
  var attrs: [NSAttributedString.Key: Any] = [
    .font: f, .foregroundColor: color, .paragraphStyle: style, .kern: kern,
  ]
  if let shadow = shadow { attrs[.shadow] = shadow }
  let a = NSAttributedString(string: string, attributes: attrs)
  let sz = a.size()
  if let w = width {
    a.draw(in: R(x, top, w, sz.height + 8))
  } else {
    a.draw(at: NSPoint(x: x, y: S - top - sz.height))
  }
  return sz
}

func shadow(_ color: NSColor, blur: Double, dx: Double = 0, dyTop: Double = 4) -> NSShadow {
  let sh = NSShadow()
  sh.shadowColor = color
  sh.shadowBlurRadius = blur
  sh.shadowOffset = NSSize(width: dx, height: -dyTop)
  return sh
}

let image = NSImage(size: NSSize(width: S, height: S))
image.lockFocus()
guard let ctx = NSGraphicsContext.current?.cgContext else { fatalError("no graphics context") }
ctx.clear(CGRect(x: 0, y: 0, width: S, height: S))
ctx.interpolationQuality = .high
ctx.setShouldAntialias(true)

// ---------------------------------------------------------------------------
// Outer pine shell, snow dust, snowflakes and candy-cane rim
// ---------------------------------------------------------------------------
let shellRect = R(64, 64, 896, 896)
let shell = NSBezierPath(roundedRect: shellRect, xRadius: 198, yRadius: 198)

NSGraphicsContext.saveGraphicsState()
shadow(col(0x000000, 0.42), blur: 40, dyTop: 16).set()
col(0x174535).setFill()
NSBezierPath(roundedRect: R(66, 66, 892, 892), xRadius: 196, yRadius: 196).fill()
NSGraphicsContext.restoreGraphicsState()

fillGradient(shell, [col(0x3E8467), col(0x2A6B52), col(0x2A6B52), col(0x174535)], angle: -62)
NSGraphicsContext.saveGraphicsState()
shell.addClip()

// Flocked pine grain and snow dust.
srand48(1320)
for _ in 0..<5600 {
  let gx = drand48() * 896.0 + 64.0
  let gy = drand48() * 896.0 + 64.0
  let t = drand48()
  if t < 0.46 {
    col(0x000000, 0.085).setFill()
  } else if t < 0.80 {
    col(0xFFFFFF, 0.085).setFill()
  } else {
    col(0x0F3528, 0.13).setFill()
  }
  let sz = 1.4 + drand48() * 1.6
  NSBezierPath(ovalIn: R(gx, gy, sz, sz)).fill()
}
// Frosted snowflakes scattered over the shell.
for (sx, sy, sr, sa) in [
  (128.0, 596.0, 34.0, 0.16), (938.0, 588.0, 30.0, 0.14),
  (118.0, 934.0, 28.0, 0.14), (920.0, 940.0, 34.0, 0.15),
  (196.0, 860.0, 18.0, 0.12), (880.0, 842.0, 20.0, 0.12),
] {
  snowflake(sx, sy, sr, col(0xF4FBF4, sa), 3.0)
}

// Candy-cane trim across the top connector strip.
let bandTop = 64.0, bandH = 14.0
col(0xF6EDDD).setFill()
R(64, bandTop, 896, bandH).fill()
for (_, stripe) in stride(from: -20.0, through: 980.0, by: 26.0).enumerated() {
  let p = NSBezierPath()
  p.move(to: NSPoint(x: 64 + stripe, y: S - (bandTop + bandH)))
  p.line(to: NSPoint(x: 64 + stripe + 12, y: S - bandTop))
  p.line(to: NSPoint(x: 64 + stripe + 25, y: S - bandTop))
  p.line(to: NSPoint(x: 64 + stripe + 13, y: S - (bandTop + bandH)))
  p.close()
  col(0xD64238).setFill()
  p.fill()
}
col(0xC9963F).setFill()
R(64, 78, 896, 3).fill()

// ---------------------------------------------------------------------------
// Top connector tabs
// ---------------------------------------------------------------------------
let tabTop = 92.0, tabH = 48.0
func tab(_ x: Double, _ w: Double, _ base: UInt32, _ label: String, _ fg: UInt32) {
  let p = rr(x, tabTop, w, tabH, 7)
  fillGradient(p, [col(base), col(base), col(base).blended(withFraction: 0.22, of: .black)!])
  stroke(p, col(0x0B1712, 0.4), 2)
  text(label, font: "BarlowCondensed-SemiBold", size: 27, color: col(fg), x: x, top: tabTop + 6, width: w, align: .center)
}
tab(160, 108, 0xFBF5E6, "fx", 0x14251E)
tab(274, 108, 0xD64238, "input", 0xF7EFDD)
let syncTab = rr(388, tabTop, 286, tabH, 7)
fillGradient(syncTab, [col(0x1F5A45), col(0x174535), col(0x0C2E23)])
stroke(syncTab, col(0x000000, 0.4), 2)
text("sync", font: "BarlowCondensed-SemiBold", size: 27, color: col(0xF7EFDD), x: 424, top: tabTop + 6, width: 78, align: .right)
oval(545, tabTop + 26, 5.2, col(0x8CC9A3))
text("midi", font: "BarlowCondensed-SemiBold", size: 27, color: col(0xF7EFDD), x: 560, top: tabTop + 6, width: 74, align: .left)
oval(657, tabTop + 26, 5.2, col(0xFFC857))
tab(694, 118, 0xFBF5E6, "studio", 0x14251E)
tab(818, 92, 0xE3B04B, "power", 0x14251E)
snowflake(108, 118, 12, col(0x2E7A58, 0.9), 1.8)

// ---------------------------------------------------------------------------
// Noel brand block + holly + fairy lights + cranberry speaker grille
// ---------------------------------------------------------------------------
let brandRect = R(64, 150, 590, 224)
fillGradient(NSBezierPath(rect: brandRect), [col(0x164535), col(0x0F3327), col(0x0A261D)], angle: -55)
col(0xC9963F, 0.9).setFill()
R(64, 374, 590, 4).fill()

// Fairy lights along the top of the brand block.
let wire = NSBezierPath()
wire.move(to: NSPoint(x: 74, y: S - 160))
for i in 1...40 {
  let t = Double(i) / 40.0
  let x = 74 + t * 570
  let y = 160 + 9.0 * sin(.pi * ((t * 2).truncatingRemainder(dividingBy: 1.0)))
  wire.line(to: NSPoint(x: x, y: S - y))
}
stroke(wire, col(0x0B241B, 0.9), 2.0)
let bulbCols: [UInt32] = [0xFFD166, 0xE8503F, 0xFFF6E3, 0x57C58A, 0x7FD4F0]
for i in 0..<17 {
  let t = Double(i) / 16.0
  let x = 80 + t * 560
  let y = 162 + 9.0 * sin(.pi * ((t * 2).truncatingRemainder(dividingBy: 1.0)))
  bulb(x, y, 5.0, col(bulbCols[i % bulbCols.count]))
}

// Wordmark "Noel": berry-red N + snow-cream oel.
let markFont = NSFont(name: "Mountains of Christmas", size: 152) ?? NSFont.boldSystemFont(ofSize: 140)
let markShadow = shadow(col(0x000000, 0.55), blur: 5, dyTop: 5)
let nStr = NSAttributedString(string: "N", attributes: [.font: markFont, .foregroundColor: col(0xEA5948), .shadow: markShadow])
let restStr = NSAttributedString(string: "oel", attributes: [.font: markFont, .foregroundColor: col(0xF7EFDD), .shadow: markShadow])
let markTop = 166.0
nStr.draw(at: NSPoint(x: 106, y: S - markTop - nStr.size().height))
restStr.draw(at: NSPoint(x: 106 + nStr.size().width - 6, y: S - markTop - restStr.size().height))

// Holly sprig next to the wordmark: three green leaves and red berries.
let hx = 106 + nStr.size().width - 6 + restStr.size().width + 54
let hy = 226.0
for (ang, len, wid, hex) in [(-162.0, 64.0, 23.0, UInt32(0x1F6D4C)), (12.0, 64.0, 23.0, UInt32(0x1F6D4C)), (-88.0, 56.0, 22.0, UInt32(0x3F9A6E))] {
  NSGraphicsContext.saveGraphicsState()
  let tr = NSAffineTransform()
  tr.translateX(by: CGFloat(hx), yBy: CGFloat(S - hy))
  tr.rotate(byDegrees: CGFloat(ang))
  tr.concat()
  let leaf = NSBezierPath()
  leaf.move(to: .zero)
  leaf.curve(to: NSPoint(x: len, y: 0), controlPoint1: NSPoint(x: len * 0.25, y: wid), controlPoint2: NSPoint(x: len * 0.62, y: wid * 0.8))
  leaf.curve(to: .zero, controlPoint1: NSPoint(x: len * 0.62, y: -wid * 0.8), controlPoint2: NSPoint(x: len * 0.25, y: -wid))
  col(hex).setFill(); leaf.fill()
  stroke(leaf, col(0x9FD3A9, 0.55), 1.5)
  NSGraphicsContext.restoreGraphicsState()
}
for (bx, by, br) in [(-10.0, 6.0, 9.0), (12.0, 22.0, 10.0), (-26.0, 24.0, 9.0)] {
  oval(hx + bx, hy + by, br, col(0xE0453B))
  oval(hx + bx - br * 0.35, hy + by - br * 0.35, br * 0.3, col(0xFFC7B5, 0.8))
}

text("festive sampler", font: "BarlowCondensed-SemiBold", size: 38, color: col(0xF4E6C6, 0.96),
     x: 112, top: 312, kern: 2.8)

// Snow drift trim along the bottom of the brand block.
col(0xEAF3EE, 0.85).setFill()
let drift = NSBezierPath()
drift.move(to: NSPoint(x: 64, y: S - 374))
drift.curve(to: NSPoint(x: 250, y: S - 374), controlPoint1: NSPoint(x: 110, y: S - 356), controlPoint2: NSPoint(x: 190, y: S - 356))
drift.curve(to: NSPoint(x: 430, y: S - 374), controlPoint1: NSPoint(x: 310, y: S - 362), controlPoint2: NSPoint(x: 390, y: S - 358))
drift.curve(to: NSPoint(x: 654, y: S - 374), controlPoint1: NSPoint(x: 500, y: S - 360), controlPoint2: NSPoint(x: 570, y: S - 366))
drift.line(to: NSPoint(x: 654, y: S - 374))
drift.close() // only bottom edge accent
drift.line(to: NSPoint(x: 64, y: S - 374))
col(0xEAF3EE, 0.30).setFill()

// Speaker grille: cranberry lacquer with gold rims and a snowflake badge.
let grille = NSBezierPath(rect: R(654, 150, 306, 224))
fillGradient(grille, [col(0x8A2D2C), col(0x6C1F24), col(0x4C141A)], angle: -50)
stroke(NSBezierPath(rect: R(654, 150, 306, 224)), col(0x2A0B0E, 0.85), 3)
NSGraphicsContext.saveGraphicsState()
grille.addClip()
var grRow = 0
for gy in stride(from: 172.0, through: 358.0, by: 19.2) {
  let shift = grRow % 2 == 0 ? 0.0 : 12.0
  for gx in stride(from: 670.0 + shift, through: 950.0, by: 24.0) {
    oval(gx, gy, 6.6, col(0x2A0A0D))
    col(0xE2B25C, 0.38).setFill()
    NSBezierPath(ovalIn: R(gx - 4.2, gy - 5.2, 8.4, 8.4)).fill()
    oval(gx, gy, 5.6, col(0x2A0A0D))
  }
  grRow += 1
}
NSGraphicsContext.restoreGraphicsState()

// ---------------------------------------------------------------------------
// Display band: golden Gothic 120 + Noel night miniature
// ---------------------------------------------------------------------------
let displayRect = R(64, 378, 896, 170)
fillGradient(NSBezierPath(rect: displayRect), [col(0x0D1B16), col(0x07110D), col(0x0A1813)], angle: -90)
col(0x030D09, 0.9).setFill()
R(64, 376, 896, 4).fill()
R(64, 548, 896, 4).fill()

// Status tiles on the left (3x3): candle, holly grid, tree, keys, bell, gift.
func tile(_ x: Double, _ top: Double, _ kind: Int) {
  let box = rr(x, top, 36, 33, 4)
  fillGradient(box, [col(0x1B352C), col(0x10241D)])
  stroke(box, col(0x07140F, 0.85), 1)
  switch kind {
  case 0: // candle
    col(0xF4EAD5).setFill(); R(x + 12, top + 11, 12, 17).fill()
    oval(x + 18, top + 8, 4, col(0xE8503F))
  case 1: // grid
    let p = NSBezierPath(rect: R(x + 8, top + 6, 20, 21)); stroke(p, col(0xFFC857), 1.5)
    col(0xFFC857).setFill(); R(x + 17, top + 6, 2, 21).fill(); R(x + 8, top + 15, 20, 2).fill()
  case 2: // mini tree
    col(0x3F9471).setFill()
    for (dy, hw) in [(8.0, 6.0), (13.0, 9.0), (17.5, 11.5)] {
      let p = NSBezierPath()
      p.move(to: NSPoint(x: x + 18, y: S - (top + dy)))
      p.line(to: NSPoint(x: x + 18 - hw, y: S - (top + dy + 8)))
      p.line(to: NSPoint(x: x + 18 + hw, y: S - (top + dy + 8)))
      p.close(); p.fill()
    }
    col(0x5A2B1E).setFill(); R(x + 16, top + 27, 4, 4).fill()
    dot(x + 18, top + 6, 2.6, col(0xFFC857))
  case 3: // keys
    for kx in [12.0, 23.0] {
      oval(x + kx, top + 10, 3.2, col(0xF4EAD5)); col(0xF4EAD5).setFill(); R(x + kx - 1.6, top + 12, 3.2, 15).fill()
      col(0xD64238).setFill(); R(x + kx - 3.0, top + 23, 6.0, 3.0).fill()
    }
  case 4: // bell
    col(0xFFC857).setFill(); oval(x + 18, top + 18, 8.5, col(0xFFC857)); R(x + 12, top + 19, 12, 7).fill()
    dot(x + 18, top + 28, 2.6, col(0xD64238))
  case 5: // gift
    col(0xD64238).setFill(); R(x + 10, top + 12, 17, 14).fill()
    col(0xFFC857).setFill(); R(x + 17, top + 12, 3, 14).fill(); R(x + 10, top + 17, 17, 3).fill()
  default:
    col(0xD64238).setFill(); R(x + 10, top + 10, 16, 14).fill()
  }
}
let tileRows = [[0, 1, 2], [3, 2, 4], [2, 4, 5]]
for (r, row) in tileRows.enumerated() {
  for (c, k) in row.enumerated() {
    tile(100 + Double(c) * 42, 398 + Double(r) * 38, k)
  }
}

// Golden Gothic "120" readout.
let digitsShadow = shadow(col(0xFFC857, 0.65), blur: 18, dyTop: 0)
let digitsSize = text("120", font: "UnifrakturCook-Bold", size: 104, color: col(0xFFC857),
                      x: 488, top: 386, kern: 4, shadow: digitsShadow)
func diamond(_ cx: Double, _ cyTop: Double, _ r: Double, _ color: NSColor) {
  let p = NSBezierPath()
  p.move(to: NSPoint(x: cx, y: S - (cyTop - r)))
  p.line(to: NSPoint(x: cx + r * 0.78, y: S - cyTop))
  p.line(to: NSPoint(x: cx, y: S - (cyTop + r)))
  p.line(to: NSPoint(x: cx - r * 0.78, y: S - cyTop))
  p.close()
  color.setFill(); p.fill()
}
diamond(468, 506, 8.5, col(0xFFC857))
diamond(488 + digitsSize.width + 14, 506, 8.5, col(0xFFC857))
text("bar", font: "BarlowCondensed-SemiBold", size: 28, color: col(0xF7EFDD, 0.86), x: 416, top: 392)
text("main", font: "BarlowCondensed-SemiBold", size: 25, color: col(0xFFD57A), x: 536, top: 498)
text("GRP A", font: "BarlowCondensed-SemiBold", size: 23, color: col(0xF7EFDD, 0.5), x: 532, top: 532)
oval(428, 506, 11, col(0xE8503F))
let tri = NSBezierPath()
tri.move(to: NSPoint(x: 458, y: S - 492)); tri.line(to: NSPoint(x: 458, y: S - 520)); tri.line(to: NSPoint(x: 480, y: S - 506)); tri.close()
col(0xF7EFDD, 0.95).setFill(); tri.fill()

// Christmas miniature panel on the right side of the display.
let miniRect = R(764, 386, 188, 154)
fillGradient(NSBezierPath(roundedRect: miniRect, xRadius: 8, yRadius: 8), [col(0x10241D), col(0x0B1813)])
// Left column: bauble, bell, star.
oval(790, 414, 10.5, col(0xD64238)); stroke(NSBezierPath(ovalIn: R(779.5, 403.5, 21, 21)), col(0xFFC857), 1.8)
col(0xFFC857).setFill(); R(787, 398, 6, 5).fill()
oval(790, 452, 11.5, col(0xFFC857)); col(0xE8503F).setFill()
let bow = NSBezierPath(); bow.move(to: NSPoint(x: 790, y: S - 446)); bow.line(to: NSPoint(x: 780, y: S - 438)); bow.line(to: NSPoint(x: 790, y: S - 440)); bow.line(to: NSPoint(x: 800, y: S - 438)); bow.close(); bow.fill()
dot(790, 462, 2.6, col(0xD64238))
starPath(790, 500, 13, 5.5).fill(); col(0xFFF2C0).setStroke(); starPath(790, 500, 13, 5.5).lineWidth = 1.2; starPath(790, 500, 13, 5.5).stroke()
dot(790, 500, 3.2, col(0xD64238))
// Snowy ground.
let snowGround = NSBezierPath()
snowGround.move(to: NSPoint(x: 764, y: S - 526))
snowGround.curve(to: NSPoint(x: 860, y: S - 520), controlPoint1: NSPoint(x: 790, y: S - 516), controlPoint2: NSPoint(x: 830, y: S - 516))
snowGround.curve(to: NSPoint(x: 952, y: S - 522), controlPoint1: NSPoint(x: 900, y: S - 524), controlPoint2: NSPoint(x: 920, y: S - 518))
snowGround.line(to: NSPoint(x: 952, y: S - 540)); snowGround.line(to: NSPoint(x: 764, y: S - 540)); snowGround.close()
col(0xEAF3EE).setFill(); snowGround.fill()
// Christmas tree.
col(0x5A2B1E).setFill(); R(871, 514, 10, 10).fill()
for (apexTop, halfW, baseTop, hex) in [(407.0, 21.0, 456.0, UInt32(0x3F9471)), (426.0, 29.0, 494.0, UInt32(0x2A7358)), (452.0, 37.0, 522.0, UInt32(0x1F5E47))] {
  let p = NSBezierPath()
  p.move(to: NSPoint(x: 876, y: S - apexTop))
  p.line(to: NSPoint(x: 876 - halfW, y: S - baseTop))
  p.line(to: NSPoint(x: 876 + halfW, y: S - baseTop))
  p.close()
  col(hex).setFill(); p.fill()
  col(0xFFFFFF, 0.18).setFill()
  let snowDot = NSBezierPath(ovalIn: R(876 - halfW - 2, baseTop - 4, 6, 6)); snowDot.fill()
  let snowDot2 = NSBezierPath(ovalIn: R(876 + halfW - 4, baseTop - 4, 6, 6)); snowDot2.fill()
}
for (lx, ly, li) in [(864.0, 430.0, 0), (884.0, 438.0, 1), (857.0, 470.0, 2), (876.0, 464.0, 0), (895.0, 474.0, 1), (850.0, 506.0, 0), (875.0, 502.0, 1), (900.0, 510.0, 2), (862.0, 516.0, 3), (892.0, 515.0, 0)] {
  let c: UInt32 = li == 0 ? 0xFFD166 : (li == 1 ? 0xF0624F : (li == 2 ? 0xFFF6E3 : 0x7FD4F0))
  oval(lx, ly, 5.2, col(c, 0.22)); dot(lx, ly, 2.4, col(c))
}
starPath(876, 400, 14, 5.8).fill(); col(0xFFF2C0).setStroke()
let topper = starPath(876, 400, 14, 5.8); topper.lineWidth = 1.2; topper.stroke()
// Gift boxes under the tree.
for (gx, gy, gw, gh, base, ribbon) in [(842.0, 516.0, 17.0, 13.0, UInt32(0xD64238), UInt32(0xFFC857)), (896.0, 520.0, 16.0, 12.0, UInt32(0x7FD4F0), UInt32(0xD64238))] {
  col(base).setFill(); R(gx, gy, gw, gh).fill()
  col(ribbon).setFill(); R(gx + gw * 0.42, gy, gw * 0.16, gh).fill(); R(gx, gy + gh * 0.42, gw, gh * 0.16).fill()
}
// Tiny Santa sleigh and reindeer above the tree.
col(0xE8503F).setFill()
let sleigh = NSBezierPath()
sleigh.move(to: NSPoint(x: 806, y: S - 402)); sleigh.line(to: NSPoint(x: 838, y: S - 402)); sleigh.line(to: NSPoint(x: 834, y: S - 392)); sleigh.line(to: NSPoint(x: 810, y: S - 392)); sleigh.close(); sleigh.fill()
col(0xFFC857).setFill(); R(810, 396, 28, 2.6).fill()
oval(826, 392, 6.0, col(0xF0624F))
dot(826, 386, 4.4, col(0xF2C29C)); oval(826, 390, 4.0, col(0xF7EFDD))
oval(848, 398, 4.6, col(0xB5703E)); oval(853, 394, 2.6, col(0xB5703E)); dot(855, 393.5, 1.4, col(0xF0624F))
stroke(NSBezierPath(rect: R(840, 396, 12, 1.3)), col(0xD79B2E), 1.3)
// Sparkling snowflakes in the mini sky.
snowflake(900, 398, 5.0, col(0xF7EFDD, 0.6), 1.2)
snowflake(940, 420, 4.2, col(0x7FD4F0, 0.65), 1.1)
snowflake(776, 482, 4.0, col(0xF7EFDD, 0.5), 1.1)

// ---------------------------------------------------------------------------
// Lower control field: group keys, pads, knobs, transport
// ---------------------------------------------------------------------------
let groupLetters = ["A", "B", "C", "D"]
let padLabels = [["7", "8", "9"], ["4", "5", "6"], ["1", "2", "3"], [".", "0", "enter"]]
let rowTops = [592.0, 670.0, 748.0, 826.0]

for row in 0..<4 {
  // Snow-ivory group key with holly-green filigree and berry-red capital.
  let gx = 150.0, gw = 64.0, gh = 68.0, gt = rowTops[row]
  let gKey = rr(gx, gt, gw, gh, 10)
  fillGradient(gKey, [col(0xFFFFFDF7), col(0xF6EDDD), col(0xE5D8BC)], angle: -70)
  stroke(gKey, row == 0 ? col(0xFFC857) : col(0x2E7A58), row == 0 ? 3.2 : 1.8)
  NSGraphicsContext.saveGraphicsState()
  gKey.addClip()
  let cx = gx + gw / 2.0
  func filigree(_ sign: Double) {
    func pt(_ x: Double, _ y: Double) -> NSPoint {
      NSPoint(x: cx + sign * x, y: S - (gt + y))
    }
    let top = NSBezierPath()
    top.move(to: pt(-11, 22))
    top.curve(to: pt(-12, 10), controlPoint1: pt(-18, 21), controlPoint2: pt(-26, 17))
    top.curve(to: pt(-10, 13), controlPoint1: pt(-26, 6), controlPoint2: pt(-17, 5))
    stroke(top, col(0x2E7A58, 0.92), 1.5)
    let bottom = NSBezierPath()
    bottom.move(to: pt(-11, 46))
    bottom.curve(to: pt(-12, 58), controlPoint1: pt(-18, 47), controlPoint2: pt(-26, 51))
    bottom.curve(to: pt(-10, 55), controlPoint1: pt(-26, 62), controlPoint2: pt(-17, 63))
    stroke(bottom, col(0x2E7A58, 0.92), 1.5)
    let leaf = NSBezierPath()
    leaf.move(to: pt(-27, 34))
    leaf.curve(to: pt(-17, 34), controlPoint1: pt(-23, 31), controlPoint2: pt(-20, 31))
    leaf.curve(to: pt(-27, 34), controlPoint1: pt(-20, 37), controlPoint2: pt(-23, 37))
    col(0x2E7A58, 0.18).setFill(); leaf.fill()
    stroke(leaf, col(0x2E7A58, 0.92), 1.4)
    col(0xD64238, 0.95).setFill()
    NSBezierPath(ovalIn: R(cx + sign * 24 - 1.6, gt + 4.5 - 1.6, 3.2, 3.2)).fill()
    NSBezierPath(ovalIn: R(cx + sign * 24 - 1.6, gt + 61.5 - 1.6, 3.2, 3.2)).fill()
  }
  filigree(-1)
  filigree(1)
  NSGraphicsContext.restoreGraphicsState()

  let initial = groupLetters[row]
  let baseFont = NSFont(name: "BarlowCondensed-SemiBold", size: 54) ?? NSFont.boldSystemFont(ofSize: 46)
  let baseAttr = NSAttributedString(string: initial, attributes: [.font: baseFont])
  let baseSize = baseAttr.size()
  let fitScale = min((gw - 20.0) / baseSize.width, (gh - 22.0) / baseSize.height)
  let fittedFont = NSFont(name: "BarlowCondensed-SemiBold", size: 54.0 * fitScale) ?? baseFont
  let fitted = NSAttributedString(string: initial, attributes: [.font: fittedFont, .foregroundColor: col(0xC92F2B)])
  let fsz = fitted.size()
  let fx = gx + (gw - fsz.width) / 2.0
  let fy = S - (gt + (gh - fsz.height) / 2.0) - fsz.height + 2.0
  fitted.draw(at: NSPoint(x: fx, y: fy))

  for c in 0..<3 {
    let px = 224.0 + Double(c) * 134.0, pw = 124.0, ph = 68.0, pt = rowTops[row]
    let lit = (row == 0 && c == 2)
    let pad = rr(px, pt, pw, ph, 10)
    fillGradient(pad, lit ? [col(0x5E2A20), col(0x3A1712), col(0x24100C)] : [col(0x28493D), col(0x19342B), col(0x10241D)], angle: -60)
    stroke(pad, lit ? col(0xFFC857) : col(0x07140F), lit ? 2.6 : 2.0)
    col(0xFFFFFF, lit ? 0.22 : 0.12).setFill()
    R(px + 12, pt + 4, pw - 24, 3).fill()
    let label = padLabels[row][c]
    text(label, font: "BarlowCondensed-SemiBold", size: label == "enter" ? 22 : 30,
         color: lit ? col(0xF7EFDD) : col(0xF7EFDD, 0.88), x: px + 10, top: pt + 5)
    oval(px + pw - 15, pt + 15, 6.0, lit ? col(0xFFD166) : col(0x3B5E4E))
  }
}

// Knobs X (berry) / Y (fir green) with snow captions.
text("knob x", font: "BarlowCondensed-SemiBold", size: 25, color: col(0xF6EDDD, 0.92), x: 646, top: 560, width: 112, align: .center)
text("knob y", font: "BarlowCondensed-SemiBold", size: 25, color: col(0xF6EDDD, 0.92), x: 786, top: 560, width: 112, align: .center)

func knob(cx: Double, cyTop: Double, radius: Double, outer: [NSColor], inner: [NSColor], notch: NSColor, notchAngle: Double) {
  NSGraphicsContext.saveGraphicsState()
  shadow(col(0x000000, 0.42), blur: 20, dyTop: 11).set()
  outer[2].setFill()
  NSBezierPath(ovalIn: R(cx - radius, cyTop - radius, radius * 2, radius * 2)).fill()
  NSGraphicsContext.restoreGraphicsState()
  let outerPath = NSBezierPath(ovalIn: R(cx - radius, cyTop - radius, radius * 2, radius * 2))
  fillGradient(outerPath, outer, angle: -58)
  NSGraphicsContext.saveGraphicsState()
  outerPath.addClip()
  let ir = radius * 0.54
  let capTop = cyTop - radius * 0.10
  let capCenterY = S - capTop
  NSGraphicsContext.saveGraphicsState()
  shadow(col(0x000000, 0.38), blur: 9, dx: 2, dyTop: 6).set()
  col(0x000000, 0.65).setFill()
  NSBezierPath(ovalIn: R(cx - ir + 2, capTop - ir + 5, ir * 2, ir * 2)).fill()
  NSGraphicsContext.restoreGraphicsState()
  let capPath = NSBezierPath(ovalIn: R(cx - ir, capTop - ir, ir * 2, ir * 2))
  fillGradient(capPath, inner, angle: -62)
  let capHighlight = NSBezierPath()
  capHighlight.appendArc(withCenter: NSPoint(x: cx, y: capCenterY), radius: ir - 2.4,
                         startAngle: 62, endAngle: 168, clockwise: false)
  stroke(capHighlight, col(0xFFFFFF, 0.28), 2.2)
  stroke(capPath, col(0x000000, 0.10), 1.2)
  NSGraphicsContext.saveGraphicsState()
  let tr = NSAffineTransform()
  tr.translateX(by: CGFloat(cx), yBy: capCenterY)
  tr.rotate(byDegrees: CGFloat(notchAngle))
  tr.concat()
  let np = NSBezierPath(roundedRect: NSRect(x: -ir * 0.09, y: ir * 0.16, width: ir * 0.18, height: ir * 0.64),
                        xRadius: ir * 0.09, yRadius: ir * 0.09)
  notch.setFill(); np.fill()
  NSGraphicsContext.restoreGraphicsState()
  NSGraphicsContext.restoreGraphicsState()
  let outerRim = NSBezierPath(ovalIn: R(cx - radius + 1, cyTop - radius + 1, radius * 2 - 2, radius * 2 - 2))
  stroke(outerRim, col(0x000000, 0.12), 1.5)
}

knob(cx: 702, cyTop: 668, radius: 50, outer: [col(0xF3643C), col(0xD64238), col(0x9E2A20)],
     inner: [col(0xFF7A52), col(0xE85343), col(0xB23118)], notch: col(0xF7EFDD), notchAngle: -32)
knob(cx: 842, cyTop: 662, radius: 44, outer: [col(0x4F9D79), col(0x2A6B52), col(0x133B2C)],
     inner: [col(0x60B08C), col(0x2A6B52), col(0x163F30)], notch: col(0xF7EFDD, 0.9), notchAngle: 24)

func transportKey(_ x: Double, _ top: Double, _ w: Double, _ h: Double, _ base: UInt32, _ label: String) {
  let key = rr(x, top, w, h, 14)
  NSGraphicsContext.saveGraphicsState()
  shadow(col(0x000000, 0.38), blur: 8, dyTop: 5).set()
  fillGradient(key, [col(base).blended(withFraction: 0.08, of: .white)!, col(base), col(base).blended(withFraction: 0.30, of: .black)!], angle: -90)
  NSGraphicsContext.restoreGraphicsState()
  stroke(key, base == 0xD64238 ? col(0x701C0E) : col(0x0C2A20), 2.2)
  let f = NSFont(name: "BarlowCondensed-SemiBold", size: 35) ?? NSFont.boldSystemFont(ofSize: 30)
  let sz = NSAttributedString(string: label, attributes: [.font: f]).size()
  text(label, font: "BarlowCondensed-SemiBold", size: 35, color: col(0xF7EFDD),
       x: x, top: top + (h - sz.height) / 2 - 2, width: w, align: .center,
       shadow: shadow(col(0x000000, 0.32), blur: 2, dyTop: 2))
}
transportKey(626, 752, 146, 84, 0x1E5A45, "play")
transportKey(784, 752, 146, 84, 0xD64238, "rec")

// Fader slot with miniature red thumb (echoes the hardware fader).
let slot = rr(626, 878, 290, 12, 6)
fillGradient(slot, [col(0x07120E), col(0x0D1B16)])
stroke(slot, col(0x000000, 0.5), 1.5)
fillGradient(rr(884, 864, 34, 40, 12), [col(0xF5886C), col(0xD64238), col(0x8A241F)])
stroke(rr(884, 864, 34, 40, 12), col(0x4A1210, 0.8), 1.5)

NSGraphicsContext.restoreGraphicsState() // end shell clip

// Gold edge highlight and border.
stroke(shell, col(0xFFC857, 0.25), 3.0)
stroke(NSBezierPath(roundedRect: R(66, 66, 892, 892), xRadius: 196, yRadius: 196), col(0xC9963F, 0.65), 3.5)

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else {
  fatalError("failed to encode icon PNG")
}

let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("noel_icon_\(UUID().uuidString)")
let iconset = tmpDir.appendingPathComponent("AppIcon.iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
let base = tmpDir.appendingPathComponent("base_1024.png")
try png.write(to: base)

let specs: [(String, Int)] = [
  ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
  ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
  ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
  ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
  ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
]
for (name, px) in specs {
  let dest = iconset.appendingPathComponent(name)
  let p = Process()
  p.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
  p.arguments = ["-z", "\(px)", "\(px)", base.path, "--out", dest.path]
  p.standardOutput = Pipe()
  p.standardError = Pipe()
  try p.run()
  p.waitUntilExit()
}
let outURL = URL(fileURLWithPath: outputPath)
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", outputPath]
try iconutil.run()
iconutil.waitUntilExit()
try? FileManager.default.removeItem(at: tmpDir)
print("icon written: \(outputPath)")
