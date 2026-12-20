import Cocoa

/// A monochrome template, tinted by the system for the current menu bar.
final class PocketIcon {
  private static let frames = (0...30).map { draw(progress: CGFloat($0) / 30) }
  private let motion = BarTransition()
  private var target: Bool?

  func setExpanded(_ expanded: Bool, on button: NSStatusBarButton) {
    guard target != expanded else { return }
    if target == nil {
      motion.attach(strip: nil, content: nil, initiallyOpen: expanded)
      motion.onProgress = { [weak button] progress in
        let index = Int((progress * CGFloat(Self.frames.count - 1)).rounded())
        if button?.image !== Self.frames[index] { button?.image = Self.frames[index] }
      }
    }
    target = expanded
    motion.run(opening: expanded)
  }

  private static func draw(progress: CGFloat) -> NSImage {
    let image = NSImage(size: NSSize(width: 19, height: 19), flipped: false) { _ in
      guard let c = NSGraphicsContext.current?.cgContext else { return false }
      c.setStrokeColor(NSColor.black.cgColor)
      c.setLineWidth(1.6)
      c.setLineJoin(.round)
      c.move(to: CGPoint(x: 2, y: 12.5))
      c.addQuadCurve(to: CGPoint(x: 3, y: 13.5), control: CGPoint(x: 2, y: 13.6))
      c.addQuadCurve(to: CGPoint(x: 16, y: 13.5), control: CGPoint(x: 9.5, y: 12.9))
      c.addQuadCurve(to: CGPoint(x: 17, y: 12.5), control: CGPoint(x: 17, y: 13.6))
      c.addLine(to: CGPoint(x: 17, y: 6))
      c.addQuadCurve(to: CGPoint(x: 16, y: 4.5), control: CGPoint(x: 17, y: 5))
      c.addLine(to: CGPoint(x: 10.25, y: 1.8))
      c.addQuadCurve(to: CGPoint(x: 8.75, y: 1.8), control: CGPoint(x: 9.5, y: 1.45))
      c.addLine(to: CGPoint(x: 3, y: 4.5))
      c.addQuadCurve(to: CGPoint(x: 2, y: 6), control: CGPoint(x: 2, y: 5))
      c.closePath()
      c.strokePath()

      c.setFillColor(NSColor.black.cgColor)
      for i in 0..<3 {
        let t = min(1, max(0, (progress - CGFloat(i) * 0.11) / 0.78))
        let lift = t * t * (3 - 2 * t)
        let x = 13.75 - CGFloat(i) * 4.25
        let y = 8.5 + lift * (i == 1 ? 8.75 : 8.25)
        let dot = CGRect(x: x - 1.35, y: y - 1.35, width: 2.7, height: 2.7)
        // A transparent halo separates each dot from the rim as it passes.
        c.setBlendMode(.clear)
        c.fillEllipse(in: dot.insetBy(dx: -0.65, dy: -0.65))
        c.setBlendMode(.normal)
        c.fillEllipse(in: dot)
      }
      return true
    }
    image.isTemplate = true
    return image
  }
}
