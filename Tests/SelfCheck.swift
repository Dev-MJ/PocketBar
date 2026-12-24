import Cocoa

extension PocketBar {
  func check() {
    after(0.65) {
      guard self.sample?.button?.window?.occlusionState.contains(.visible) == true else { exit(1) }
      self.show()
      print("setup", self.panel.contentSize)
      guard self.panel.contentSize.width > 180, self.panel.contentSize.height > 75 else { exit(7) }
      self.fold()
      self.after(0.85) {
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
          let button = NSButton()
          button.tag = 0
          self.activate(button)
          self.after(0.8) {
            print("action received", self.pressed)
            guard self.pressed, !self.revealing, self.presenting, self.inlineBar?.isVisible == true,
              self.panel.isShown
            else { exit(5) }
            self.endReveal()
            self.after(0.4) {
              guard self.sample?.button?.window?.occlusionState.contains(.visible) == false else {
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
