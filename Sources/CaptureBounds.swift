import CoreGraphics

enum CaptureBounds {
  struct DividerPlan: Equatable {
    let count: Int
    let length: CGFloat
  }

  static func dividerPlan(
    _ screens: [(width: CGFloat, notchRight: CGFloat?)],
    rightOccupied: CGFloat = 64
  ) -> DividerPlan {
    // MenuBarAgent mirrors every status item on every display. Keep each slot
    // inside the narrowest screen's remaining room to the left of right-side
    // items (and below the half-width limit) so the pocket and clock stay visible.
    let occupied = max(64, rightOccupied)
    let caps = screens.map { screen -> CGFloat in
      let half = screen.width / 2
      guard let notch = screen.notchRight else { return min(half, max(32, screen.width - occupied)) }
      // If right-side items already extend past the notch (active on a wider display),
      // keep each slot compact enough to leave the notched display's system area clear.
      let room = occupied < notch ? notch - occupied : max(180, notch - 540)
      return min(half, room)
    }
    let slot = max(32, floor((caps.min() ?? 720) - 24))
    let span = screens.map { $0.notchRight ?? $0.width }.max() ?? 1440
    // Leave 64pt of shrinkage headroom in case right-side items narrow later.
    let needed = max(slot, span - max(64, occupied - 64))
    return DividerPlan(count: max(1, min(48, Int(ceil(needed / slot)))), length: slot - 16)
  }

  static func adjacent(_ frames: [CGRect], before toggle: CGRect) -> Bool {
    let sorted = frames.sorted { $0.minX < $1.minX }
    guard !sorted.isEmpty, !toggle.isEmpty, sorted.allSatisfy({
      !$0.isEmpty && abs($0.minY - toggle.minY) <= 2 && $0.maxX <= toggle.minX + 1
    }) else { return false }
    return zip(sorted, sorted.dropFirst()).allSatisfy { (-1...4).contains($1.minX - $0.maxX) }
  }

  // The notch's safe area can be shorter than the menu bar. Check horizontal
  // clearance on the same row and reject hidden bars and occupied slots.
  static func hiddenPocket(
    in area: CGRect, items: [(frame: CGRect, pocket: Bool, visible: Bool)]
  ) -> CGRect? {
    let row = items.filter {
      $0.frame.maxY == area.maxY && $0.frame.minX >= area.minX && $0.frame.maxX <= area.maxX
    }
    let shown = row.filter(\.visible)
    guard !shown.isEmpty, !shown.contains(where: \.pocket),
      let slot = row.first(where: \.pocket)?.frame,
      !items.contains(where: { $0.visible && $0.frame.intersects(slot) })
    else { return nil }
    return slot
  }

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

  // An item directly left of │ can have an AXFrame whose right edge overhangs
  // the divider's 8pt system padding by a few points. Allow that overhang while
  // clipping the crop to area so │ is never sampled and notch-hidden items stay excluded.
  static func capturableRect(_ rect: CGRect, in area: CGRect) -> CGRect? {
    guard !area.isNull, !area.isEmpty, !rect.isNull, !rect.isEmpty,
      rect.minX >= area.minX, rect.minY >= area.minY, rect.maxY <= area.maxY,
      rect.maxX <= area.maxX + 8
    else { return nil }
    let clipped = rect.intersection(area)
    guard !clipped.isNull, !clipped.isEmpty else { return nil }
    return clipped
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

  // On a notched display, widening the toggle slot when another status item sits
  // between the divider and PocketBar causes MenuBarAgent to relocate PocketBar
  // to the left of that item. Overflow to the popover instead. On external
  // displays, keep the widened slot within the narrowest notched display's room.
  static func effectiveInlineBudget(
    layout: (budget: CGFloat, reserveSpace: Bool),
    onNotchedScreen: Bool,
    narrowestNotchRightWidth: CGFloat?,
    rightOffsetFromScreenEnd: CGFloat
  ) -> CGFloat {
    guard layout.reserveSpace else { return layout.budget }
    if onNotchedScreen { return 0 }
    return max(
      0, min(layout.budget, (narrowestNotchRightWidth ?? .infinity) - rightOffsetFromScreenEnd))
  }
}
