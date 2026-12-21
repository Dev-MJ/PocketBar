import CoreGraphics

enum CaptureBounds {
  // Only the system status window determines the height. AX rectangles from
  // other apps may be stale or overlap content below the menu bar.
  static func menuBar(screen: CGRect, primaryTop: CGFloat, slot: CGRect) -> CGRect? {
    guard slot.height > 0, slot.height <= 64, slot.maxY == screen.maxY,
      screen.contains(slot)
    else { return nil }
    return CGRect(
      x: screen.minX, y: primaryTop - screen.maxY, width: screen.width, height: slot.height)
  }

  static func strip(for items: [CGRect], in menu: CGRect) -> CGRect? {
    guard menu.height <= 64, !menu.isEmpty else { return nil }
    let result = items.reduce(CGRect.null) { $0.union($1.intersection(menu)) }
    guard !result.isNull, !result.isEmpty else { return nil }
    return result.integral.intersection(menu)
  }
}
