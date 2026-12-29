import Cocoa

extension PocketBar {
  var dividerRightOccupied: CGFloat {
    guard let anchor = toggle.button?.window, let screen = anchor.screen else { return 64 }
    let toggleEdge = anchor.frame.minX + inlineWidth
    let dividerEdge = dividerWindows.compactMap { window -> CGFloat? in
      guard !window.frame.isEmpty, window.screen == screen,
        abs(window.frame.maxY - anchor.frame.maxY) <= 2,
        window.frame.maxX <= toggleEdge + 1
      else { return nil }
      return window.frame.maxX
    }.max()
    var raw = max(64, screen.frame.maxX - (dividerEdge ?? toggleEdge))
    // A hidden notch replica can be pushed left by an entire status item.
    // Measure the same divider on a display where it is actually visible.
    if screen.auxiliaryTopRightArea != nil, NSScreen.screens.count > 1,
      let markerWindow = marker.button?.window, !markerWindow.occlusionState.contains(.visible),
      let top = NSScreen.screens.first?.frame.maxY,
      let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as? [[String: Any]]
    {
      for window in windows {
        guard window[kCGWindowLayer as String] as? Int == NSWindow.Level.statusBar.rawValue,
          let name = window[kCGWindowName as String] as? String,
          name == Bundle.main.bundleIdentifier || name == marker.autosaveName,
          let bounds = window[kCGWindowBounds as String] as? NSDictionary,
          let frame = CGRect(dictionaryRepresentation: bounds), frame.width == markerWindow.frame.width,
          let other = NSScreen.screens.first(where: {
            $0 != screen && $0.frame.maxY == top - frame.minY
              && $0.frame.minX <= frame.minX && $0.frame.maxX >= frame.maxX
          })
        else { continue }
        raw = min(raw, other.frame.maxX - frame.maxX)
      }
    }
    // Bucket upward in 32pt steps so minor display or clock jitter never rebuilds spacers.
    return ceil(raw / 32) * 32
  }

  var dividerPlan: CaptureBounds.DividerPlan {
    CaptureBounds.dividerPlan(
      NSScreen.screens.map { ($0.frame.width, $0.auxiliaryTopRightArea?.width) },
      rightOccupied: dividerRightOccupied)
  }

  var dividerWindows: [NSWindow] {
    ([marker] + spacers).compactMap { $0.button?.window }
  }

  // MenuBarAgent mirrors status items on every display. An oversized item is
  // skipped or displaces right-side items, so split into adjacent slots valid on all screens.
  @objc func resize() {
    guard folded && !revealing else { return }
    let plan = dividerPlan
    guard targetPlan != plan else { return }
    targetPlan = plan
    dividerEpoch += 1
    let epoch = dividerEpoch
    if spacers.count + 1 == plan.count && dividersAdjacent(expectedCount: plan.count) {
      applyDividerLengths(plan)
      return
    }
    clearSpacers()
    let wasWide = marker.length > 12
    marker.length = 12
    after(wasWide ? 0.25 : 0) {
      guard self.dividerEpoch == epoch else { return }
      self.placeSpacers(plan, epoch: epoch)
    }
  }

