import Cocoa

extension PocketBar {
  // No AX scanning, synthetic clicks or changes to login items and permissions.
  func testLayout() {
    Task { @MainActor in
      func wait(_ ms: UInt64) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }
      await wait(700)
      folded = true
      update()
      await wait(650)
      let widths: [CGFloat] = [20, 27.4, 69.6, 122, 20, 32.3, 44, 52, 20, 20]
      extras = (0..<22).map { i in
        let size = NSSize(width: widths[i % widths.count], height: 22)
        let image = NSImage(size: size, flipped: false) { rect in
          NSColor.white.setFill()
          rect.fill()
          return true
        }
        return Extra(
          element: AXUIElementCreateApplication(getpid()), name: "Demo \(i)",
          key: "sample.\(i)", rect: .zero, snapshot: image)
      }
      menuKeys = Set(extras.map(\.key))
      presentGroups()
      await wait(550)
      guard let strip = inlineBar, let view = strip.contentView,
        let popup = panel.contentViewController?.view, panel.isShown
      else { exit(61) }
      let cells = view.subviews.compactMap { $0 as? IconButton }
      let overflow = popup.subviews.flatMap { $0.subviews }.compactMap { $0 as? IconButton }
      NSLog(
        "Layout inline=%ld overflow=%ld strip=%@ slot=%@ spacer=%@", cells.count, overflow.count,
        NSStringFromRect(strip.frame), NSStringFromRect(toggle.button!.window!.frame),
        NSStringFromRect((spacer ?? marker).button!.window!.frame))
      guard cells.count >= 2, cells.count + overflow.count == extras.count,
        Set((cells + overflow).map(\.tag)) == Set(extras.indices)
      else { exit(62) }
      for (group, container) in [(cells, view), (overflow, popup)] {
        var occupied = [CGRect]()
        for cell in group {
          let box = cell.convert(cell.bounds, to: container)
          guard container.bounds.contains(box), box.width >= cell.image!.size.width + 8,
            !occupied.contains(where: { $0.intersects(box) })
          else {
            NSLog("Bad layout %@ in %@", NSStringFromRect(box), NSStringFromRect(container.bounds))
            exit(63)
          }
          occupied.append(box)
        }
      }
      guard let button = toggle.button, let image = button.image, image.isTemplate,
        image.size.width == 19 + inlineWidth, let slot = button.window,
        strip.frame.maxX == slot.frame.minX + inlineWidth,
        pocketPress.window?.collectionBehavior.contains(.canJoinAllSpaces) == true
      else { exit(68) }
      NSWorkspace.shared.notificationCenter.post(
        name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
      await wait(500)
      guard !presenting, inlineWidth == 0, inlineBar == nil, !panel.isShown,
        button.image?.size.width == 19, folded
      else { exit(69) }
      NSLog("Native pocket retained across simulated Space transition")
      folded = false
      update()
      showSettings()
      await wait(350)
      guard let check = loginCheckbox, check.window === preferences, check.title == L("login"),
        !check.isHiddenOrHasHiddenAncestor
      else { exit(64) }
      for permission in PocketPermission.allCases {
        for request in [true, false] {
          let guide = permission.explanation(granted: false, request: request)
          guard guide.buttons.first?.title == L(request ? "permission.request" : "open.settings"),
            guide.buttons.last?.title == L("later")
          else { exit(65) }
          presentPermissionGuide(guide) { exit(66) }
          await wait(300)
          guide.buttons.last?.performClick(nil)
          await wait(350)
          guard preferences.attachedSheet == nil else { exit(67) }
        }
      }
      NSLog("Layout and permission checks passed")
      NSApp.terminate(nil)
    }
  }
}
