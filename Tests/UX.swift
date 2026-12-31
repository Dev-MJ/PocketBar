import Cocoa
import ScreenCaptureKit

extension PocketBar {
  // Exercise both layouts without depending on or saving the user's choices.
  private func useBothGroups() {
    guard extras.count >= 2 else {
      NSLog("Two accessible hidden icons required")
      exit(45)
    }
    menuKeys = [extras[0].key]
  }

  func runUX() {
    Task { @MainActor in
      func wait(_ ms: UInt64) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }
      @MainActor func waitForFold() async {
        for _ in 0..<120 {
          let plan = targetPlan ?? dividerPlan
          if folded && !scanning && !placingSpacers && marker.length == plan.length
            && dividerWindows.count == plan.count
          {
            return
          }
          await wait(100)
        }
        NSLog("Fold did not settle: folded=%d scanning=%d", folded, scanning)
        exit(35)
      }
      await waitForFold()
      await wait(500)
      guard folded, let frame = toggle.button?.window?.frame, let primary = NSScreen.screens.first
      else { exit(20) }
      let point = CGPoint(x: frame.midX, y: primary.frame.maxY - frame.midY)
      @MainActor func rightmostDivider() -> CGRect? {
        dividerWindows.filter {
          !$0.frame.isEmpty && $0.frame.width > 30 && abs($0.frame.maxY - frame.maxY) <= 2
            && $0.frame.maxX <= frame.minX + 1
        }.max { $0.frame.maxX < $1.frame.maxX }?.frame
      }
      guard let empty = rightmostDivider() else { exit(43) }
      let blankOffset = min(-145, floor(empty.maxX - point.x - 16))
      let dir = Bundle.main.bundleURL.deletingLastPathComponent()
      @MainActor func shot(_ name: String, _ full: Bool = false) async {
        do {
          let rect = CGRect(
            x: point.x + (name.hasPrefix("blank") ? blankOffset - 10 : -155),
            y: primary.frame.maxY - frame.maxY, width: 230,
            height: full ? 108 : frame.height)
          let image = try await SCScreenshotManager.captureImage(in: rect)
          let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
          try data.write(to: dir.appendingPathComponent("ux-" + name + ".png"))
        } catch { print(error) }
        NSLog(
          "UX %@ open=%d inline=%d popover=%d folded=%d", name, presenting ? 1 : 0,
          inlineBar?.isVisible == true ? 1 : 0, panel.isShown ? 1 : 0, folded ? 1 : 0)
      }
      // Compare actual menu-bar pixels, since MenuBarAgent can highlight
      // a slot even when the app's buttons report no state change.
      func checkPress(_ before: String, _ held: String, x: Int) {
        func load(_ name: String) -> NSBitmapImageRep? {
          guard let data = try? Data(contentsOf: dir.appendingPathComponent("ux-" + name + ".png"))
          else { return nil }
          return NSBitmapImageRep(data: data)
        }
        guard let a = load(before), let b = load(held), a.pixelsWide == b.pixelsWide else {
          exit(48)
        }
        let scale = CGFloat(a.pixelsWide) / 230
        var changed = 0
        for dx in -6...6 {
          for dy in -5...5 {
            let px = Int(CGFloat(x + dx) * scale)
            let py = Int((frame.height / 2 + CGFloat(dy)) * scale)
            guard let p = a.colorAt(x: px, y: py)?.usingColorSpace(.sRGB),
              let q = b.colorAt(x: px, y: py)?.usingColorSpace(.sRGB)
            else { exit(49) }
            if abs(p.greenComponent - q.greenComponent) > 0.045 { changed += 1 }
          }
        }
        NSLog("Press check %@ changed=%d/143", held, changed)
        guard changed < 30 else { exit(50) }
      }
      @MainActor func click(_ option: Bool = false, offset: CGFloat = 0, heldShot: String? = nil)
        async
      {
        guard let current = pocketPress.window, current.isVisible,
          current.frame.contains(CGPoint(x: point.x, y: frame.midY))
        else {
          NSLog(
            "Pocket moved: slot=%@ surface=%@ visible=%d",
            NSStringFromRect(toggle.button?.window?.frame ?? .zero),
            NSStringFromRect(pocketPress.window?.frame ?? .zero),
            pocketPress.window?.isVisible == true ? 1 : 0)
          exit(21)
        }
        if offset != 0 {
          let probePoint = NSPoint(x: point.x + offset, y: frame.midY)
          guard let screen = current.screen,
            point.x + offset >= blankSpace.leftBoundary(on: screen),
            (revealing ? reveal.menuCoverFrames : dividerWindows.map(\.frame)).contains(where: {
              !$0.isEmpty && $0.width > 30 && abs($0.maxY - frame.maxY) <= 2
                && $0.contains(probePoint)
            })
          else {
            NSLog("No blank spacer at the test point")
            exit(43)
          }
        }
        var remainedOpen = true
        for kind in [CGEventType.leftMouseDown, .leftMouseUp] {
          let e = CGEvent(
            mouseEventSource: nil, mouseType: kind,
            mouseCursorPosition: CGPoint(x: point.x + offset, y: point.y), mouseButton: .left)!
          e.flags = option ? .maskAlternate : []
          e.post(tap: .cghidEventTap)
          if kind == .leftMouseDown, let heldShot {
            await wait(offset == 0 ? 550 : 140)
            await shot(heldShot)
            if heldShot == "openHeld" { remainedOpen = presenting && !closingGroups && panel.isShown }
          }
          await wait(25)
        }
        guard remainedOpen else { exit(51) }
      }
      guard marker.button?.isEnabled != true, marker.button?.action == nil else { exit(41) }
      useBothGroups()
      await shot("start")
      await shot("blankStart")
      await click(offset: blankOffset, heldShot: "blankHeld")
      guard folded && !presenting && !panel.isShown else { exit(42) }
      await click(heldShot: "pocketHeld")
      checkPress("blankStart", "blankHeld", x: 10)
      checkPress("start", "pocketHeld", x: 155)
      await shot("opening", true)
      await wait(60)
      await shot("openingMid", true)
      await wait(250)
      await shot("both", true)
      // The wide divider is compact while the groups are open. Check the
      // original boundary and the live cover that replaced it.
      guard panel.isShown, let bar = inlineBar, revealing,
        bar.frame.maxX == (inlineWidth > 0 ? frame.minX : min(frame.minX, empty.maxX)),
        reveal.menuCoverFrames.contains(where: {
          $0.maxY == frame.maxY && $0.maxX >= bar.frame.maxX - 1
            && $0.minX <= extras[0].rect.minX
        })
      else { exit(44) }
      await click(heldShot: "openHeld")
      checkPress("both", "openHeld", x: 155)
      await shot("closing", true)
      await wait(40)
      await shot("closingMid", true)
      await wait(250)
      await shot("closed", true)
      guard !presenting && !closingGroups && inlineBar == nil && !panel.isShown else { exit(28) }
      await click()
      await wait(250)
      await click()
      await wait(10)
      await click()
      await wait(320)
      await shot("reopened", true)
      guard presenting && !closingGroups else { exit(29) }
      dismissGroups(animated: false)
      await wait(350)
      await click()
      await wait(270)
      if presenting {
        for down in [true, false] {
          CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: down)?.post(
            tap: .cghidEventTap)
        }
      }
      await wait(200)
      await shot("escape", true)
      guard presenting else { exit(26) }
      dismissGroups(animated: false)
      await wait(350)
      await click()
      await wait(40)
      await click()
      await wait(260)
      await shot("rapid", true)
      guard !presenting, !closingGroups, inlineBar == nil, !panel.isShown else { exit(52) }
      await click()
      await wait(250)
      if presenting && !hits.isEmpty && (inlineBar?.frame.width ?? 0) < 115 {
        await click(offset: min(blankOffset, floor(empty.maxX - point.x - 16)), heldShot: "outsideHeld")
        await wait(200)
        await shot("outside", true)
        guard !presenting && folded else { exit(27) }
      }
      dismissGroups()
      guard folded && !presenting else { exit(23) }
      let original = menuKeys
      menuKeys = []
      await click()
      await wait(240)
      await shot("onlyPopover", true)
      await click()
      await wait(180)
      guard !presenting && !panel.isShown else { exit(24) }
      menuKeys = Set(extras.map(\.key))
      await click()
      await wait(40)
      await shot("onlyInlineEarly")
      await wait(180)
      await shot("onlyInline")
      await click()
      await wait(500)
      guard !presenting && inlineBar == nil else { exit(25) }
      menuKeys = original
      await click(true)
      await shot("expand1")
      await wait(45)
      await shot("expandMid")
      await wait(35)
      await shot("expand2")
      await wait(90)
      await shot("expand3")
      await shot("expand4")
      await shot("expand5")
      await wait(180)
      await shot("expanded")
      guard !folded, !scanning, !presenting else { exit(35) }
      await click()
      await waitForFold()
      await wait(60)
      await shot("foldMid")
      await wait(550)
      await shot("foldEnd")
      guard reveal.visibleFrame == nil else { exit(30) }
      for type in [CGEventType.rightMouseDown, .rightMouseUp] {
        CGEvent(
          mouseEventSource: nil, mouseType: type, mouseCursorPosition: point,
          mouseButton: .right)?.post(tap: .cghidEventTap)
        await wait(100)
      }
      await wait(200)
      await shot("context", true)
      for down in [true, false] {
        CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: down)?.post(tap: .cghidEventTap)
      }
      await wait(200)
      menuKeys = []
      settings()
      for _ in 0..<60 {
        if preferences.isVisible { break }
        await wait(100)
      }
      await wait(400)
      if preferences.isVisible {
        let menu = permissionMenu()
        guard menu.items.map(\.action) == [#selector(permission), #selector(screenAccess)] else {
          exit(36)
        }
        NSLog("UX permissions %@", menu.items.map(\.title).joined(separator: ", "))
        let w = preferences.frame
        let rect = CGRect(
          x: w.minX, y: primary.frame.maxY - w.maxY, width: w.width, height: w.height)
        if let image = try? await SCScreenshotManager.captureImage(in: rect) {
          let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
          try? data.write(to: dir.appendingPathComponent("ux-settings.png"))
        }
        for permission in PocketPermission.allCases {
          let guide = permission.explanation(granted: false)
          guard guide.buttons.last?.title == L("later") else { exit(37) }
          presentPermissionGuide(guide) { exit(38) }
          await wait(450)
          guard preferences.attachedSheet === guide.window else { exit(39) }
          let frame = guide.window.frame
          let region = CGRect(
            x: frame.minX, y: primary.frame.maxY - frame.maxY, width: frame.width,
            height: frame.height)
          if let image = try? await SCScreenshotManager.captureImage(in: region) {
            let data = NSBitmapImageRep(cgImage: image).representation(
              using: .png, properties: [:])!
            try? data.write(to: dir.appendingPathComponent("ux-guide-\(permission).png"))
          }
          guide.buttons.last?.performClick(nil)
          await wait(350)
          guard preferences.attachedSheet == nil && preferences.isVisible else { exit(40) }
          NSLog("UX deferred %@", permission.name)
        }
        let list = preferences.contentView?.subviews.compactMap { $0 as? NSScrollView }.first
        guard let control = list?.documentView?.subviews.compactMap({ $0 as? NSSegmentedControl }).first,
          let action = control.action, extras.indices.contains(control.tag)
        else { exit(53) }
        let key = extras[control.tag].key
        control.selectedSegment = 1
        guard control.sendAction(action, to: control.target), menuKeys == [key] else { exit(53) }
        preview()
        await waitForFold()
        await wait(800)
        guard presenting, hits.keys.contains(where: { extras[$0].key == key }),
          !preferences.isVisible, settingsTimer == nil, dragMonitor == nil else { exit(54) }
        NSLog("UX edited placement visible inline")
        settings()
        for _ in 0..<100 {
          if preferences.isVisible { break }
          await wait(100)
        }
        guard preferences.isVisible else { exit(55) }
        preferences.performClose(nil)
        await waitForFold()
        guard !preferences.isVisible, !presenting, settingsTimer == nil else { exit(56) }
        await shot("return")
      } else { exit(55) }
    }
  }
}

