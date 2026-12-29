import Cocoa

extension PocketBar {
  var dividerPlan: CaptureBounds.DividerPlan {
    CaptureBounds.dividerPlan(NSScreen.screens.map { ($0.frame.width, $0.auxiliaryTopRightArea?.width) })
  }

  var dividerWindows: [NSWindow] {
    ([marker] + spacers).compactMap { $0.button?.window }
  }

  // MenuBarAgent mirrors status items on every display. An oversized item is
  // skipped, so split the reservation into adjacent slots valid on all screens.
  @objc func resize() {
    guard folded && !revealing else { return }
    let plan = dividerPlan
    guard targetPlan != plan else { return }
    targetPlan = plan
    dividerEpoch += 1
    let epoch = dividerEpoch
    if spacers.count + 1 == plan.count {
      applyDividerLengths(plan)
      return
    }
    clearSpacers()
    let wasWide = marker.length > 12
    marker.length = 12
    after(wasWide ? 0.25 : 0) {
      guard self.dividerEpoch == epoch else { return }
      self.attachNext(plan, epoch: epoch)
    }
  }

  private func applyDividerLengths(_ plan: CaptureBounds.DividerPlan) {
    blankSpace.observe([marker] + spacers)
    for item in [marker] + spacers { item.length = plan.length }
    blankSpace.refreshMenu()
  }

  func resetDividers() {
    dividerEpoch += 1
    targetPlan = nil
    marker.length = 12
    clearSpacers()
  }

  private func clearSpacers() {
    guard !spacers.isEmpty else { return }
    while !spacers.isEmpty { removeLastSpacer() }
    blankSpace.observe([marker])
  }

  private func removeLastSpacer() {
    let item = spacers.removeLast()
    let name = item.autosaveName
    NSStatusBar.system.removeStatusItem(item)
    if let name { UserDefaults.standard.removeObject(forKey: "NSStatusItem Preferred Position \(name)") }
  }

  // Preferred positions are hints measured from the right. Verify real
  // frames before widening so an unrelated icon never lands inside the gap.
  private func attachNext(_ plan: CaptureBounds.DividerPlan, epoch: Int) {
    guard spacers.count + 1 < plan.count, let screen = toggle.button?.window?.screen,
      let edge = marker.button?.window?.frame else {
      applyDividerLengths(plan)
      return
    }
    var low: CGFloat = 0
    var high = screen.frame.width
    var preferred = max(0, screen.frame.maxX - edge.maxX - 165)
    func insert(_ attempt: Int) {
      guard self.dividerEpoch == epoch else { return }
      guard attempt < 12 else {
        self.targetPlan = nil
        self.applyDividerLengths(plan)
        return
      }
      let name = "PocketBarSpace_\(UUID().uuidString)"
      UserDefaults.standard.set(preferred.rounded(), forKey: "NSStatusItem Preferred Position \(name)")
      let item = NSStatusBar.system.statusItem(withLength: 0)
      item.autosaveName = name
      self.configureDivider(item)
      item.button?.isHidden = true
      self.spacers.append(item)
      self.after(0.1) {
        guard self.dividerEpoch == epoch else { return }
        let frames = self.dividerWindows.map(\.frame)
        if let toggle = self.toggle.button?.window?.frame,
          frames.count == self.spacers.count + 1,
          CaptureBounds.adjacent(frames, before: toggle) {
          self.attachNext(plan, epoch: epoch)
          return
        }
        if let slot = item.button?.window?.frame, let marker = self.marker.button?.window?.frame {
          let delta = slot.minX - marker.maxX
          if delta > 0 { low = preferred } else { high = preferred }
          preferred = attempt == 0 ? min(high, max(low, preferred + delta)) : (low + high) / 2
        }
        self.removeLastSpacer()
        insert(attempt + 1)
      }
    }
    insert(0)
  }
}
