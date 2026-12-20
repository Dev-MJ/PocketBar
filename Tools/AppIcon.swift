// Generate the native macOS icon set with:
// swift Tools/AppIcon.swift && iconutil -c icns build/PocketBar.iconset -o Resources/PocketBar.icns
import Cocoa

let output = URL(fileURLWithPath: "build/PocketBar.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
  CGColor(
    colorSpace: rgb,
    components: [
      CGFloat(hex >> 16) / 255,
      CGFloat(hex >> 8 & 255) / 255, CGFloat(hex & 255) / 255, alpha,
    ])!
}

func render(_ pixels: Int) -> CGImage {
  let c = CGContext(
    data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
    bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  let scale = CGFloat(pixels) / 1024
  c.translateBy(x: 0, y: CGFloat(pixels))
  c.scaleBy(x: scale, y: -scale)
  let tile = CGMutablePath()
  tile.move(to: CGPoint(x: 512, y: 100))
  for i in 0..<4 {
    let t = CGAffineTransform(translationX: 512, y: 512)
      .rotated(by: CGFloat(i) * .pi / 2)
    tile.addLine(to: CGPoint(x: 125, y: -412).applying(t))
    tile.addCurve(
      to: CGPoint(x: 412, y: -125).applying(t),
      control1: CGPoint(x: 340, y: -412).applying(t),
      control2: CGPoint(x: 412, y: -340).applying(t))
  }
  tile.closeSubpath()
  c.saveGState()
  c.setShadow(
    offset: CGSize(width: 0, height: -12 * scale), blur: 24 * scale, color: color(0x001134, 0.32))
  c.addPath(tile)
  c.setFillColor(color(0x0041dd))
  c.fillPath()
  c.restoreGState()
  c.addPath(tile)
  c.clip()
  let base = CGGradient(
    colorsSpace: rgb,
    colors: [
      color(0x26adff), color(0x056cff),
      color(0x003fe4), color(0x001da9),
    ] as CFArray, locations: [0, 0.37, 0.69, 1])!
  c.drawLinearGradient(
    base, start: CGPoint(x: 290, y: 92), end: CGPoint(x: 700, y: 955),
    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
  let rim = CGGradient(
    colorsSpace: rgb,
    colors: [color(0xffffff, 0.55), color(0xffffff, 0.04), color(0x00147f, 0.4)] as CFArray,
    locations: [0, 0.38, 1])!
  c.saveGState()
  c.addPath(tile)
  c.setLineWidth(12)
  c.replacePathWithStrokedPath()
  c.clip()
  c.drawLinearGradient(
    rim, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
  c.restoreGState()
  let small = pixels <= 32
  let mark = CGMutablePath()
  mark.move(to: CGPoint(x: 266, y: 430))
  mark.addQuadCurve(to: CGPoint(x: 289, y: 408), control: CGPoint(x: 266, y: 406))
  mark.addQuadCurve(to: CGPoint(x: 735, y: 408), control: CGPoint(x: 512, y: 429))
  mark.addQuadCurve(to: CGPoint(x: 758, y: 430), control: CGPoint(x: 758, y: 406))
  mark.addLine(to: CGPoint(x: 758, y: 644))
  mark.addQuadCurve(to: CGPoint(x: 723, y: 697), control: CGPoint(x: 758, y: 681))
  mark.addLine(to: CGPoint(x: 536, y: 784))
  mark.addQuadCurve(to: CGPoint(x: 488, y: 784), control: CGPoint(x: 512, y: 796))
  mark.addLine(to: CGPoint(x: 301, y: 697))
  mark.addQuadCurve(to: CGPoint(x: 266, y: 644), control: CGPoint(x: 266, y: 681))
  mark.closeSubpath()
  c.setShadow(
    offset: CGSize(width: 0, height: -9 * scale), blur: 14 * scale, color: color(0x001274, 0.35))
  c.setStrokeColor(color(0xffffff))
  c.setLineWidth(small ? 56 : 40)
  c.addPath(mark)
  c.strokePath()
  c.setFillColor(color(0xffffff))
  let radius: CGFloat = small ? 50 : 44
  for x in [380, 512, 644] {
    let y: CGFloat = (small ? 294 : 321) - (x == 512 ? 9 : 0)
    c.fillEllipse(
      in: CGRect(x: CGFloat(x) - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
  }
  return c.makeImage()!
}

for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let icon = NSBitmapImageRep(cgImage: render(size * scale))
    let suffix = scale == 1 ? "" : "@2x"
    let path = output.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
    try icon.representation(using: .png, properties: [:])!.write(to: path)
  }
}
