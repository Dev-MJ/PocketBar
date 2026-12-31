import CoreGraphics

enum CaptureBounds {
  struct DividerPlan: Equatable {
    let count: Int
    let length: CGFloat
  }

  // Exceeding every display width makes MenuBarAgent treat the single divider
  // as an off-screen barrier on all mirrored menu bars (notched, wide, and
  // mixed-size) without displacing right-side items or spawning extra spacers.
  static let collapsedDividerLength: CGFloat = 10000

  static func dividerPlan(
    _ screens: [(width: CGFloat, notchRight: CGFloat?)],
    rightOccupied: CGFloat = 64
  ) -> DividerPlan {
    DividerPlan(count: 1, length: collapsedDividerLength)
  }

  // On macOS 27 MenuBarAgent may discard an individual slot wider than
  // half the display. Size every slot for the smallest menu bar.
  static func splitDividerPlan(_ screens: [(width: CGFloat, notchRight: CGFloat?)]) -> DividerPlan {
    let cap = screens.map { min($0.width / 2, $0.notchRight ?? $0.width) }.min() ?? 720
    let slot = max(48, floor(cap) - 24)
    let span = screens.map { $0.notchRight ?? $0.width }.max() ?? 1440
    return .init(count: max(2, min(24, Int(ceil((span - 80) / slot)))), length: slot - 16)
  }

  // AppKit's screen coordinates grow upwards. ScreenCaptureKit measures
  // downwards from the primary display, even on a display above it.
  static func foldRegion(screen: CGRect, primaryTop: CGFloat, height: CGFloat,
    rightArea: CGRect?, leftmost: CGFloat) -> (frame: CGRect, source: CGRect)? {
    guard height > 0, height <= 64, height <= screen.height else { return nil }
    let left = max(screen.minX, rightArea?.minX ?? floor(leftmost - screen.width / 2 - 48))
    let right = min(screen.maxX, rightArea?.maxX ?? screen.maxX)
    guard right > left else { return nil }
    let frame = CGRect(x: left, y: screen.maxY - height, width: right - left, height: height)
    return (frame, CGRect(x: left, y: primaryTop - screen.maxY, width: frame.width, height: height))
  }