extension PocketBar {
  func testMenu() {
    Task { @MainActor in
      let dir = Bundle.main.bundleURL.deletingLastPathComponent()
      let proc = Process()
      proc.executableURL = dir.appendingPathComponent("MenuFixture")
      if CommandLine.arguments.contains("--window") {
        proc.arguments = ["--window"]
      } else if CommandLine.arguments.contains("--popup-menu") {
        proc.arguments = ["--popup-menu"]
      }
      do { try proc.run() } catch {
        NSLog("Cannot run menu fixture")
        exit(46)
      }
      defer { if proc.isRunning { proc.terminate() } }
      func wait(_ ms: UInt64) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }
      await wait(1500)
      fold()
      for _ in 0..<80 {
        if folded { break }
        await wait(100)
      }
      await wait(650)
      guard
        let index = extras.firstIndex(where: { item in
          var pid: pid_t = 0
          AXUIElementGetPid(item.element, &pid)
          return pid == proc.processIdentifier
        }), let anchor = toggle.button?.window?.frame, let primary = NSScreen.screens.first
      else {
        NSLog("fixture missing")
        return
      }
      let base = primary.frame.maxY
      let rect = CGRect(x: anchor.midX - 255, y: base - anchor.maxY, width: 365, height: 155)
      @MainActor func capture(_ name: String) async {
        if let image = try? await SCScreenshotManager.captureImage(in: rect) {
          let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
          try? data.write(to: dir.appendingPathComponent("ux-" + name + ".png"))
        }
        NSLog(
          "menu test %@ folded=%d revealing=%d open=%d", name, folded ? 1 : 0, revealing ? 1 : 0,
          presenting ? 1 : 0)
      }
      let key = extras[index].key
      @MainActor func find(_ view: NSView) -> NSButton? {
        if let button = view as? IconButton, button.tag == index { return button }
        return view.subviews.compactMap(find).first
      }
      for group in ["popup", "inline"] {
        menuKeys = group == "inline" ? [key] : []
        presentGroups()
        await wait(450)
        await capture(group + "Before")

        let view = group == "inline" ? inlineBar?.contentView : panel.contentViewController?.view
        guard let view, let cell = find(view), let window = cell.window else {
          NSLog("button missing")
          return
        }
        let isWindowMode = CommandLine.arguments.contains("--window")
        let isPopupMenuMode = CommandLine.arguments.contains("--popup-menu")
        let initialPanelFrame = panel.contentViewController?.view.window?.frame
        let box = window.convertToScreen(cell.convert(cell.bounds, to: nil))
        let point = CGPoint(x: box.midX, y: base - box.midY)
        NSLog("expected center %.1f top %.1f", box.midX, box.minY - 4)
        CGEvent(
          mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point,
          mouseButton: .left)?.post(tap: .cghidEventTap)
        await wait(90)
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.45) {
          SCScreenshotManager.captureImage(in: rect) { image, _ in
            if let image {
              let data = NSBitmapImageRep(cgImage: image).representation(
                using: .png, properties: [:])!
              try? data.write(to: dir.appendingPathComponent("ux-" + group + "Anchor.png"))
            }
          }
        }
        if !isPopupMenuMode {
          DispatchQueue.global().asyncAfter(deadline: .now() + 0.85) {
            for key: CGKeyCode in [125, 36] {
              for down in [true, false] {
                CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down)?.postToPid(getpid())
              }
            }
          }
        }
        for kind in [CGEventType.leftMouseDown, .leftMouseUp] {
          let e = CGEvent(
            mouseEventSource: nil, mouseType: kind, mouseCursorPosition: point, mouseButton: .left)!
          e.post(tap: .cghidEventTap)
          await wait(25)
        }
        await wait(70)
        await capture(group + "Early")
        await wait(200)
        await capture(group + "Open")
        if isWindowMode {
          guard !panel.isShown, inlineBar?.isVisible != true, revealing else { exit(94) }
          guard let pocket = pocketPress.window?.frame,
            let screen = toggle.button?.window?.screen,
            let menu = CaptureBounds.menuBar(screen: screen.frame, primaryTop: base, slot: pocket),
            let original = Extra.frame(of: extras[index].element, screen: menu)
          else { exit(96) }
          for opening in [true, false] {
            for kind in [CGEventType.leftMouseDown, .leftMouseUp] {
              CGEvent(mouseEventSource: nil, mouseType: kind,
                mouseCursorPosition: CGPoint(x: pocket.midX, y: base - pocket.midY),
                mouseButton: .left)?.post(tap: .cghidEventTap)
              await wait(25)
            }
            await wait(150)
            guard panel.isShown == opening, revealing,
              Extra.frame(of: extras[index].element, screen: menu) == original
            else { exit(97) }
          }
        } else if isPopupMenuMode {
          let menuOpen = !activeMenuFrames(for: proc.processIdentifier).isEmpty
          guard menuOpen, presenting, popupFrames.isEmpty,
            (group == "inline" ? inlineBar?.isVisible == true : panel.isShown),
            let pocket = pocketPress.window?.frame
          else { exit(98) }
          for kind in [CGEventType.leftMouseDown, .leftMouseUp] {
            CGEvent(mouseEventSource: nil, mouseType: kind,
              mouseCursorPosition: CGPoint(x: pocket.midX, y: base - pocket.midY),
              mouseButton: .left)?.post(tap: .cghidEventTap)
            await wait(25)
          }
          await wait(400)
          guard !presenting, activeMenuFrames(for: proc.processIdentifier).isEmpty else { exit(99) }
          for kind in [CGEventType.leftMouseDown, .leftMouseUp] {
            CGEvent(mouseEventSource: nil, mouseType: kind,
              mouseCursorPosition: CGPoint(x: pocket.midX, y: base - pocket.midY),
              mouseButton: .left)?.post(tap: .cghidEventTap)
            await wait(25)
          }
          await wait(350)
          guard presenting,
            let reopened = panel.contentViewController?.view.window?.frame,
            let initialPanelFrame,
            abs(reopened.minX - initialPanelFrame.minX) <= 2
          else { exit(100) }
          NSLog("fixture popup menu verified")
        } else {
          await wait(500)
        }
        await capture(group + "Held")
        if proc.isRunning {
          for down in [true, false] {
            CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: down)?.postToPid(
              proc.processIdentifier)
          }
        }
        await wait(550)
        if CommandLine.arguments.contains("--window") {
          guard !presenting, !revealing else { exit(95) }
        }
        dismissGroups(animated: false)
        await wait(400)
      }
      NSLog("menu cases complete")
    }
  }
}

