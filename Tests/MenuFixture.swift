import Cocoa

@main
struct MenuFixture {
  final class Target: NSObject {
    var window: NSWindow?
    @objc func popup() {
      let w = NSWindow(
        contentRect: NSRect(x: 450, y: 500, width: 160, height: 90),
        styleMask: [.titled, .closable], backing: .buffered, defer: false)
      window = w
      w.title = "Test popup"
      w.level = .mainMenu
      if let slot = statusButton?.window {
        w.setFrameTopLeftPoint(NSPoint(x: slot.frame.midX - 80, y: slot.frame.minY - 2))
      }
      w.isReleasedWhenClosed = false
      w.orderFrontRegardless()
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
        NSLog("fixture window %@", NSStringFromRect(w.frame))
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { w.close() }
    }
    weak var statusButton: NSStatusBarButton?
    var menu: NSMenu?
    @objc func popUpMenu() {
      guard let menu, let button = statusButton else { return }
      menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -4), in: button)
    }
    @objc func act() { NSLog("fixture action received") }
  }
  static func main() {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    if CommandLine.arguments.contains("--outside") {
      let blank = NSWindow(
        contentRect: NSRect(x: 450, y: 500, width: 160, height: 90), styleMask: [.titled],
        backing: .buffered, defer: false)
      blank.title = "PocketBar check"
      blank.level = .floating
      blank.orderFrontRegardless()
      NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
        NSLog("outside received")
        return event
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 4) { app.terminate(nil) }
      withExtendedLifetime(blank) { app.run() }
      return
    }
    let item = NSStatusBar.system.statusItem(withLength: 24)
    item.button?.title = "◆"
    let menu = NSMenu()
    let target = Target()
    menu.addItem(withTitle: "PocketBar Test", action: #selector(Target.act), keyEquivalent: "")
      .target = target
    menu.addItem(withTitle: "Disabled", action: nil, keyEquivalent: "")
    if CommandLine.arguments.contains("--window") {
      target.statusButton = item.button
      item.button?.target = target
      item.button?.action = #selector(Target.popup)
    } else if CommandLine.arguments.contains("--popup-menu") {
      target.statusButton = item.button
      target.menu = menu
      item.button?.target = target
      item.button?.action = #selector(Target.popUpMenu)
    } else {
      item.menu = menu
    }
    for kind in [NSMenu.didBeginTrackingNotification, NSMenu.didEndTrackingNotification] {
      NotificationCenter.default.addObserver(forName: kind, object: menu, queue: .main) { _ in
        NSLog("fixture %@", kind.rawValue)
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 18) { app.terminate(nil) }
    withExtendedLifetime((item, target)) { app.run() }
  }
}
