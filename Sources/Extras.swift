import Cocoa
import ScreenCaptureKit

struct Extra {
  enum CaptureQuality: Int, Comparable {
    case composite = 0
    case mirrorDirect = 1
    case activeDirect = 2

    static func < (lhs: CaptureQuality, rhs: CaptureQuality) -> Bool {
      lhs.rawValue < rhs.rawValue
    }
  }

  let element: AXUIElement
  let name: String
  let key: String
  let rect: CGRect
  var snapshot: NSImage?
  var isMonochrome = false
  var captureQuality: CaptureQuality = .composite
  var usingCachedSnapshot = false
  var appIcon: NSImage?
  var menuElement: AXUIElement?
  var bundleID = ""
  var captureRect: CGRect? = nil
  var displayImage: NSImage {
    if let snapshot { return snapshot }
    let fallback =
      ((appIcon ?? NSImage(named: NSImage.applicationIconName))?.copy() as? NSImage)
      ?? NSImage(size: NSSize(width: 20, height: 20))
    fallback.size = NSSize(width: 20, height: 20)
    return fallback
  }

  func extraBarImage(mode: IconTintMode) -> NSImage {
    guard let snapshot else { return displayImage }
    let image = (snapshot.copy() as? NSImage) ?? snapshot
    image.isTemplate = isMonochrome && mode != .original
    return image
  }

  func extraBarTintColor(mode: IconTintMode, customColor: NSColor) -> NSColor? {
    guard snapshot != nil, isMonochrome, mode == .custom else { return nil }
    return customColor
  }
  var x: CGFloat { rect.minX }
  var width: CGFloat { min(130, max(34, ceil(snapshot?.size.width ?? 24) + 8)) }

  // Keep only individual crops in memory. Never request access while scanning.
  static func crop(_ image: CGImage, in strip: CGRect, for rect: CGRect) -> NSImage? {
    cropSnapshot(image, in: strip, for: rect)?.image
  }

  static func cropSnapshot(_ image: CGImage, in strip: CGRect, for rect: CGRect) -> (
    image: NSImage, monochrome: Bool
  )? {
    guard strip.contains(rect), !rect.isEmpty else { return nil }
    let sx = CGFloat(image.width) / strip.width
    let sy = CGFloat(image.height) / strip.height
    let box = CGRect(
      x: (rect.minX - strip.minX) * sx, y: (rect.minY - strip.minY) * sy,
      width: rect.width * sx, height: rect.height * sy)
    guard let crop = image.cropping(to: box.integral), let pixels = IconTransparency.extract(crop)
    else { return nil }
    let ratio = min(1, 22 / rect.height, 122 / rect.width)
    let snapshot = NSImage(
      cgImage: pixels, size: NSSize(width: rect.width * ratio, height: rect.height * ratio))
    return (snapshot, IconTransparency.isMonochrome(pixels))
  }

  static func cropDirect(_ image: CGImage, in strip: CGRect, for rect: CGRect) -> (
    image: NSImage, monochrome: Bool
  )? {
    guard strip.contains(rect), !rect.isEmpty else { return nil }
    let sx = CGFloat(image.width) / strip.width
    let sy = CGFloat(image.height) / strip.height
    let box = CGRect(
      x: (rect.minX - strip.minX) * sx, y: (rect.minY - strip.minY) * sy,
      width: rect.width * sx, height: rect.height * sy)
    guard let crop = image.cropping(to: box.integral), IconTransparency.hasVisibleInk(crop)
    else { return nil }
    let ratio = min(1, 22 / rect.height, 122 / rect.width)
    let snapshot = NSImage(
      cgImage: crop, size: NSSize(width: rect.width * ratio, height: rect.height * ratio))
    return (snapshot, IconTransparency.isMonochrome(crop))
  }

