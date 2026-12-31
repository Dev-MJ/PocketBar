import Cocoa

extension PocketBar {
  // Use our own status items so this test never moves another app's icon.
  func testHiddenSelection() {
    hidden = HiddenSelection()
    Task { @MainActor in
      func settle() async { try? await Task.sleep(nanoseconds: 900_000_000) }
      await settle()
      fold(configure: true)
      await settle()
      guard extras.count == 1, let list = preferences.contentView?.subviews
        .compactMap({ $0 as? NSScrollView }).first,
        let checkbox = list.documentView?.subviews.compactMap({ $0 as? NSButton })
          .first(where: { $0.identifier?.rawValue == extras[0].key }),
        checkbox.state == .off else { exit(81) }
      @MainActor func showsMoveHint(_ expected: Bool) -> Bool {
        guard let root = preferences.contentView,
          let scroll = root.subviews.compactMap({ $0 as? NSScrollView }).first,
          let rows = scroll.documentView?.subviews,
          let done = root.subviews.flatMap({ $0.subviews }).compactMap({ $0 as? NSButton })
            .first(where: { $0.action == #selector(preview) })
        else { return false }
        let hints = rows.compactMap { $0 as? NSTextField }.filter { $0.stringValue == L("hide.move") }
        return (hints.count == (expected ? 1 : 0))
          && rows.contains(where: { $0 is NSBox }) == expected
          && rows.compactMap({ $0 as? NSSegmentedControl }).first?.isHidden == expected
          && done.isEnabled != expected
      }
      guard showsMoveHint(true) else { exit(86) }
      preview()
      guard preferences.isVisible, !scanning, !folded else { exit(87) }
      checkbox.performClick(nil)
      guard hidden.keys == [extras[0].key], showsMoveHint(false) else { exit(82) }
      preview()
      @MainActor func waitForTransition() async {
        var covers = 0, pulses = 0
        for _ in 0..<60 {
          covers = max(covers, reveal.foldCoverCount)
          pulses = max(pulses, reveal.pulseCount)
          if !reveal.holdingFold && dividerSettled() { break }
          try? await Task.sleep(nanoseconds: 100_000_000)
        }
        NSLog("Fold covers=%d pulses=%d released=%d folded=%d frames=%@",
          covers, pulses, reveal.holdingFold ? 0 : 1, folded ? 1 : 0,
          String(describing: dividerWindows.map(\.frame)))
        if CommandLine.arguments.contains("--verify-covers") {
          guard covers == NSScreen.screens.count, !reveal.holdingFold, reveal.pulseCount == 0,
            pulses == (NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : covers)
          else { exit(90) }
        }
      }
      await waitForTransition()
      guard dividerSettled() else { exit(83) }
      await settle()
      guard !reveal.holdingFold, presenting else { exit(88) }
      dismissGroups(animated: false)
      let additional = NSStatusBar.system.statusItem(withLength: 24)
      additional.button?.title = "◇"
      await settle()
      scheduleHiddenCheck()
      try? await Task.sleep(nanoseconds: 3_000_000_000)
      guard !folded, marker.length == 12, extras.count == 2,
        hidden.keys.count == 1, additional.button?.window?.occlusionState.contains(.visible) == true
      else { exit(84) }
      NSStatusBar.system.removeStatusItem(additional)
      await settle()
      fold()
      await waitForTransition()
      guard dividerSettled() else { exit(85) }
      unfoldTemporarily(animated: false)
      guard !reveal.holdingFold, !placingSpacers, spacers.isEmpty else { exit(89) }
      if CommandLine.arguments.contains("--verify-covers") {
        await settle()
        fold()
        for _ in 0..<50 {
          if reveal.holdingFold { break }
          try? await Task.sleep(nanoseconds: 40_000_000)
        }
        guard reveal.holdingFold else { exit(91) }
        displayChanged()
        guard !reveal.holdingFold && reveal.pulseCount == 0 else { exit(92) }
        unfoldTemporarily(animated: false)
        await settle()
        guard !folded && !placingSpacers && !reveal.holdingFold && spacers.isEmpty,
          marker.length == 12, sample?.button?.window?.occlusionState.contains(.visible) == true
        else { exit(93) }
        NSLog("Interrupted fold restored all slots")
      }
      NSLog("Selection and late arrival passed")
      NSApp.terminate(nil)
    }
  }

  // Force a missed first crop of our own fixture, then exercise both the
  // AX retry and temporary slot compression on the connected display.
  func testRecovery() {
    after(0.7) {
      guard let anchor = self.toggle.button?.window, let screen = anchor.screen,
        let primary = NSScreen.screens.first, let edge = self.marker.button?.window?.frame,
        let menu = CaptureBounds.menuBar(
          screen: screen.frame, primaryTop: primary.frame.maxY, slot: anchor.frame),
        let sample = Extra.scan([.current], before: edge.minX, screen: menu).first,
        CGPreflightScreenCaptureAccess()
      else { exit(73) }
      let area = CaptureBounds.captureArea(
        menu: menu, rightArea: screen.auxiliaryTopRightArea, dividerX: edge.minX)
      let missed = Extra(element: sample.element, name: sample.name, key: sample.key, rect: .zero)
      self.captureIcons([missed], menu: menu, area: area, valid: { true }) { result in
        guard let image = result.first?.snapshot, result[0].rect == .zero else { exit(74) }
        var cache = SnapshotCache()
        _ = cache.resolve(result, allowed: true)
        // Temporarily unhiding an item while the app is still running must keep its cached crop.
        _ = cache.resolve([], allowed: true)
        let saved = cache.resolve([sample], allowed: true)[0]
        guard saved.usingCachedSnapshot, saved.snapshot === image,
          saved.isMonochrome == result[0].isMonochrome else { exit(75) }
        let other = Extra(element: sample.element, name: sample.name, key: "other", rect: .zero)
        guard cache.resolve([sample, other], allowed: true)[1].snapshot == nil,
          cache.resolve(result, allowed: false)[0].snapshot == nil,
          cache.resolve([sample], allowed: true)[0].snapshot == nil else { exit(76) }
        self.scanning = true
        self.recoverNotchIcons(
          [sample], menu: menu, rightArea: screen.auxiliaryTopRightArea, ticket: self.generation
        ) { recovered in
          guard recovered[0].snapshot != nil, !self.compactingSlots,
            self.toggle.length == Self.toggleWidth, self.marker.length == 12,
            self.marker.button?.window?.frame == edge else { exit(77) }
          NSLog("Retry, snapshot cache and slot restoration passed")
          NSApp.terminate(nil)
        }
      }
    }
  }

  // Simulate a login item arriving after the divider has been created.
  func testLogin() {
    let pocketKey = "PocketBarTestPocket_\(getpid())"
    let boundaryKey = "PocketBarTestBoundary_\(getpid())"
    let sampleKey = "PocketBarTestSample_\(getpid())"
    // Saved positions can exceed the measured distance from the display edge.
    let distant = CommandLine.arguments.contains("--saved-position-test")
    UserDefaults.standard.set(distant ? 697.0 : 420.0, forKey: "NSStatusItem Preferred Position \(pocketKey)")
    UserDefaults.standard.set(distant ? 732.0 : 460.0, forKey: "NSStatusItem Preferred Position \(boundaryKey)")
    UserDefaults.standard.set(distant ? 772.0 : 500.0, forKey: "NSStatusItem Preferred Position \(sampleKey)")
    toggle.autosaveName = pocketKey
    marker.autosaveName = boundaryKey
    sample?.autosaveName = sampleKey
    func cleanup() {
      for key in [pocketKey, boundaryKey, sampleKey] {
        UserDefaults.standard.removeObject(forKey: "NSStatusItem Preferred Position \(key)")
      }
    }
    func waitUntil(_ timeout: TimeInterval, _ ready: @escaping () -> Bool, _ done: @escaping (Bool) -> Void) {
      let start = ProcessInfo.processInfo.systemUptime
      func poll() {
        if ready() { done(true); return }
        if ProcessInfo.processInfo.systemUptime - start >= timeout { done(false); return }
        self.after(0.1) { poll() }
      }
      self.after(0.1) { poll() }
    }
    waitUntil(2.5, {
      self.sample?.button?.window?.occlusionState.contains(.visible) == true
        && self.marker.button?.window?.frame.isEmpty == false
    }) { ready in
      guard ready else {
        cleanup()
        exit(71)
      }
      self.fold()
      if CommandLine.arguments.contains("--hotplug-test") {
        self.after(4) { self.checkDivider(cleanup: cleanup) }
        self.after(9) { self.checkDivider(cleanup: cleanup) }
        self.after(15) {
          self.checkDivider(cleanup: cleanup)
          cleanup()
          NSApp.terminate(nil)
        }
        return
      }
      waitUntil(5.0, self.dividerSettled) { _ in
        self.checkDivider(cleanup: cleanup)
        self.expand()
        waitUntil(3.0, {
          self.spacers.isEmpty && self.marker.length == 12
            && self.sample?.button?.window?.occlusionState.contains(.visible) == true
        }) { expanded in
          guard expanded else {
            cleanup()
            exit(73)
          }
          self.fold()
          waitUntil(5.0, self.dividerSettled) { _ in
            self.checkDivider(cleanup: cleanup)
            cleanup()
            NSLog("Login folded=1 hidden=1")
            NSApp.terminate(nil)
          }
        }
      }
    }
  }

  // macOS 27 retains the last origin of an occluded status window even
  // after its width changes. Check adjacency before widening in placeNeighbor,
  // and verify the live slots and actual sample visibility after settlement.
  func settledDividerFrames(before button: CGRect) -> Bool {
    let visible = dividerWindows.filter { $0.occlusionState.contains(.visible) }
    let slots = dividerPlan.count == 1 ? dividerWindows : visible
    return !placingSpacers && CaptureBounds.adjacent(slots.map(\.frame), before: button)
  }

  private func dividerSettled() -> Bool {
    guard folded, !reveal.holdingFold, sample?.button?.window?.occlusionState.contains(.visible) == false,
      let button = toggle.button?.window, button.occlusionState.contains(.visible),
      dividerWindows.count == dividerPlan.count, marker.length == dividerPlan.length
    else { return false }
    return settledDividerFrames(before: button.frame)
  }

  private func checkDivider(cleanup: () -> Void) {
    let hidden = sample?.button?.window?.occlusionState.contains(.visible) == false
    let visible = toggle.button?.window?.occlusionState.contains(.visible) == true
    print("displays", NSScreen.screens.map { $0.frame.width }, "folded", folded, "hidden", hidden,
      "pocket", visible, "frames", dividerWindows.map { $0.frame })
    guard dividerSettled() else {
      cleanup()
      exit(72)
    }
  }

  func check() {
    after(0.65) {
      guard self.sample?.button?.window?.occlusionState.contains(.visible) == true else { exit(1) }
      self.show()
      print("setup", self.panel.contentSize)
      guard self.panel.contentSize.width > 180, self.panel.contentSize.height > 75 else { exit(7) }
      self.fold()
      self.after(0.85) { waitForDivider(30) }
      func waitForDivider(_ attempts: Int) {
        if attempts > 0 && !self.dividerSettled() {
          self.after(0.15) { waitForDivider(attempts - 1) }
          return
        }
        print(
          "items", self.extras.map { $0.x }, "hidden",
          self.sample?.button?.window?.occlusionState.contains(.visible) == false)
        guard self.extras.count == 1,
          self.sample?.button?.window?.occlusionState.contains(.visible) == false
        else { exit(2) }
        let ctx = CGContext(
          data: nil, width: 120, height: 48, bitsPerComponent: 8, bytesPerRow: 0,
          space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 48))
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.fill(CGRect(x: 76, y: 12, width: 24, height: 24))
        let icon = Extra.crop(
          ctx.makeImage()!, in: CGRect(x: 250, y: 2, width: 60, height: 24),
          for: CGRect(x: 280, y: 2, width: 30, height: 24))
        guard icon?.size == NSSize(width: 27.5, height: 22) else { exit(8) }
        self.extras[0].snapshot = icon
        let first = self.extras[0]
        self.extras.append(
          Extra(element: first.element, name: "Test 2", key: "second", rect: first.rect))
        self.showSettings()
        print("settings", self.preferences.frame)
        print(
          "locale", self.preferences.title, L("delay", 10), self.permissionMenu().items.map(\.title)
        )
        print("guide", PocketPermission.screen.explanation(granted: false).messageText)
        guard self.preferences.frame.width >= 480, self.preferences.frame.height > 130 else {
          exit(9)
        }
        self.preferences.orderOut(nil)
        let segment = NSSegmentedControl(
          labels: ["A", "B"], trackingMode: .selectOne, target: nil, action: nil)
        segment.tag = 0
        segment.selectedSegment = 1
        self.setPlacement(segment)
        self.presentGroups()
        guard self.hits.count == 1, self.hits[0] != nil else { exit(10) }
        self.after(0.35) {
          print("bar", self.panel.contentSize)
          guard self.panel.isShown, self.panel.contentSize.height >= 34 else { exit(3) }
          let covers = self.reveal.menuCoverFrames
          guard self.revealing, let sample = self.sample?.button?.window,
            covers.contains(where: { $0.contains(sample.frame) })
          else {
            print("Uncovered sample", self.sample?.button?.window?.frame as Any, covers)
            exit(93)
          }
          let button = NSButton()
          button.tag = 0
          self.activate(button)
          self.after(0.8) {
            print("action received", self.pressed)
            guard self.pressed, self.revealing, self.presenting, self.inlineBar?.isVisible == true,
              self.panel.isShown
            else { exit(5) }
            self.dismissGroups(animated: false)
            self.after(0.4) {
              guard !self.revealing, self.reveal.menuCoverFrames.isEmpty,
                self.sample?.button?.window?.occlusionState.contains(.visible) == false else {
                exit(6)
              }
              let frame = self.toggle.button!.window!.frame
              let stripWidth = max(100, frame.minX - first.rect.minX + 24)
              let strip = CGRect(
                x: frame.minX - stripWidth, y: frame.minY, width: stripWidth, height: frame.height)
              self.reveal.animate(
                image: ctx.makeImage()!, frame: strip, items: [first], divider: .zero, opening: true
              )
              self.expand()
              self.after(0.07) {
                if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                  guard self.reveal.visibleFrame == strip,
                    let opacity = self.reveal.iconOpacities.first,
                    opacity > 0, opacity < 1
                  else { exit(11) }
                }
              }
              self.after(0.58) {
                guard self.reveal.visibleFrame == nil else { exit(12) }
                guard self.sample?.button?.window?.occlusionState.contains(.visible) == true else {
                  exit(4)
                }
                print("restored")
                NSApp.terminate(nil)
              }
            }
          }
        }
      }
    }
  }
}
