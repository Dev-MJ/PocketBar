import Cocoa

extension PocketBar {
  var dividerPlan: CaptureBounds.DividerPlan {
    CaptureBounds.dividerPlan(
      NSScreen.screens.map { ($0.frame.width, $0.auxiliaryTopRightArea?.width) })
  }

  var dividerWindows: [NSWindow] {
    ([marker] + spacers).compactMap { $0.button?.window }
  }

  func hasLiveSpacerWindows() -> Bool {
    guard let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as? [[String: Any]]
    else { return false }
    return windows.contains { window in
      guard window[kCGWindowLayer as String] as? Int == NSWindow.Level.statusBar.rawValue,
        let name = window[kCGWindowName as String] as? String
      else { return false }
      return name.hasPrefix("PocketBarSpace_")
    }
  }

  // Size the single divider wider than every display so MenuBarAgent hides it
  // and pushes all items to its left off-screen in one step across all displays.
  @objc func resize() {
    guard folded && !revealing else { return }
    clearSpacers()
    let plan = dividerPlan
    guard targetPlan != plan || marker.length != plan.length else { return }
    targetPlan = plan
    dividerEpoch += 1
    applyDividerLengths(plan)
  }

  private func applyDividerLengths(_ plan: CaptureBounds.DividerPlan) {
    placingSpacers = false
    blankSpace.observe([marker])
    marker.length = plan.length
    blankSpace.refreshMenu()
    notchPocket.update(toggle.button)
    saveFoldedState()
    if let ticket = pendingPreviewTicket {
      schedulePreview(ticket: ticket, delay: 0.25)
    }
  }

  func resetDividers() {
    let hadActive = !spacers.isEmpty || marker.length > 12 || placingSpacers
    dividerEpoch += 1
    placingSpacers = false
    targetPlan = nil
    clearSpacers()
    marker.length = 12
    if hadActive {
      expandSettleUntil = ProcessInfo.processInfo.systemUptime + 0.18
    }
    notchPocket.update(toggle.button)
  }

  private func clearSpacers() {
    guard !spacers.isEmpty else { return }
    while !spacers.isEmpty {
      let item = spacers.removeLast()
      let name = item.autosaveName
      NSStatusBar.system.removeStatusItem(item)
      if let name {
        UserDefaults.standard.removeObject(forKey: "NSStatusItem Preferred Position \(name)")
      }
    }
    blankSpace.observe([marker])
  }
}