  static func capture(
    _ source: [Extra], screen: CGRect, mirror: Bool = false,
    completion: @escaping ([Extra]) -> Void
  ) {
    guard !source.isEmpty, CGPreflightScreenCaptureAccess() else {
      completion(source)
      return
    }
    let eligible: [(Int, CGRect)] = source.indices.compactMap { i in
      let targetRect = source[i].captureRect ?? source[i].rect
      guard let rect = CaptureBounds.capturableRect(targetRect, in: screen) else { return nil }
      return (i, rect)
    }
    guard let strip = CaptureBounds.strip(for: eligible.map(\.1), in: screen) else {
      completion(source)
      return
    }
    func fallbackComposite() {
      // Inactive mirrors can show only the wallpaper at a hidden slot.
      // Prefer the cached glyph or app icon to a crop of that wallpaper.
      guard !mirror else { completion(source); return }
      SCScreenshotManager.captureImage(in: strip) { image, error in
        DispatchQueue.main.async {
          if let error { NSLog("PocketBar capture failed code=%ld", (error as NSError).code) }
          var result = source
          if let image {
            for (i, rect) in eligible {
              if let cropped = cropSnapshot(image, in: strip, for: rect) {
                result[i].snapshot = cropped.image
                result[i].isMonochrome = cropped.monochrome
                result[i].captureQuality = .composite
              }
            }
          }
          completion(result)
        }
      }
    }
    // Capture only Layer-25 status bar windows over a transparent background so
    // the translucent Liquid Glass menu bar never mixes desktop wallpaper into icons.
    let statusLayer = NSWindow.Level.statusBar.rawValue
    var displayScales = [CGDirectDisplayID: CGFloat]()
    for s in NSScreen.screens {
      if let id = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID {
        displayScales[id] = s.backingScaleFactor
      }
    }
    SCShareableContent.getExcludingDesktopWindows(true, onScreenWindowsOnly: true) { content, _ in
      guard let content,
        let display = content.displays.first(where: { $0.frame.intersects(strip) })
      else {
        fallbackComposite()
        return
      }
      let statusWindows = content.windows.filter { window in
        window.windowLayer == statusLayer && window.frame.height > 0 && window.frame.height <= 64
          && abs(window.frame.minY - strip.minY) <= 6 && window.frame.intersects(strip)
      }
      guard !statusWindows.isEmpty else {
        fallbackComposite()
        return
      }
      let scale = displayScales[display.displayID] ?? 2
      let localStrip = CGRect(
        x: strip.minX - display.frame.minX,
        y: strip.minY - display.frame.minY,
        width: strip.width,
        height: strip.height)
      let filter = SCContentFilter(display: display, including: statusWindows)
      let config = SCStreamConfiguration()
      config.sourceRect = localStrip
      config.width = max(1, Int((localStrip.width * scale).rounded()))
      config.height = max(1, Int((localStrip.height * scale).rounded()))
      config.backgroundColor = .clear
      config.showsCursor = false
      config.ignoreShadowsDisplay = true
      config.ignoreGlobalClipDisplay = true
      config.captureResolution = .best
      SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) { image, _ in
        DispatchQueue.main.async {
          guard let image else {
            fallbackComposite()
            return
          }
          var result = source
          var capturedAny = false
          for (i, rect) in eligible {
            if let cropped = cropDirect(image, in: strip, for: rect) {
              result[i].snapshot = cropped.image
              result[i].isMonochrome = cropped.monochrome
              result[i].captureQuality = mirror ? .mirrorDirect : .activeDirect
              capturedAny = true
            }
          }
          if capturedAny {
            completion(result)
          } else {
            fallbackComposite()
          }
        }
      }
    }
  }

  static func read(_ item: AXUIElement, _ attribute: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(item, attribute as CFString, &value) == .success else {
      return nil
    }
    return value
  }

  static func frame(of item: AXUIElement, screen: CGRect) -> CGRect? {
    guard let value = read(item, "AXPosition"), CFGetTypeID(value) == AXValueGetTypeID() else {
      return nil
    }
    var point = CGPoint.zero
    guard AXValueGetValue(value as! AXValue, .cgPoint, &point),
      point.x.isFinite, point.x >= screen.minX,
      abs(point.y - screen.minY) < 40
    else { return nil }
    var size = CGSize.zero
    guard let sizeValue = read(item, "AXSize"), CFGetTypeID(sizeValue) == AXValueGetTypeID(),
      AXValueGetValue(sizeValue as! AXValue, .cgSize, &size),
      size.width.isFinite, size.width > 0, size.width <= screen.width, size.height > 0,
      size.height <= 64
    else { return nil }
    let rect = CGRect(origin: point, size: size).intersection(screen)
    guard !rect.isNull, !rect.isEmpty else { return nil }
    return rect
  }

  static func retryMissing(
    _ items: [Extra], menu: CGRect, area: CGRect, mirror: Bool = false, valid: @escaping () -> Bool,
    completion: @escaping ([Extra]) -> Void
  ) {
    DispatchQueue.global(qos: .userInitiated).async {
      let positions = items.indices.compactMap { i -> (Int, CGRect)? in
        guard items[i].snapshot == nil else { return nil }
        if let mirrorRect = items[i].captureRect {
          guard let rect = CaptureBounds.capturableRect(mirrorRect, in: area) else { return nil }
          return (i, rect)
        }
        guard let raw = frame(of: items[i].element, screen: menu),
          let rect = CaptureBounds.capturableRect(raw, in: area)
        else { return nil }
        return (i, rect)
      }
      DispatchQueue.main.async {
        guard valid(), !positions.isEmpty else { completion(items); return }
        let pending = positions.map { i, rect in
          Extra(element: items[i].element, name: items[i].name, key: items[i].key, rect: rect)
        }
        capture(pending, screen: area, mirror: mirror) { crops in
          var result = items
          for ((i, _), crop) in zip(positions, crops) {
            result[i].snapshot = crop.snapshot
            result[i].isMonochrome = crop.isMonochrome
            result[i].captureQuality = crop.captureQuality
          }
          completion(result)
        }
      }
    }
  }

  // Capture all status items on the active menu bar row without filtering by divider X.
  static func scanAll(_ apps: [NSRunningApplication], screen: CGRect) -> [Extra] {
    var result = [Extra]()
    for app in apps {
      let root = AXUIElementCreateApplication(app.processIdentifier)
      AXUIElementSetMessagingTimeout(root, 0.18)
      guard let bar = read(root, "AXExtrasMenuBar"), CFGetTypeID(bar) == AXUIElementGetTypeID(),
        let children = read(bar as! AXUIElement, "AXChildren") as? [AXUIElement]
      else { continue }
      let bundleID = app.bundleIdentifier ?? ""
      var counts = [String: Int]()
      for item in children {
        let identifier = read(item, "AXIdentifier") as? String ?? ""
        let ordinal = counts[identifier, default: 0]
        counts[identifier] = ordinal + 1
        guard let rect = frame(of: item, screen: screen) else { continue }
        let key =
          (app.bundleIdentifier ?? app.executableURL?.path ?? String(app.processIdentifier))
          + "/" + identifier + "/" + String(ordinal)
        let name = app.localizedName ?? L("menu")
        let detail = ["AXTitle", "AXDescription", "AXHelp"].compactMap { read(item, $0) as? String }
          .first { !$0.isEmpty && $0 != name }
        result.append(
          Extra(
            element: item, name: name + (detail.map { " · " + $0 } ?? ""),
            key: key, rect: rect, appIcon: app.icon,
            menuElement: menuChild(item), bundleID: bundleID))
      }
    }
    return result.sorted { $0.x < $1.x }
  }

  // Capture the order before folding. Obscured items may keep stale positions.
  static func scan(_ apps: [NSRunningApplication], before limit: CGFloat, screen: CGRect) -> [Extra]
  {
    scanAll(apps, screen: screen).filter { $0.rect.minX < limit }
  }

  // Scan items pushed off-screen to the left of the collapsed divider (x < limit).
  // Used on standalone notched displays after folding to recover any item that
  // MenuBarAgent temporarily reordered right of a notch-obscured divider while unfolded.
  static func scanOffscreen(
    _ apps: [NSRunningApplication], before limit: CGFloat, menuY: CGFloat, maxWidth: CGFloat
  ) -> [Extra] {
    var result = [Extra]()
    for app in apps {
      let root = AXUIElementCreateApplication(app.processIdentifier)
      AXUIElementSetMessagingTimeout(root, 0.18)
      guard let bar = read(root, "AXExtrasMenuBar"), CFGetTypeID(bar) == AXUIElementGetTypeID(),
        let children = read(bar as! AXUIElement, "AXChildren") as? [AXUIElement]
      else { continue }
      let bundleID = app.bundleIdentifier ?? ""
      var counts = [String: Int]()
      for item in children {
        let identifier = read(item, "AXIdentifier") as? String ?? ""
        let ordinal = counts[identifier, default: 0]
        counts[identifier] = ordinal + 1
        guard let value = read(item, "AXPosition"), CFGetTypeID(value) == AXValueGetTypeID() else {
          continue
        }
        var point = CGPoint.zero
        guard AXValueGetValue(value as! AXValue, .cgPoint, &point),
          point.x.isFinite, point.x < limit, abs(point.y - menuY) < 40
        else { continue }
        var size = CGSize.zero
        guard let sizeValue = read(item, "AXSize"), CFGetTypeID(sizeValue) == AXValueGetTypeID(),
          AXValueGetValue(sizeValue as! AXValue, .cgSize, &size),
          size.width.isFinite, size.width > 0, size.width <= maxWidth,
          size.height > 0, size.height <= 64
        else { continue }
        let key =
          (app.bundleIdentifier ?? app.executableURL?.path ?? String(app.processIdentifier))
          + "/" + identifier + "/" + String(ordinal)
        let name = app.localizedName ?? L("menu")
        let detail = ["AXTitle", "AXDescription", "AXHelp"].compactMap { read(item, $0) as? String }
          .first { !$0.isEmpty && $0 != name }
        result.append(
          Extra(
            element: item, name: name + (detail.map { " · " + $0 } ?? ""),
            key: key, rect: CGRect(origin: point, size: size), appIcon: app.icon,
            menuElement: menuChild(item), bundleID: bundleID))
      }
    }
    return result.sorted { $0.x < $1.x }
  }

  // On a notched display, macOS 26 MenuBarAgent can hide items behind the notch
  // and reorder an overflowing left-of-divider item (e.g. RunCat bar meter) to
  // the right of the divider. When an unnotched mirrored display is connected,
  // read the true left-of-divider order and capture directly from that display.
  static func mirrorPlan(
    allItems: [Extra], localLeftCount: Int, screens: [(frame: CGRect, notched: Bool)],
    primaryTop: CGFloat, activeRightArea: CGRect?, dividerX: CGFloat, dividerWidth: CGFloat,
    pocketWidth: CGFloat
  ) -> (items: [Extra], area: CGRect)? {
    let unnotched = screens.filter { !$0.notched }.sorted { $0.frame.width > $1.frame.width }
    guard !unnotched.isEmpty,
      let pocketBundleID = Bundle.main.bundleIdentifier,
      let raw = CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as? [[String: Any]]
    else { return nil }
    let statusLayer = NSWindow.Level.statusBar.rawValue
    let candidates = allItems.enumerated().map { idx, item in
      CaptureBounds.AXCandidate(index: idx, bundleID: item.bundleID, rect: item.rect)
    }
    for mirror in unnotched {
      let cgY = primaryTop - mirror.frame.maxY
      let slots: [CaptureBounds.MirrorSlot] = raw.compactMap { window in
        guard window[kCGWindowLayer as String] as? Int == statusLayer,
          let bounds = window[kCGWindowBounds as String] as? NSDictionary,
          let frame = CGRect(dictionaryRepresentation: bounds),
          !frame.isEmpty, frame.height > 0, frame.height <= 48,
          abs(frame.minY - cgY) <= 3,
          frame.minX >= mirror.frame.minX - 2, frame.maxX <= mirror.frame.maxX + 2
        else { return nil }
        let name = window[kCGWindowName as String] as? String ?? ""
        return CaptureBounds.MirrorSlot(bundleID: name, frame: frame)
      }
      guard
        let found = CaptureBounds.mirrorSlotsBeforeBoundary(
          windows: slots, pocketBundleID: pocketBundleID,
          dividerWidth: dividerWidth, pocketWidth: pocketWidth)
      else { continue }
      let matched = CaptureBounds.matchMirrorSlots(found.slots, to: candidates, dividerX: dividerX)
      guard matched.count >= localLeftCount else { continue }
      let items = matched.map { pair -> Extra in
        var item = allItems[pair.index]
        // If this item is already visible on the active notched display (e.g. RunCat
        // promoted right of the notch), capture it directly from the active display
        // at full opacity rather than from the dimmed inactive mirror display.
        if let activeRightArea,
          CaptureBounds.capturableRect(item.rect, in: activeRightArea) != nil
        {
          item.captureRect = nil
        } else {
          item.captureRect = pair.captureRect
        }
        return item
      }
      let area = CGRect(
        x: mirror.frame.minX, y: cgY,
        width: max(0, found.boundaryX - mirror.frame.minX),
        height: found.boundaryHeight)
      guard !area.isEmpty else { continue }
      return (items, area)
    }
    return nil
  }

  func open() -> Bool {
    AXUIElementSetMessagingTimeout(element, 0.15)
    let status = AXUIElementPerformAction(element, kAXPressAction as CFString)
    if status == .actionUnsupported {
      let menu = AXUIElementPerformAction(element, kAXShowMenuAction as CFString)
      return menu == .success || menu == .cannotComplete
    }
    return status == .success || status == .cannotComplete
  }
}
