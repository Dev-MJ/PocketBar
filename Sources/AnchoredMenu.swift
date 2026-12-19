import Cocoa

extension Extra {
  static func menuChild(_ element: AXUIElement) -> AXUIElement? {
    let children = read(element, "AXChildren") as? [AXUIElement] ?? []
    return children.first { read($0, "AXRole") as? String == "AXMenu" }
  }

  // Keep a reference to the menu while the status item is still visible.
  // MenuBarAgent can invalidate the parent when it moves off screen.
  static func menuItems(_ menu: AXUIElement, depth: Int = 0) -> [MenuEntry] {
    guard depth < 8, let items = read(menu, "AXChildren") as? [AXUIElement] else { return [] }
    return items.compactMap { item in
      guard read(item, "AXRole") as? String == "AXMenuItem" else { return nil }
      let title = read(item, "AXTitle") as? String ?? ""
      let mark = read(item, "AXMenuItemMarkChar") as? String ?? ""
      let enabled = read(item, "AXEnabled") as? Bool ?? true
      let children = menuChild(item).map { menuItems($0, depth: depth + 1) } ?? []
      return MenuEntry(
        item: item, title: title, enabled: enabled, marked: !mark.isEmpty, children: children)
    }
  }
}

struct MenuEntry {
  let item: AXUIElement
  let title: String
  let enabled: Bool
  let marked: Bool
  let children: [MenuEntry]
}

private final class MenuCommand: NSObject {
  let element: AXUIElement
  init(_ element: AXUIElement) { self.element = element }
  @objc func selectCommand(_ sender: NSMenuItem) {
    let status = AXUIElementPerformAction(element, kAXPressAction as CFString)
    if status != .success && status != .cannotComplete { NSSound.beep() }
    #if UX_TEST
      NSLog("command status %d", status.rawValue)
    #endif
  }
}

extension PocketBar {
  private func menuForEntries(_ entries: [MenuEntry]) -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false
    for entry in entries {
      if entry.title.isEmpty {
        if menu.items.last?.isSeparatorItem == false { menu.addItem(.separator()) }
        continue
      }
      let row = NSMenuItem(title: entry.title, action: nil, keyEquivalent: "")
      row.state = entry.marked ? .on : .off
      row.isEnabled = entry.enabled
      if !entry.children.isEmpty {
        row.submenu = menuForEntries(entry.children)
      } else {
        let command = MenuCommand(entry.item)
        row.representedObject = command
        row.target = command
        row.action = #selector(MenuCommand.selectCommand(_:))
      }
      menu.addItem(row)
    }
    if menu.items.last?.isSeparatorItem == true { menu.removeItem(at: menu.numberOfItems - 1) }
    return menu
  }

  func showAnchored(_ entries: [MenuEntry], below box: CGRect) -> Bool {
    guard !entries.isEmpty else { return false }
    let menu = menuForEntries(entries)
    guard menu.numberOfItems > 0 else { return false }
    let screen = NSScreen.screens.first(where: {
      $0.frame.contains(CGPoint(x: box.midX, y: box.midY))
    })
    let width = menu.size.width
    var x = box.midX - width / 2
    if let bounds = screen?.visibleFrame {
      x = max(bounds.minX + 4, min(x, bounds.maxX - width - 4))
    }
    let point = NSPoint(x: x, y: box.minY - 7)
    var tips = [(NSView, String)]()
    func clearTips(_ view: NSView) {
      if let tip = view.toolTip {
        tips.append((view, tip))
        view.toolTip = nil
      }
      view.subviews.forEach(clearTips)
    }
    if let view = inlineBar?.contentView { clearTips(view) }
    if let view = panel.contentViewController?.view { clearTips(view) }
    collapseTimer?.invalidate()
    trackingMenu = true
    menu.popUp(positioning: nil, at: point, in: nil)
    trackingMenu = false
    for (view, tip) in tips { view.toolTip = tip }
    restartCollapseTimer()
    return true
  }
}
