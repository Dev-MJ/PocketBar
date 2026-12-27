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

  // AX may retain the frames of items hidden behind the camera housing.
  // Keep them in the list, but never sample outside the usable status area.
  static func captureArea(menu: CGRect, rightArea: CGRect?, dividerX: CGFloat) -> CGRect {
    let left = max(menu.minX, rightArea?.minX ?? menu.minX)
    let right = min(menu.maxX, rightArea?.maxX ?? menu.maxX, dividerX)
    guard right > left else { return .null }
    return CGRect(x: left, y: menu.minY, width: right - left, height: menu.height)
  }

  static let statusSlotPadding: CGFloat = 16

  enum DividerState: Equatable {
    case aligned
    case markerRightOfToggle
    case spacerSeparated
    case uninitialized
  }

  // MenuBarAgent discards any single NSStatusItem whose total slot width
  // (length + 16pt padding) exceeds half the display width, and a notch display
  // further constrains items to auxiliaryTopRightArea. Keep each spacer safely
  // inside both caps so two adjacent spacers always overflow without being
  // independently dropped.
  static func spacerLength(screenWidth: CGFloat, rightWidth: CGFloat? = nil) -> CGFloat {
    let halfCap = floor(screenWidth * 0.5) - 24
    let notchCap = rightWidth.map { floor($0) - 24 } ?? halfCap
    let slotCap = min(halfCap, notchCap)
    return max(120, slotCap - statusSlotPadding)
  }

  // Two spacers are required whenever one safe-width spacer cannot reach the
  // display's fixed left boundary (notch right edge or screen left edge).
  static func needsSecondSpacer(
    markerMaxX: CGFloat, screenMinX: CGFloat, rightAreaMinX: CGFloat?, singleSlot: CGFloat
  ) -> Bool {
    let hardLeft = rightAreaMinX ?? screenMinX
    return markerMaxX - hardLeft >= singleSlot - 32
  }

  // Detect whether marker and spacer are directly adjacent (in either order)
  // and positioned to the left of toggle on the same menu bar. Any gap > 4pt
  // indicates another status item is trapped between them and would be pushed
  // far to the left when folding.
  static func dividerState(marker: CGRect, spacer: CGRect, toggle: CGRect) -> DividerState {
    guard marker.width > 0, spacer.width > 0, toggle.width > 0,
      marker.height > 0, spacer.height > 0, toggle.height > 0
    else { return .uninitialized }
    guard abs(marker.minY - toggle.minY) <= 2, marker.maxX <= toggle.minX + 1 else {
      return .markerRightOfToggle
    }
    guard abs(spacer.minY - marker.minY) <= 2, spacer.maxX <= toggle.minX + 1 else {
      return .spacerSeparated
    }
    let gap = max(spacer.minX - marker.maxX, marker.minX - spacer.maxX)
    guard gap >= -1 else { return .uninitialized }
    return gap <= 4 ? .aligned : .spacerSeparated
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
