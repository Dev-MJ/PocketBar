import Cocoa

/// One reversible timeline for the status icons and the popover. The status
/// item stays fixed so the second click always hits the same button.
final class BarTransition {
  var iconDelay: CGFloat = 0
  var onProgress: ((CGFloat) -> Void)?
  private var timer: Timer?
  private var progress: CGFloat = 0
  private var icons: [NSView] = []
  private weak var popover: NSWindow?
  private weak var content: NSView?

  func attach(strip: NSPanel?, content: NSView?, initiallyOpen: Bool = false) {
    icons = strip?.contentView?.subviews.sorted { $0.frame.midX > $1.frame.midX } ?? []
    for icon in icons { icon.wantsLayer = true }
    self.content = content
    popover = content?.window
    content?.wantsLayer = true
    progress = initiallyOpen ? 1 : 0
  }

  func run(opening: Bool, completion: @escaping () -> Void = {}) {
    timer?.invalidate()
    timer = nil
    let start = progress
    let end: CGFloat = opening ? 1 : 0
    let duration = (opening ? 0.23 : 0.17) * abs(end - start)
    guard duration > 0.01, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
      apply(end)
      completion()
      return
    }
    apply(start)
    let began = CACurrentMediaTime()
    let tick = Timer(timeInterval: 1.0 / 90, repeats: true) { [weak self] tick in
      guard let self else {
        tick.invalidate()
        return
      }
      let t = min(1, (CACurrentMediaTime() - began) / duration)
      self.apply(start + (end - start) * t)
      if t >= 1 {
        tick.invalidate()
        self.timer = nil
        completion()
      }
    }
    timer = tick
    RunLoop.main.add(tick, forMode: .common)
  }

  private func apply(_ amount: CGFloat) {
    progress = amount
    onProgress?(amount)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    // The rightmost icon leads when opening and leaves last on close.
    let stagger: CGFloat = icons.count > 1 ? 0.42 : 0
    for (i, icon) in icons.enumerated() {
      let offset = stagger * CGFloat(i) / CGFloat(max(1, icons.count - 1))
      let travel = max(0, (amount - iconDelay) / (1 - iconDelay))
      let fraction = min(1, max(0, (travel - offset) / (1 - stagger)))
      let visible = 1 - pow(1 - fraction, 2)
      icon.alphaValue = visible
      icon.layer?.setAffineTransform(CGAffineTransform(translationX: 7 * (1 - visible), y: 0))
    }
    let opacity = amount * amount * (3 - 2 * amount)
    popover?.alphaValue = opacity
    if let content, let layer = content.layer {
      let dy = (content.isFlipped ? -1.0 : 1.0) * 8 * pow(1 - amount, 2)
      layer.setAffineTransform(CGAffineTransform(translationX: 0, y: dy))
    }
    CATransaction.commit()
  }

  func reset() {
    timer?.invalidate()
    timer = nil
    apply(1)
    icons.removeAll()
    popover = nil
    content = nil
    progress = 0
  }
}
