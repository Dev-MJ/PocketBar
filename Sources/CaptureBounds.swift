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

  // Only treat spacerEdge as an active constraint when the spacer actually sits
  // between leftBoundary and the pocket on the same screen. If MenuBarAgent pushed
  // the spacer behind a notch or onto another display, fall back to the free space
  // between leftBoundary and the pocket itself and reserve inline space on toggle.
  static func inlineBudget(
    screenWidth: CGFloat, right: CGFloat, leftBoundary: CGFloat, spacerEdge: CGFloat?
  ) -> (budget: CGFloat, reserveSpace: Bool) {
    let validSpacer: CGFloat? = spacerEdge.flatMap { edge in
      edge > leftBoundary && edge <= right + 1 ? edge : nil
    }
    let effectiveRight = validSpacer ?? right
    let available = max(0, effectiveRight - leftBoundary)
    let budget = min(480, screenWidth * 0.28, available)
    let reserveSpace = validSpacer == nil || abs(effectiveRight - right) > 1
    return (budget, reserveSpace)
  }
}