  // A notched row can push a hidden item to the right of the pocket.
  // Cover its former slot too, leaving the indicators to its right live.
  static func activationRegion(in row: CGRect, pocketX: CGFloat, pocketWidth: CGFloat,
    hiddenWidth: CGFloat, notched: Bool) -> CGRect? {
    let edge = floor(pocketX - pocketWidth / 2)
    let left = max(row.minX, edge - hiddenWidth)
    let right = min(row.maxX, edge + (notched ? pocketWidth : 0))
    guard right > left else { return nil }
    return CGRect(x: left, y: row.minY, width: right - left, height: row.height)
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
  // When MenuBarAgent hides Pocket (and an adjacent wide item) behind the notch,
  // place the pocket flush left of the leftmost visible item if room remains
  // between the notch edge and that item.
  static func hiddenPocket(
    in area: CGRect, items: [(frame: CGRect, pocket: Bool, visible: Bool)],
    screenMinX: CGFloat? = nil
  ) -> CGRect? {
    let row = items.filter {
      $0.frame.maxY == area.maxY && $0.frame.minX >= area.minX && $0.frame.maxX <= area.maxX
    }
    let shown = row.filter(\.visible)
    guard !shown.isEmpty, !shown.contains(where: \.pocket) else { return nil }
    if let slot = row.first(where: \.pocket)?.frame,
      !items.contains(where: { $0.visible && $0.frame.intersects(slot) })
    {
      return slot
    }
    let minX = screenMinX ?? -CGFloat.greatestFiniteMagnitude
    guard let hidden = items.first(where: {
      $0.pocket && !$0.visible && $0.frame.maxY == area.maxY
        && $0.frame.minX >= minX && $0.frame.minX < area.minX && $0.frame.maxX <= area.maxX
    })?.frame,
      let leftmost = shown.map(\.frame.minX).min()
    else { return nil }
    let fallback = CGRect(
      x: leftmost - hidden.width, y: hidden.minY,
      width: hidden.width, height: hidden.height)
    guard fallback.minX >= area.minX,
      !items.contains(where: { $0.visible && $0.frame.intersects(fallback) })
    else { return nil }
    return fallback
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
  // between leftBoundary and the pocket on the same screen. When valid, the area
  // immediately left of `validSpacer` is already empty so we anchor the inline bar
  // there without widening `toggle` (even if an always-visible item sits between
  // the divider and Pocket). Only widen `toggle` when no valid spacer exists here.
  static func inlineBudget(
    screenWidth: CGFloat, right: CGFloat, leftBoundary: CGFloat, spacerEdge: CGFloat?
  ) -> (budget: CGFloat, reserveSpace: Bool, anchorRight: CGFloat) {
    let validSpacer: CGFloat? = spacerEdge.flatMap { edge in
      edge > leftBoundary && edge <= right + 1 ? edge : nil
    }
    let anchorRight = validSpacer ?? right
    let available = max(0, anchorRight - leftBoundary)
    let budget = min(480, screenWidth * 0.28, available)
    let reserveSpace = validSpacer == nil
    return (budget, reserveSpace, anchorRight)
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

  struct MirrorSlot: Equatable {
    let bundleID: String
    let frame: CGRect
  }

  struct AXCandidate: Equatable {
    let index: Int
    let bundleID: String
    let rect: CGRect
  }

  struct MatchedMirrorSlot: Equatable {
    let index: Int
    let captureRect: CGRect
  }

  // Locate PocketBar's divider + pocket pair on an unnotched mirrored menu bar
  // (allowing always-visible items between divider and pocket) and return all
  // on-screen status item windows strictly to the left of the divider.
  static func mirrorSlotsBeforeBoundary(
    windows: [MirrorSlot], pocketBundleID: String, dividerWidth: CGFloat, pocketWidth: CGFloat
  ) -> (boundaryX: CGFloat, boundaryHeight: CGFloat, slots: [MirrorSlot])? {
    let sorted = windows.sorted { $0.frame.minX < $1.frame.minX }
    guard sorted.count >= 2 else { return nil }
    guard
      let pocketIndex = sorted.lastIndex(where: { p in
        (p.bundleID == pocketBundleID || p.bundleID == "Pocket")
          && abs(p.frame.width - pocketWidth) <= 2
      }),
      pocketIndex > 0,
      let boundary = sorted[..<pocketIndex].last(where: { b in
        (b.bundleID == pocketBundleID || b.bundleID == "Boundary")
          && abs(b.frame.width - dividerWidth) <= 2
      })
    else { return nil }
    let left = sorted.filter { $0.frame.maxX <= boundary.frame.minX + 1 }
    return (boundary.frame.minX, boundary.frame.height, left)
  }

  // Match an unnotched mirror display's left-of-divider status windows back to
  // the active display's AX status items. This recovers items that macOS 26
  // MenuBarAgent temporarily reorders to the right of a notch-obscured divider.
  static func matchMirrorSlots(
    _ slots: [MirrorSlot], to candidates: [AXCandidate], dividerX: CGFloat
  ) -> [MatchedMirrorSlot] {
    var used = Set<Int>()
    var matched = [MatchedMirrorSlot]()
    let systemBundles: Set<String> = ["com.apple.controlcenter", "com.apple.systemuiserver"]
    for slot in slots {
      let pool = candidates.filter { candidate in
        guard !used.contains(candidate.index) else { return false }
        if slot.bundleID.isEmpty {
          return systemBundles.contains(candidate.bundleID)
        }
        return candidate.bundleID == slot.bundleID
      }
      guard !pool.isEmpty else { continue }
      let pick: AXCandidate?
      if pool.count == 1 {
        pick = pool[0]
      } else {
        let leftPool = pool.filter { $0.rect.minX < dividerX }
        if !leftPool.isEmpty {
          pick = leftPool.min { a, b in
            let da = abs(a.rect.width - slot.frame.width)
            let db = abs(b.rect.width - slot.frame.width)
            return da != db ? da < db : a.rect.minX < b.rect.minX
          }
        } else {
          let best = pool.min { a, b in
            let da = abs(a.rect.width - slot.frame.width)
            let db = abs(b.rect.width - slot.frame.width)
            return da != db ? da < db : a.rect.minX < b.rect.minX
          }
          pick = best.flatMap { abs($0.rect.width - slot.frame.width) <= 20 ? $0 : nil }
        }
      }
      guard let chosen = pick else { continue }
      used.insert(chosen.index)
      let targetW = min(slot.frame.width, max(20, chosen.rect.width))
      let targetH = min(slot.frame.height, max(20, chosen.rect.height))
      let captureRect = CGRect(
        x: slot.frame.minX + (slot.frame.width - targetW) / 2,
        y: slot.frame.minY + (slot.frame.height - targetH) / 2,
        width: targetW,
        height: targetH)
      matched.append(MatchedMirrorSlot(index: chosen.index, captureRect: captureRect))
    }
    return matched
  }
}
