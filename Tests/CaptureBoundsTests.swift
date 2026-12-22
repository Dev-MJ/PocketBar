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
    print("Menu bar capture bounds verified")
  }
}