  private func applyDividerLengths(_ plan: CaptureBounds.DividerPlan) {
    blankSpace.observe([marker] + spacers)
    for item in [marker] + spacers { item.length = plan.length }
    blankSpace.refreshMenu()
    saveFoldedState()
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

  private func removeSpacer(at index: Int) {
    let item = spacers.remove(at: index)
    let name = item.autosaveName
    NSStatusBar.system.removeStatusItem(item)
    if let name {
      UserDefaults.standard.removeObject(forKey: "NSStatusItem Preferred Position \(name)")
    }
  }

  private func removeLastSpacer() {
    removeSpacer(at: spacers.count - 1)
  }

  private func spawnSpacers(_ count: Int, preferred: CGFloat?, length: CGFloat = 0) {
    for _ in 0..<count {
      let item = NSStatusBar.system.statusItem(withLength: length)
      if let preferred {
        let name = "PocketBarSpace_\(UUID().uuidString)"
        UserDefaults.standard.set(
          max(0, preferred.rounded()), forKey: "NSStatusItem Preferred Position \(name)")
        item.autosaveName = name
      }
      configureDivider(item)
      item.button?.isHidden = true
      spacers.append(item)
    }
  }

  private func dividersAdjacent(expectedCount: Int) -> Bool {
    guard let toggleFrame = toggle.button?.window?.frame,
      let markerFrame = marker.button?.window?.frame,
      !toggleFrame.isEmpty, !markerFrame.isEmpty
    else { return false }
    let spacerFrames = spacers.compactMap { $0.button?.window?.frame }
    guard spacerFrames.count + 1 == expectedCount,
      spacerFrames.allSatisfy({ !$0.isEmpty })
    else { return false }
    return CaptureBounds.adjacent([markerFrame] + spacerFrames, before: toggleFrame)
  }

  private func waitForSettlement(
    expectedCount: Int, epoch: Int, timeout: TimeInterval,
    completion: @escaping (Bool) -> Void
  ) {
    let start = ProcessInfo.processInfo.systemUptime
    var lastFrames = [CGRect]()
    var stableTicks = 0
    func poll() {
      guard self.dividerEpoch == epoch else { return }
      if self.dividersAdjacent(expectedCount: expectedCount) {
        completion(true)
        return
      }
      let now = ProcessInfo.processInfo.systemUptime
      if now - start >= timeout {
        completion(false)
        return
      }
      if let toggleFrame = self.toggle.button?.window?.frame, !toggleFrame.isEmpty {
        let frames = self.spacers.compactMap { $0.button?.window?.frame }
        let placed = frames.count + 1 == expectedCount
          && frames.allSatisfy { !$0.isEmpty && abs($0.minY - toggleFrame.minY) <= 2 }
        if placed && frames == lastFrames {
          stableTicks += 1
          // MenuBarAgent spawns new items at the right edge before relocating them (~150ms).
          if now - start >= 0.4 && stableTicks >= 8 {
            completion(false)
            return
          }
        } else {
          lastFrames = frames
          stableTicks = 0
        }
      }
      self.after(0.05) { poll() }
    }
    after(0.05) { poll() }
  }

  // The saved ordering hint and the current distance from the display edge can
  // differ. Try the marker's own hint first, including its unsaved position.
  private func placeSpacers(_ plan: CaptureBounds.DividerPlan, epoch: Int) {
    guard plan.count > 1 else {
      applyDividerLengths(plan)
      return
    }
    guard let screen = toggle.button?.window?.screen,
      let edge = marker.button?.window?.frame, !edge.isEmpty
    else {
      unfoldTemporarily()
      return
    }
    let saved = marker.autosaveName.flatMap {
      UserDefaults.standard.object(forKey: "NSStatusItem Preferred Position \($0)") as? NSNumber
    }.map { CGFloat($0.doubleValue) }
    let initial = max(0, (screen.frame.maxX - edge.minX).rounded())
    var low: CGFloat = 0
    var high = max(screen.frame.width, initial + 512)

    func probe(_ preferred: CGFloat?, onMiss: @escaping (CGFloat?) -> Void) {
      self.spawnSpacers(1, preferred: preferred)
      self.waitForSettlement(expectedCount: 2, epoch: epoch, timeout: 0.9) { settled in
        guard self.dividerEpoch == epoch else { return }
        guard settled else {
          var delta: CGFloat?
          if let slot = self.spacers.last?.button?.window?.frame,
            let marker = self.marker.button?.window?.frame,
            !slot.isEmpty, abs(slot.minY - marker.minY) <= 2
          {
            delta = slot.minX - marker.minX
          }
          self.removeLastSpacer()
          onMiss(delta)
          return
        }
        guard plan.count > 2 else {
          self.applyDividerLengths(plan)
          return
        }
        self.spawnSpacers(plan.count - 2, preferred: preferred)
        self.waitForSettlement(expectedCount: plan.count, epoch: epoch, timeout: 3.5) { allOK in
          guard self.dividerEpoch == epoch else { return }
          guard allOK else {
            self.unfoldTemporarily()
            return
          }
          self.applyDividerLengths(plan)
        }
      }
    }

    // Different hints can map to the same gap between menu items. Seeing the
    // same frame twice doesn't mean the marker has no saved position.
    func search(_ preferred: CGFloat, attempt: Int) {
      probe(preferred) { delta in
        guard let delta, attempt < 7 else {
          if saved != nil {
            probe(nil) { _ in self.unfoldTemporarily() }
          } else {
            self.unfoldTemporarily()
          }
          return
        }
        let next: CGFloat
        if delta > 0 {
          low = preferred
          next = attempt == 0 ? min(high, preferred + delta + 16) : (low + high) / 2
        } else {
          high = preferred
          next = attempt == 0 ? max(low, preferred + delta - 8) : (low + high) / 2
        }
        search(next, attempt: attempt + 1)
      }
    }
    // Register the saved group at its final size in one pass. A sequence of
    // trial slots and length changes makes macOS slide the icons repeatedly.
    spawnSpacers(plan.count - 1, preferred: saved, length: plan.length)
    marker.length = plan.length
    waitForSettlement(expectedCount: plan.count, epoch: epoch, timeout: 1.5) { settled in
      if settled {
        self.applyDividerLengths(plan)
      } else {
        self.clearSpacers()
        self.marker.length = 12
        self.after(0.25) {
          guard self.dividerEpoch == epoch else { return }
          probe(saved) { _ in search(initial, attempt: 0) }
        }
      }
    }
  }
}