extension PocketBar {
  func testHover() {
    Task { @MainActor in
      func wait(_ ms: UInt64) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }
      for _ in 0..<100 {
        if folded { break }
        await wait(100)
      }
      await wait(650)
      useBothGroups()
      // Shorten the interval in memory only.
      let original = collapseSeconds
      collapseSeconds = 2
      defer { collapseSeconds = original }
      presentGroups()
      await wait(350)
      guard let inline = inlineBar?.frame,
        let bar = panel.contentViewController?.view.window?.frame,
        let top = NSScreen.screens.first?.frame.maxY
      else {
        NSLog("hover missing group")
        return
      }
      let initial = NSEvent.mouseLocation
      func move(_ p: CGPoint) {
        CGEvent(
          mouseEventSource: nil, mouseType: .mouseMoved,
          mouseCursorPosition: CGPoint(x: p.x, y: top - p.y), mouseButton: .left)?.post(
            tap: .cghidEventTap)
      }
      let outside = CGPoint(x: bar.midX, y: bar.minY - 40)
      var last = initial
      defer {
        if abs(NSEvent.mouseLocation.x - last.x) < 2 && abs(NSEvent.mouseLocation.y - last.y) < 2 {
          move(initial)
        }
      }
      for (label, target, delay, expected) in [
        ("inline", CGPoint(x: inline.midX, y: inline.midY), 2400, true),
        ("first exit", outside, 1300, true),
        ("popover", CGPoint(x: bar.midX, y: bar.midY), 2400, true),
        ("second exit", outside, 1500, true),
        ("timeout", outside, 900, false),
      ] {
        guard abs(NSEvent.mouseLocation.x - last.x) < 2 && abs(NSEvent.mouseLocation.y - last.y) < 2
        else {
          NSLog("hover stopped: pointer moved")
          return
        }
        move(target)
        last = target
        await wait(UInt64(delay))
        NSLog("hover %@ expected=%d actual=%d", label, expected ? 1 : 0, presenting ? 1 : 0)
        guard presenting == expected else { return }
      }
      // Click a blank window owned by a separate process. Confirm the target
      // before sending the click, so it never lands on an unrelated app.
      collapseSeconds = 0
      presentGroups()
      let process = Process()
      process.executableURL = Bundle.main.bundleURL.deletingLastPathComponent()
        .appendingPathComponent("MenuFixture")
      process.arguments = ["--outside"]
      do { try process.run() } catch {
        NSLog("Cannot run fixture")
        exit(47)
      }
      defer { if process.isRunning { process.terminate() } }
      await wait(650)
      let clickPoint = CGPoint(x: 530, y: top - 540)
      var element: AXUIElement?
      var pid: pid_t = 0
      guard
        AXUIElementCopyElementAtPosition(
          AXUIElementCreateSystemWide(), Float(clickPoint.x), Float(clickPoint.y), &element)
          == .success,
        let element, AXUIElementGetPid(element, &pid) == .success, pid == process.processIdentifier
      else {
        NSLog("outside not verified")
        return
      }
      last = CGPoint(x: 530, y: 540)
      for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
        CGEvent(
          mouseEventSource: nil, mouseType: type, mouseCursorPosition: clickPoint,
          mouseButton: .left)?.post(tap: .cghidEventTap)
        await wait(30)
      }
      await wait(180)
      NSLog(
        "outside click open=%d panel=%d inline=%d folded=%d", presenting ? 1 : 0,
        panel.isShown ? 1 : 0, inlineBar == nil ? 0 : 1, folded ? 1 : 0)
    }
  }
}

