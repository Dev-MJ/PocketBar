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
    let raw = max(64, screen.frame.maxX - (dividerEdge ?? toggleEdge))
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

  private func spawnSpacers(_ count: Int, preferred: CGFloat?) {
    for _ in 0..<count {
      let item = NSStatusBar.system.statusItem(withLength: 0)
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

  // Keep only spacers forming a contiguous chain connected to marker before toggle.
  private func pruneNonAdjacent() {
    guard let toggleFrame = toggle.button?.window?.frame,
      let markerFrame = marker.button?.window?.frame,
      !toggleFrame.isEmpty, !markerFrame.isEmpty
    else {
      clearSpacers()
      return
    }
    let valid = spacers.enumerated().compactMap { index, item -> (Int, CGRect)? in
      guard let frame = item.button?.window?.frame,
        !frame.isEmpty, abs(frame.minY - toggleFrame.minY) <= 2,
        frame.maxX <= toggleFrame.minX + 1
      else { return nil }
      return (index, frame)
    }
    var keep = Set<Int>()
    var chainLeft = markerFrame.minX
    for (index, frame) in valid.sorted(by: { $0.1.maxX > $1.1.maxX })
    where (-1...4).contains(chainLeft - frame.maxX) {
      keep.insert(index)
      chainLeft = frame.minX
    }
    var chainRight = markerFrame.maxX
    for (index, frame) in valid.sorted(by: { $0.1.minX < $1.1.minX })
    where !keep.contains(index) && (-1...4).contains(frame.minX - chainRight) {
      keep.insert(index)
      chainRight = frame.maxX
    }
    for index in spacers.indices.reversed() where !keep.contains(index) {
      removeSpacer(at: index)
    }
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

  // Preferred positions are hints measured from the right. Verify one probe spacer
  // beside marker first, then batch-spawn the remaining spacers at that proven position.
  private func placeSpacers(_ plan: CaptureBounds.DividerPlan, epoch: Int) {
    guard plan.count > 1, let screen = toggle.button?.window?.screen,
      let edge = marker.button?.window?.frame, !edge.isEmpty
    else {
      applyDividerLengths(plan)
      return
    }
    let initial = max(0, (screen.frame.maxX - edge.minX).rounded())
    probeAndBatch(plan, epoch: epoch, screen: screen, initial: initial)
  }

  private func probeAndBatch(
    _ plan: CaptureBounds.DividerPlan, epoch: Int, screen: NSScreen, initial: CGFloat
  ) {
    var low: CGFloat = 0
    var high = max(screen.frame.width, initial + 512)
    var preferred = initial
    var lastSlotMinX: CGFloat?
    func finishUnsavedFallback() {
      self.clearSpacers()
      self.spawnSpacers(plan.count - 1, preferred: nil)
      self.waitForSettlement(expectedCount: plan.count, epoch: epoch, timeout: 3.5) { allOK in
        guard self.dividerEpoch == epoch else { return }
        if !allOK {
          self.pruneNonAdjacent()
          self.targetPlan = nil
        }
        self.applyDividerLengths(plan)
      }
    }
    func probe(_ attempt: Int) {
      guard self.dividerEpoch == epoch else { return }
      guard attempt < 8 else {
        finishUnsavedFallback()
        return
      }
      self.spawnSpacers(1, preferred: preferred)
      self.waitForSettlement(expectedCount: 2, epoch: epoch, timeout: 0.9) { settled in
        guard self.dividerEpoch == epoch else { return }
        if settled {
          let remaining = plan.count - 2
          if remaining <= 0 {
            self.applyDividerLengths(plan)
            return
          }
          self.spawnSpacers(remaining, preferred: preferred)
          self.waitForSettlement(expectedCount: plan.count, epoch: epoch, timeout: 3.5) { allOK in
            guard self.dividerEpoch == epoch else { return }
            if !allOK {
              self.pruneNonAdjacent()
              self.targetPlan = nil
            }
            self.applyDividerLengths(plan)
          }
          return
        }
        if let slot = self.spacers.last?.button?.window?.frame,
          let markerFrame = self.marker.button?.window?.frame,
          !slot.isEmpty, abs(slot.minY - markerFrame.minY) <= 2
        {
          let delta = slot.minX - markerFrame.minX
          // If increasing preferred position leaves the probe stuck at the same x to the
          // right of marker, marker sits in the unsaved zone beyond saved preferred items.
          if delta > 0, let prev = lastSlotMinX, abs(slot.minX - prev) <= 1 {
            finishUnsavedFallback()
            return
          }
          lastSlotMinX = slot.minX
          if delta > 0 {
            low = preferred
            preferred = attempt == 0 ? min(high, preferred + delta + 16) : (low + high) / 2
          } else {
            high = preferred
            preferred = attempt == 0 ? max(low, preferred + delta - 8) : (low + high) / 2
          }
        }
        self.removeLastSpacer()
        probe(attempt + 1)
      }
    }
    probe(0)
  }
}
