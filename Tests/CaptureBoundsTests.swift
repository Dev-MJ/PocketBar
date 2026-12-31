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
    let folded = CaptureBounds.foldRegion(screen: CGRect(x: 0, y: 0, width: 1512, height: 982),
      primaryTop: 982, height: 38, rightArea: rightArea, leftmost: 300)!
    precondition(folded.frame == rightArea && folded.source == CGRect(x: 842, y: 0, width: 670, height: 38))
    let above = CaptureBounds.foldRegion(screen: CGRect(x: -1512, y: 1440, width: 1512, height: 982),
      primaryTop: 1440, height: 38, rightArea: rightArea.offsetBy(dx: -1512, dy: 1440), leftmost: -1400)!
    precondition(above.source == CGRect(x: -670, y: -982, width: 670, height: 38))
    precondition(above.frame.maxY == 2422)
    precondition(CaptureBounds.foldRegion(screen: screen, primaryTop: 1200, height: 0,
      rightArea: nil, leftmost: -1500) == nil)
    let secondary = CaptureBounds.foldRegion(screen: screen, primaryTop: 1200, height: 30,
      rightArea: nil, leftmost: -1300)!
    precondition(secondary.source == bar && secondary.frame.maxY == screen.maxY)
    // A promoted item can occupy the pocket slot on a notched display.
    precondition(CaptureBounds.activationRegion(in: folded.frame, pocketX: 1092,
      pocketWidth: 36, hiddenWidth: 740, notched: true)
      == CGRect(x: 842, y: 944, width: 268, height: 38))
    precondition(CaptureBounds.activationRegion(in: secondary.frame, pocketX: -200,
      pocketWidth: 40, hiddenWidth: 740, notched: false)
      == CGRect(x: -960, y: 970, width: 740, height: 30))
    precondition(CaptureBounds.activationRegion(in: secondary.frame, pocketX: -1500,
      pocketWidth: 40, hiddenWidth: 740, notched: false) == nil)
    let singleSplit = CaptureBounds.splitDividerPlan([(2560, nil)])
    precondition(singleSplit.count == 2 && singleSplit.length == 1240)
    let split = CaptureBounds.splitDividerPlan([(2560, nil), (1920, nil)])
    precondition(split.count == 3 && split.length == 920)
    let mixed = CaptureBounds.splitDividerPlan([(1512, 670), (3840, nil)])
    precondition(mixed == CaptureBounds.splitDividerPlan([(3840, nil), (1512, 670)]))
    precondition(mixed.length + 16 <= 670 && CGFloat(mixed.count) * (mixed.length + 16) >= 3760)
    // The notched display can hide the pocket even when its slot is clear.
    let notch = CGRect(x: 828, y: 939, width: 668, height: 28)
    let pocket = CGRect(x: 832, y: 929, width: 35, height: 38)
    let original = CGRect(x: 867, y: 929, width: 114, height: 38)
    precondition(CaptureBounds.hiddenPocket(
      in: notch, items: [(pocket, true, false), (original, false, true)]) == pocket)
    // When Pocket itself is pushed behind the notch, place it flush left of the
    // leftmost visible item if room remains inside the notch right area.
    precondition(CaptureBounds.hiddenPocket(
      in: notch,
      items: [(pocket.offsetBy(dx: -40, dy: 0), true, false), (original, false, true)],
      screenMinX: 0) == CGRect(x: original.minX - pocket.width, y: pocket.minY, width: pocket.width, height: pocket.height))
    for items in [
      [(pocket, true, true), (original, false, true)],
      [(pocket, true, false), (original.offsetBy(dx: -1, dy: 0), false, true)],
      [(pocket.offsetBy(dx: -40, dy: 0), true, false), (original.offsetBy(dx: -20, dy: 0), false, true)],
      [(pocket, true, false), (original, false, false)],
      [(pocket, true, false), (original, true, true)],
    ] {
      precondition(CaptureBounds.hiddenPocket(in: notch, items: items, screenMinX: 0) == nil)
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
    precondition(adjacent.budget == 344 && !adjacent.reserveSpace && adjacent.anchorRight == 1200)
    // Intervening icons between spacer and pocket: anchor inline bar left of spacer
    // without widening toggle so external displays keep full budget and notched displays
    // never push intervening items behind the camera housing.
    let intervening = CaptureBounds.inlineBudget(
      screenWidth: 1512, right: 1200, leftBoundary: 856, spacerEdge: 1080)
    precondition(
      intervening.budget == 224 && !intervening.reserveSpace && intervening.anchorRight == 1080)
    // Spacer pushed behind a notch (left of leftBoundary): ignore stale spacer and widen toggle.
    let behindNotch = CaptureBounds.inlineBudget(
      screenWidth: 1512, right: 1200, leftBoundary: 856, spacerEdge: 656)
    precondition(
      behindNotch.budget == 344 && behindNotch.reserveSpace && behindNotch.anchorRight == 1200)
    // Spacer on another monitor (nil): fall back to pocket clearance and widen toggle.
    let otherMonitor = CaptureBounds.inlineBudget(
      screenWidth: 1512, right: 1200, leftBoundary: 856, spacerEdge: nil)
    precondition(
      otherMonitor.budget == 344 && otherMonitor.reserveSpace && otherMonitor.anchorRight == 1200)

    // Notched screen when toggle must widen (reserveSpace == true): overflow to popover
    // instead of widening toggle and triggering MenuBarAgent relocation.
    precondition(
      CaptureBounds.effectiveInlineBudget(
        layout: (otherMonitor.budget, otherMonitor.reserveSpace), onNotchedScreen: true,
        narrowestNotchRightWidth: 772, rightOffsetFromScreenEnd: 550) == 0)
    // Notched screen with spacer directly adjacent or intervening (reserveSpace == false):
    // keep the empty space left of the divider without widening toggle.
    precondition(
      CaptureBounds.effectiveInlineBudget(
        layout: (adjacent.budget, adjacent.reserveSpace), onNotchedScreen: true,
        narrowestNotchRightWidth: 772, rightOffsetFromScreenEnd: 550) == 344)
    precondition(
      CaptureBounds.effectiveInlineBudget(
        layout: (intervening.budget, intervening.reserveSpace), onNotchedScreen: true,
        narrowestNotchRightWidth: 772, rightOffsetFromScreenEnd: 550) == 224)
    // External screen with valid spacer and intervening item: keep full budget without clamping to notch.
    precondition(
      CaptureBounds.effectiveInlineBudget(
        layout: (intervening.budget, intervening.reserveSpace), onNotchedScreen: false,
        narrowestNotchRightWidth: 772, rightOffsetFromScreenEnd: 700) == 224)
    // External screen when fallback must widen toggle: cap to narrowest notched screen's remaining room.
    precondition(
      CaptureBounds.effectiveInlineBudget(
        layout: (otherMonitor.budget, otherMonitor.reserveSpace), onNotchedScreen: false,
        narrowestNotchRightWidth: 772, rightOffsetFromScreenEnd: 553) == 219)
    // External screen when narrowest notch already has no room: clamp to 0 instead of negative.
    precondition(
      CaptureBounds.effectiveInlineBudget(
        layout: (otherMonitor.budget, otherMonitor.reserveSpace), onNotchedScreen: false,
        narrowestNotchRightWidth: 640, rightOffsetFromScreenEnd: 700) == 0)

    let single = CaptureBounds.dividerPlan([(2560, nil)])
    precondition(single.count == 1 && single.length == CaptureBounds.collapsedDividerLength)
    for widths: [(CGFloat, CGFloat?)] in [
      [(2560, nil), (1920, nil)], [(1512, 670), (3440, nil)], [(1728, 780)],
      [(1440, nil), (5120, nil), (1920, nil)],
      [(1728, 772), (3008, nil), (3008, nil)],
    ] {
      let plan = CaptureBounds.dividerPlan(widths, rightOccupied: 672)
      precondition(plan == CaptureBounds.dividerPlan(Array(widths.reversed()), rightOccupied: 672))
      precondition(plan.count == 1 && plan.length == CaptureBounds.collapsedDividerLength)
    }
    let divider = CGRect(x: -280, y: 970, width: 28, height: 30)
    let helper = CGRect(x: -252, y: 970, width: 16, height: 30)
    precondition(CaptureBounds.adjacent([helper, divider], before: slot))
    for offset in [CGPoint(x: -12, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 0, y: 30)] {
      precondition(!CaptureBounds.adjacent(
        [divider, helper.offsetBy(dx: offset.x, dy: offset.y)], before: slot))
    }

    // Mirror screen slot extraction and AX matching for notched displays where
    // macOS 26 MenuBarAgent temporarily reorders a wide left-of-divider item
    // (such as RunCat's 114pt bar meter) to the right of a notch-obscured divider.
    let mirrorWindows: [CaptureBounds.MirrorSlot] = [
      .init(bundleID: "com.kakao.KakaoTalkMac", frame: CGRect(x: 311, y: -1692, width: 38, height: 30)),
      .init(bundleID: "", frame: CGRect(x: 706, y: -1692, width: 48, height: 30)),
      .init(bundleID: "com.kyome.Neo.RunCat", frame: CGRect(x: 754, y: -1692, width: 114, height: 30)),
      .init(bundleID: "com.mj.pocketbar", frame: CGRect(x: 868, y: -1692, width: 28, height: 30)),
      .init(bundleID: "com.mj.pocketbar", frame: CGRect(x: 896, y: -1692, width: 35, height: 30)),
      .init(bundleID: "com.kyome.Neo.RunCat", frame: CGRect(x: 1070, y: -1692, width: 44, height: 30)),
    ]
    let foundMirror = CaptureBounds.mirrorSlotsBeforeBoundary(
      windows: mirrorWindows, pocketBundleID: "com.mj.pocketbar",
      dividerWidth: 28, pocketWidth: 35)
    precondition(foundMirror != nil)
    precondition(foundMirror!.boundaryX == 868 && foundMirror!.slots.count == 3)
    let axCandidates: [CaptureBounds.AXCandidate] = [
      .init(index: 0, bundleID: "com.kakao.KakaoTalkMac", rect: CGRect(x: 452, y: 4.5, width: 24, height: 24)),
      .init(index: 1, bundleID: "com.apple.controlcenter", rect: CGRect(x: 844, y: 5.5, width: 40, height: 22)),
      // RunCat bar meter temporarily promoted right of notch-obscured divider (888) on S0:
      .init(index: 2, bundleID: "com.kyome.Neo.RunCat", rect: CGRect(x: 1089, y: 4.5, width: 116, height: 24)),
      // RunCat cat icon truly right of Pocket:
      .init(index: 3, bundleID: "com.kyome.Neo.RunCat", rect: CGRect(x: 1203, y: 4.5, width: 46, height: 24)),
      .init(index: 4, bundleID: "com.apple.controlcenter", rect: CGRect(x: 1562, y: 5.5, width: 159.5, height: 22)),
    ]
    let matchedMirror = CaptureBounds.matchMirrorSlots(
      foundMirror!.slots, to: axCandidates, dividerX: 888)
    precondition(matchedMirror.map(\.index) == [0, 1, 2])
    precondition(matchedMirror[0].captureRect == CGRect(x: 318, y: -1689, width: 24, height: 24))
    precondition(matchedMirror[1].captureRect == CGRect(x: 710, y: -1688, width: 40, height: 22))
    precondition(matchedMirror[2].captureRect == CGRect(x: 754, y: -1689, width: 114, height: 24))

    // Also verify mirrorSlotsBeforeBoundary when an always-visible icon sits between
    // Boundary and Pocket (e.g. Itsycal at 859..896).
    let mirrorWithIntervening: [CaptureBounds.MirrorSlot] = [
      .init(bundleID: "com.kyome.Neo.RunCat", frame: CGRect(x: 717, y: -1692, width: 114, height: 30)),
      .init(bundleID: "com.mj.pocketbar", frame: CGRect(x: 831, y: -1692, width: 28, height: 30)),
      .init(bundleID: "com.mowglii.ItsycalApp", frame: CGRect(x: 859, y: -1692, width: 37, height: 30)),
      .init(bundleID: "com.mj.pocketbar", frame: CGRect(x: 896, y: -1692, width: 35, height: 30)),
    ]
    let foundIntervening = CaptureBounds.mirrorSlotsBeforeBoundary(
      windows: mirrorWithIntervening, pocketBundleID: "com.mj.pocketbar",
      dividerWidth: 28, pocketWidth: 35)
    precondition(foundIntervening != nil && foundIntervening!.boundaryX == 831 && foundIntervening!.slots.count == 1)

    print("Menu bar capture bounds and multi-display divider placement verified")
  }
}