extension PocketBar {
  func testSettingsRefresh() {
    Task { @MainActor in
      func wait(_ ms: UInt64) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }
      let wasFolded = UserDefaults.standard.bool(forKey: "folded")
      await wait(700)
      settings()
      for _ in 0..<50 {
        if preferences.isVisible { break }
        await wait(100)
      }
      guard preferences.isVisible else {
        NSLog("refresh failed to open")
        return
      }
      returnToFolded = wasFolded
      let keys = extras.map(\.key)
      let placements = menuKeys
      let originalView = preferences.contentView
      let process = Process()
      process.executableURL = Bundle.main.bundleURL.deletingLastPathComponent()
        .appendingPathComponent("MenuFixture")
      do { try process.run() } catch {
        NSLog("Cannot run fixture")
        exit(47)
      }
      defer { if process.isRunning { process.terminate() } }
      for _ in 0..<48 {
        if extras.count > keys.count { break }
        await wait(100)
      }
      let added = extras.count == keys.count + 1 && preferences.contentView !== originalView
      let refreshedView = preferences.contentView
      NSLog("refresh added=%d initial=%d current=%d", added ? 1 : 0, keys.count, extras.count)
      await wait(1800)
      NSLog("refresh unchanged view=%d", preferences.contentView === refreshedView ? 1 : 0)
      process.terminate()
      for _ in 0..<50 {
        if extras.map(\.key) == keys { break }
        await wait(100)
      }
      NSLog(
        "refresh removed=%d preserved=%d",
        extras.map(\.key) == keys && preferences.contentView !== refreshedView ? 1 : 0,
        menuKeys == placements ? 1 : 0)
      preferences.performClose(nil)
      NSLog("refresh stopped=%d", settingsTimer == nil && dragMonitor == nil ? 1 : 0)
    }
  }
}
