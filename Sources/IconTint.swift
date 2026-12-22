import Cocoa

enum IconTintMode: String, CaseIterable {
  case auto
  case original
  case custom

  var title: String {
    switch self {
    case .auto: return L("tint.auto")
    case .original: return L("tint.original")
    case .custom: return L("tint.custom")
    }
  }
}

enum IconTint {
  private static let modeKey = "iconTintMode"
  private static let colorKey = "iconTintColor"

  static func loadMode() -> IconTintMode {
    guard let raw = UserDefaults.standard.string(forKey: modeKey),
      let mode = IconTintMode(rawValue: raw)
    else { return .auto }
    return mode
  }

  static func saveMode(_ mode: IconTintMode) {
    UserDefaults.standard.set(mode.rawValue, forKey: modeKey)
  }

  static func loadColor() -> NSColor {
    guard let components = UserDefaults.standard.array(forKey: colorKey) as? [Double],
      components.count == 4
    else { return .white }
    return NSColor(
      srgbRed: components[0], green: components[1], blue: components[2], alpha: components[3])
  }

  static func saveColor(_ color: NSColor) {
    let srgb = color.usingColorSpace(.sRGB) ?? color
    UserDefaults.standard.set(
      [
        Double(srgb.redComponent), Double(srgb.greenComponent), Double(srgb.blueComponent),
        Double(srgb.alphaComponent),
      ],
      forKey: colorKey)
  }
}
