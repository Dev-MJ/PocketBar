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
    let visible = CaptureBounds.captureArea(
      menu: notchMenu, rightArea: rightArea, dividerX: 1200)
    precondition(visible.contains(CGRect(x: 842, y: 0, width: 36, height: 38)))
    precondition(!visible.contains(CGRect(x: 830, y: 0, width: 36, height: 38)))
    precondition(!visible.contains(CGRect(x: 1180, y: 0, width: 36, height: 38)))
    precondition(CaptureBounds.captureArea(
      menu: notchMenu, rightArea: rightArea, dividerX: 800).isNull)
    precondition(CaptureBounds.captureArea(
      menu: bar, rightArea: nil, dividerX: -220).contains(icon))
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

    // Safe spacer sizing across non-notch, notch, ultrawide, and narrow displays.
    let displays: [(width: CGFloat, rightWidth: CGFloat?)] = [
      (800, nil), (1440, nil), (1470, 640), (1512, 670), (1728, 760),
      (1920, nil), (2560, nil), (3440, nil), (3840, nil), (5120, nil),
    ]
    for display in displays {
      let length = CaptureBounds.spacerLength(
        screenWidth: display.width, rightWidth: display.rightWidth)
      let slot = length + CaptureBounds.statusSlotPadding
      precondition(slot <= floor(display.width * 0.5))
      if let right = display.rightWidth {
        precondition(slot <= right)
        precondition(slot * 2 >= right - 48)
      } else {
        precondition(slot * 2 >= display.width - 48)
      }
    }

    // Single spacer suffices on notch MacBooks when marker is within right-of-notch area,
    // while wide non-notch displays require two adjacent spacers.
    let notchSlot =
      CaptureBounds.spacerLength(screenWidth: 1512, rightWidth: 670)
      + CaptureBounds.statusSlotPadding
    precondition(
      !CaptureBounds.needsSecondSpacer(
        markerMaxX: 1250, screenMinX: 0, rightAreaMinX: 842, singleSlot: notchSlot))
    let wideSlot =
      CaptureBounds.spacerLength(screenWidth: 2560, rightWidth: nil)
      + CaptureBounds.statusSlotPadding
    precondition(
      CaptureBounds.needsSecondSpacer(
        markerMaxX: 1900, screenMinX: 0, rightAreaMinX: nil, singleSlot: wideSlot))

    // Divider adjacency detection.
    let toggle = CGRect(x: 1980, y: 1410, width: 40, height: 30)
    let adjacentSpacer = CGRect(x: 1964, y: 1410, width: 16, height: 30)
    let adjacentMarker = CGRect(x: 1936, y: 1410, width: 28, height: 30)
    precondition(
      CaptureBounds.dividerState(marker: adjacentMarker, spacer: adjacentSpacer, toggle: toggle)
        == .aligned)
    // Overlap during MenuBarAgent layout cannot count as adjacency.
    precondition(
      CaptureBounds.dividerState(
        marker: adjacentMarker, spacer: adjacentSpacer.offsetBy(dx: -10, dy: 0), toggle: toggle)
        == .uninitialized)
    // A secondary screen below the primary can have a top edge at zero.
    precondition(
      CaptureBounds.dividerState(
        marker: adjacentMarker.offsetBy(dx: 0, dy: -1440),
        spacer: adjacentSpacer.offsetBy(dx: 0, dy: -1440),
        toggle: toggle.offsetBy(dx: 0, dy: -1440)) == .aligned)
    // Swapped adjacent order ([spacer][marker][toggle]) is also safe.
    precondition(
      CaptureBounds.dividerState(
        marker: CGRect(x: 1952, y: 1410, width: 28, height: 30),
        spacer: CGRect(x: 1936, y: 1410, width: 16, height: 30),
        toggle: toggle) == .aligned)
    // Adjacent pair with visible icons to their right is safe.
    precondition(
      CaptureBounds.dividerState(
        marker: CGRect(x: 1800, y: 1410, width: 28, height: 30),
        spacer: CGRect(x: 1828, y: 1410, width: 16, height: 30),
        toggle: toggle) == .aligned)
    // App icon sandwiched between marker and spacer must be caught.
    precondition(
      CaptureBounds.dividerState(
        marker: CGRect(x: 1880, y: 1410, width: 28, height: 30),
        spacer: adjacentSpacer,
        toggle: toggle) == .spacerSeparated)
    // Reversed sandwich ([spacer] ... [marker] [toggle]) must be caught.
    precondition(
      CaptureBounds.dividerState(
        marker: CGRect(x: 1952, y: 1410, width: 28, height: 30),
        spacer: CGRect(x: 1860, y: 1410, width: 16, height: 30),
        toggle: toggle) == .spacerSeparated)
    // Spacer to the right of toggle must be caught.
    precondition(
      CaptureBounds.dividerState(
        marker: adjacentMarker,
        spacer: CGRect(x: 2040, y: 1410, width: 16, height: 30),
        toggle: toggle) == .spacerSeparated)
    // Marker to the right of toggle.
    precondition(
      CaptureBounds.dividerState(
        marker: CGRect(x: 2030, y: 1410, width: 28, height: 30),
        spacer: adjacentSpacer,
        toggle: toggle) == .markerRightOfToggle)
    // Uninitialized frames before MenuBarAgent layout.
    precondition(
      CaptureBounds.dividerState(marker: .zero, spacer: .zero, toggle: .zero) == .uninitialized)
    print("Menu bar capture bounds verified")
  }
}
