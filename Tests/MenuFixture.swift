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
      w.isReleasedWhenClosed = false
      w.orderFrontRegardless()
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
        NSLog("fixture window %@", NSStringFromRect(w.frame))
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { w.close() }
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
      item.button?.target = target
      item.button?.action = #selector(Target.popup)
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
