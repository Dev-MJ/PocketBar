import Cocoa
import ScreenCaptureKit

struct Extra {
  let element: AXUIElement
  let name: String
  let key: String
  let rect: CGRect
  var snapshot: NSImage?
  var isMonochrome = false
  var usingCachedSnapshot = false
  var appIcon: NSImage?
  var menuElement: AXUIElement?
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

  static func capture(_ source: [Extra], screen: CGRect, completion: @escaping ([Extra]) -> Void) {
    guard !source.isEmpty, CGPreflightScreenCaptureAccess() else {
      completion(source)
      return
    }
    let eligible: [(Int, CGRect)] = source.indices.compactMap { i in
      guard let rect = CaptureBounds.capturableRect(source[i].rect, in: screen) else { return nil }
      return (i, rect)
    }
    guard let strip = CaptureBounds.strip(for: eligible.map(\.1), in: screen) else {
      completion(source)
      return
    }
    SCScreenshotManager.captureImage(in: strip) { image, error in
      DispatchQueue.main.async {
        if let error { NSLog("PocketBar capture failed code=%ld", (error as NSError).code) }
        var result = source
        if let image {
          for (i, rect) in eligible {
            if let cropped = cropSnapshot(image, in: strip, for: rect)
            {
              result[i].snapshot = cropped.image
              result[i].isMonochrome = cropped.monochrome
            }
          }
        }
        completion(result)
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
    _ items: [Extra], menu: CGRect, area: CGRect, valid: @escaping () -> Bool,
    completion: @escaping ([Extra]) -> Void
  ) {
    DispatchQueue.global(qos: .userInitiated).async {
      let positions = items.indices.compactMap { i -> (Int, CGRect)? in
        guard items[i].snapshot == nil,
          let raw = frame(of: items[i].element, screen: menu),
          let rect = CaptureBounds.capturableRect(raw, in: area)
        else { return nil }
        return (i, rect)
      }
      DispatchQueue.main.async {
        guard valid(), !positions.isEmpty else { completion(items); return }
        let pending = positions.map { i, rect in
          Extra(element: items[i].element, name: items[i].name, key: items[i].key, rect: rect)
        }
        capture(pending, screen: area) { crops in
          var result = items
          for ((i, _), crop) in zip(positions, crops) {
            result[i].snapshot = crop.snapshot
            result[i].isMonochrome = crop.isMonochrome
          }
          completion(result)
        }
      }
    }
  }

  // Capture the order before folding. Obscured items may keep stale positions.
  static func scan(_ apps: [NSRunningApplication], before limit: CGFloat, screen: CGRect) -> [Extra]
  {
    var result = [Extra]()
    for app in apps {
      let root = AXUIElementCreateApplication(app.processIdentifier)
      AXUIElementSetMessagingTimeout(root, 0.18)
      guard let bar = read(root, "AXExtrasMenuBar"), CFGetTypeID(bar) == AXUIElementGetTypeID(),
        let children = read(bar as! AXUIElement, "AXChildren") as? [AXUIElement]
      else { continue }
      var counts = [String: Int]()
      for item in children {
        let identifier = read(item, "AXIdentifier") as? String ?? ""
        let ordinal = counts[identifier, default: 0]
        counts[identifier] = ordinal + 1
        guard let rect = frame(of: item, screen: screen), rect.minX < limit else { continue }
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
            menuElement: menuChild(item)))
      }
    }
    return result.sorted { $0.x < $1.x }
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
