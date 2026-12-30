import Cocoa

extension PocketBar {
  var dividerPlan: CaptureBounds.DividerPlan {
    let screens = NSScreen.screens.map { ($0.frame.width, $0.auxiliaryTopRightArea?.width) }
    if #available(macOS 27, *) { return CaptureBounds.splitDividerPlan(screens) }
    return CaptureBounds.dividerPlan(screens)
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

  @objc func resize() {
    guard folded && !revealing else { return }
    let plan = dividerPlan
    guard targetPlan != plan else { return }
    clearSpacers()
    targetPlan = plan
    dividerEpoch += 1
    if plan.count > 1 {
      placingSpacers = true
      marker.length = 12
      placeNeighbor(plan, epoch: dividerEpoch)
    } else {
      applyDividerLengths(plan)
    }
  }

  private func placeNeighbor(_ plan: CaptureBounds.DividerPlan, epoch: Int) {
    let saved = marker.autosaveName.flatMap {
      UserDefaults.standard.object(forKey: "NSStatusItem Preferred Position \($0)") as? NSNumber
    }
    guard let anchor = toggle.button?.window, let screen = anchor.screen,
      let boundary = marker.button?.window else {
      unfoldTemporarily(animated: false)
      return
    }
    // A previous success is only a starting hint. Always check live adjacency.
    #if !UX_TEST
      let defaults = UserDefaults.standard
      let hintKey = "lastDividerHint"
      let savedPosition = saved?.doubleValue ?? -1
      if let hint = defaults.dictionary(forKey: hintKey) as? [String: Double],
        hint["width"] == screen.frame.width, hint["boundary"] == savedPosition
      {
        lastNeighborPosition = hint["position"].map { CGFloat($0) }
      } else {
        lastNeighborPosition = nil
      }
    #endif
    var low: CGFloat = 0
    var high = screen.frame.width
    func addNeighbor(_ position: CGFloat) {
      let neighbor = NSStatusBar.system.statusItem(withLength: 0)
      let name = "PocketBarSpace_\(UUID().uuidString)"
      UserDefaults.standard.set(position.rounded(), forKey: "NSStatusItem Preferred Position \(name)")
      neighbor.autosaveName = name
      configureDivider(neighbor)
      neighbor.button?.isHidden = true
      self.spacers.append(neighbor)
    }
    func probe(_ position: CGFloat, attempt: Int) {
      for _ in 1..<plan.count { addNeighbor(position) }
      self.after(0.4) {
        guard self.dividerEpoch == epoch else { return }
        let frames = self.dividerWindows.map(\.frame)
        if frames.count == plan.count, CaptureBounds.adjacent(frames, before: anchor.frame)
        {
          self.lastNeighborPosition = position
          #if !UX_TEST
            defaults.set(["width": Double(screen.frame.width), "boundary": savedPosition,
              "position": Double(position)], forKey: hintKey)
          #endif
          self.applyDividerLengths(plan)
          return
        }
        guard attempt < 7, let slot = self.spacers.first?.button?.window, !slot.frame.isEmpty else {
          self.unfoldTemporarily(animated: false)
          self.saveFoldedState()
          self.show(L("divider.move"))
          return
        }
        // Preferred positions measure from the right and can differ from
        // actual distances. Never widen a probe across an intervening icon.
        if slot.frame.minX > boundary.frame.minX { low = position } else { high = position }
        self.clearSpacers()
        probe((low + high) / 2, attempt: attempt + 1)
      }
    }
    let initial = lastNeighborPosition ?? saved.map { CGFloat($0.doubleValue) + 1 }
      ?? (screen.frame.maxX - boundary.frame.minX)
    probe(min(high, max(0, initial)), attempt: 0)
  }

  private func applyDividerLengths(_ plan: CaptureBounds.DividerPlan) {
    placingSpacers = false
    blankSpace.observe([marker] + spacers)
    for slot in [marker] + spacers { slot.length = plan.length }
    blankSpace.refreshMenu()
    notchPocket.update(toggle.button)
    saveFoldedState()
    reveal.finishFold()
    if let ticket = pendingPreviewTicket {
      schedulePreview(ticket: ticket, delay: reveal.holdingFold ? 0.43 : 0.25)
    }
  }

  func resetDividers() {
    reveal.cancelFold()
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
