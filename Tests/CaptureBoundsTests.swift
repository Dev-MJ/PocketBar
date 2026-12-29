import CoreGraphics

@main
struct CaptureBoundsTests {
  static func main() {
    let screen = CGRect(x: -1440, y: 100, width: 1440, height: 900)
    let slot = CGRect(x: -220, y: 970, width: 40, height: 30)
    let bar = CaptureBounds.menuBar(screen: screen, primaryTop: 1200, slot: slot)!
    precondition(bar == CGRect(x: -1440, y: 200, width: 1440, height: 30))
    precondition(
      CaptureBounds.menuBar(
        screen: screen, primaryTop: 1200,
        slot: slot.offsetBy(dx: 0, dy: -20)) == nil)
    let icon = CGRect(x: -302, y: 201, width: 25, height: 24)
    let outside = CGRect(x: -250, y: 231, width: 25, height: 36)
    precondition(CaptureBounds.strip(for: [outside], in: bar) == nil)
    precondition(CaptureBounds.strip(for: [icon, outside], in: bar) == icon)
    let clipped = CaptureBounds.strip(for: [icon.offsetBy(dx: 0, dy: 15)], in: bar)!
    precondition(clipped.maxY == bar.maxY && bar.contains(clipped))
    let notchMenu = CGRect(x: 0, y: 0, width: 1512, height: 38)
    let rightArea = CGRect(x: 842, y: 944, width: 670, height: 38)
    // The notched display can hide the pocket even when its slot is clear.
    let notch = CGRect(x: 828, y: 939, width: 668, height: 28)
    let pocket = CGRect(x: 832, y: 929, width: 35, height: 38)
    let original = CGRect(x: 867, y: 929, width: 114, height: 38)
    precondition(CaptureBounds.hiddenPocket(
      in: notch, items: [(pocket, true, false), (original, false, true)]) == pocket)
    for items in [
      [(pocket, true, true), (original, false, true)],
      [(pocket, true, false), (original.offsetBy(dx: -1, dy: 0), false, true)],
      [(pocket.offsetBy(dx: -5, dy: 0), true, false), (original, false, true)],
      [(pocket, true, false), (original, false, false)],
      [(pocket, true, false), (original, true, true)],
    ] {
      precondition(CaptureBounds.hiddenPocket(in: notch, items: items) == nil)
    }
    let visible = CaptureBounds.captureArea(
      menu: notchMenu, rightArea: rightArea, dividerX: 1200)
    precondition(visible.contains(CGRect(x: 842, y: 0, width: 36, height: 38)))
    precondition(!visible.contains(CGRect(x: 830, y: 0, width: 36, height: 38)))
    precondition(!visible.contains(CGRect(x: 1180, y: 0, width: 36, height: 38)))
    precondition(CaptureBounds.captureArea(
      menu: notchMenu, rightArea: rightArea, dividerX: 800).isNull)
    precondition(CaptureBounds.captureArea(
      menu: bar, rightArea: nil, dividerX: -220).contains(icon))
    // Item immediately left of │ whose AXFrame overhangs divider's left padding by 1-4pt.
    let overhanging = CGRect(x: 1087, y: 3, width: 116, height: 24)
    precondition(
      CaptureBounds.capturableRect(overhanging, in: visible)
        == CGRect(x: 1087, y: 3, width: 113, height: 24))
    // Item behind the notch or crossing well over │ must still be rejected.
    precondition(CaptureBounds.capturableRect(CGRect(x: 830, y: 3, width: 36, height: 24), in: visible) == nil)
    precondition(CaptureBounds.capturableRect(CGRect(x: 1180, y: 3, width: 36, height: 24), in: visible) == nil)
    // Spacer directly adjacent to pocket: uses full room without widening toggle.
    let adjacent = CaptureBounds.inlineBudget(
      screenWidth: 1512, right: 1200, leftBoundary: 856, spacerEdge: 1200)
    precondition(adjacent.budget == 344 && !adjacent.reserveSpace)
    // Intervening icons between spacer and pocket: caps to spacer clearance and widens toggle.
    let intervening = CaptureBounds.inlineBudget(
      screenWidth: 1512, right: 1200, leftBoundary: 856, spacerEdge: 1080)
    precondition(intervening.budget == 224 && intervening.reserveSpace)
    // Spacer pushed behind a notch (left of leftBoundary): ignore stale spacer and widen toggle.
    let behindNotch = CaptureBounds.inlineBudget(
      screenWidth: 1512, right: 1200, leftBoundary: 856, spacerEdge: 656)
    precondition(behindNotch.budget == 344 && behindNotch.reserveSpace)
    // Spacer on another monitor (nil): fall back to pocket clearance and widen toggle.
    let otherMonitor = CaptureBounds.inlineBudget(
      screenWidth: 1512, right: 1200, leftBoundary: 856, spacerEdge: nil)
    precondition(otherMonitor.budget == 344 && otherMonitor.reserveSpace)

    // Notched screen with intervening item (reserveSpace == true): overflow to popover
    // instead of widening toggle and triggering MenuBarAgent relocation.
    precondition(
      CaptureBounds.effectiveInlineBudget(
        layout: intervening, onNotchedScreen: true, narrowestNotchRightWidth: 772,
        rightOffsetFromScreenEnd: 550) == 0)
    // Notched screen with spacer directly adjacent (reserveSpace == false): keep full inline budget.
    precondition(
      CaptureBounds.effectiveInlineBudget(
        layout: adjacent, onNotchedScreen: true, narrowestNotchRightWidth: 772,
        rightOffsetFromScreenEnd: 550) == 344)
    // External screen with intervening item: cap to narrowest notched screen's remaining room.
    precondition(
      CaptureBounds.effectiveInlineBudget(
        layout: intervening, onNotchedScreen: false, narrowestNotchRightWidth: 772,
        rightOffsetFromScreenEnd: 553) == 219)
    // External screen when narrowest notch already has no room: clamp to 0 instead of negative.
    precondition(
      CaptureBounds.effectiveInlineBudget(
        layout: intervening, onNotchedScreen: false, narrowestNotchRightWidth: 640,
        rightOffsetFromScreenEnd: 700) == 0)

    let single = CaptureBounds.dividerPlan([(2560, nil)])
    precondition(single.count == 2 && single.length == 1240)
    for widths: [(CGFloat, CGFloat?)] in [
      [(2560, nil), (1920, nil)], [(1512, 670), (3440, nil)], [(1728, 780)],
      [(1440, nil), (5120, nil), (1920, nil)]
    ] {
      let plan = CaptureBounds.dividerPlan(widths)
      precondition(plan == CaptureBounds.dividerPlan(Array(widths.reversed())))
      let slot = plan.length + 16
      for (width, notch) in widths {
        precondition(slot < width / 2 && slot < (notch ?? width) - 64)
        precondition(slot * CGFloat(plan.count) >= (notch ?? width) - 64)
      }
    }
    // Real 3-display layout: notched 16" MBP + 6K + QHD with ~576pt occupied on the right.
    let triple = CaptureBounds.dividerPlan(
      [(1728, 772), (3008, nil), (2560, nil)], rightOccupied: 576)
    let tripleSlot = triple.length + 16
    precondition(tripleSlot <= 772 - 576 - 24 && tripleSlot >= 160)
    precondition(tripleSlot * CGFloat(triple.count) >= 3008 - 576)
    // 48 slots of 32pt left the original icons visible on the 3008pt display.
    for (screen, notch, occupied): (CGFloat, CGFloat, CGFloat) in [
      (1512, 670, 640), (1728, 772, 736)
    ] {
      let tight = CaptureBounds.dividerPlan([(screen, notch), (3008, nil)], rightOccupied: occupied)
      precondition((tight.length + 16) * CGFloat(tight.count) >= 3008 - occupied)
    }
    // When right-side items already exceed a notched screen's right area (active on wider display),
    // keep slots compact enough for the notched system area without exploding spacer count.
    let offNotch = CaptureBounds.dividerPlan(
      [(1728, 772), (3008, nil), (2560, nil)], rightOccupied: 1504)
    precondition(offNotch.length + 16 <= 232 && offNotch.count <= 12)
    let divider = CGRect(x: -280, y: 970, width: 28, height: 30)
    let helper = CGRect(x: -252, y: 970, width: 16, height: 30)
    precondition(CaptureBounds.adjacent([helper, divider], before: slot))
    for offset in [CGPoint(x: -12, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 0, y: 30)] {
      precondition(!CaptureBounds.adjacent(
        [divider, helper.offsetBy(dx: offset.x, dy: offset.y)], before: slot))
    }
    print("Menu bar capture bounds and multi-display divider placement verified")
  }
}
