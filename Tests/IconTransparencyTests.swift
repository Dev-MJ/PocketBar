import CoreGraphics

@main
struct IconTransparencyTests {
  static func main() {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    for ink: CGFloat in [0.0, 0.32, 1.0] {
      let ctx = CGContext(
        data: nil, width: 36, height: 36, bitsPerComponent: 8,
        bytesPerRow: 144, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      for y in 0..<36 {
        ctx.setFillColor(red: 0.28, green: 0.39, blue: 0.5 + CGFloat(y) / 360, alpha: 1)
        ctx.fill(CGRect(x: 0, y: y, width: 36, height: 1))
      }
      precondition(IconTransparency.extract(ctx.makeImage()!) == nil)
      ctx.setFillColor(red: ink, green: ink, blue: ink, alpha: 1)
      ctx.fill(CGRect(x: 9, y: 9, width: 18, height: 18))
      ctx.setFillColor(red: ink, green: ink, blue: ink, alpha: 0.5)
      ctx.fill(CGRect(x: 8, y: 9, width: 1, height: 18))
      let image = IconTransparency.extract(ctx.makeImage()!)!
      let data = image.dataProvider!.data!
      let bytes = CFDataGetBytePtr(data)!
      for y in 0..<36 {
        for x in 0..<36 {
          let offset = y * image.bytesPerRow + x * 4
          let alpha = bytes[offset + 3]
          if (9..<27).contains(y) && (9..<27).contains(x) {
            precondition(alpha == 255)
          } else if (9..<27).contains(y) && x == 8 {
            precondition((118...138).contains(alpha))
            for channel in 0..<3 {
              precondition(abs(Int(bytes[offset + channel]) - Int(ink * CGFloat(alpha))) < 5)
            }
          } else {
            precondition(alpha == 0)
          }
        }
      }
    }
    // A grainy background with a menu bar divider and a contaminated sample.
    let noisy = CGContext(
      data: nil, width: 64, height: 48, bitsPerComponent: 8, bytesPerRow: 256, space: space,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    for y in 0..<48 {
      for x in 0..<64 {
        let grain = CGFloat((x * 37 + y * 29) % 17 - 8) / 255
        let base = 0.4 + CGFloat(y) / 480 + grain
        noisy.setFillColor(gray: base, alpha: 1)
        noisy.fill(CGRect(x: x, y: y, width: 1, height: 1))
      }
    }
    precondition(IconTransparency.extract(noisy.makeImage()!) == nil)
    noisy.setFillColor(gray: 0.52, alpha: 1)
    noisy.fill(CGRect(x: 44, y: 23, width: 4, height: 2))
    noisy.setFillColor(gray: 1, alpha: 1)
    noisy.fill(CGRect(x: 0, y: 0, width: 64, height: 1))
    noisy.fill(CGRect(x: 7, y: 45, width: 1, height: 1))
    noisy.fill(CGRect(x: 28, y: 12, width: 2, height: 24))
    noisy.fill(CGRect(x: 34, y: 23, width: 2, height: 2))
    let result = IconTransparency.extract(noisy.makeImage()!)!
    let pixels = result.dataProvider!.data!
    let rgba = CFDataGetBytePtr(pixels)!
    var noise = 0
    for y in 0..<48 {
      for x in 0..<64 {
        let a = rgba[y * result.bytesPerRow + x * 4 + 3]
        if (28..<30).contains(x) && (12..<36).contains(y)
          || (34..<36).contains(x) && (23..<25).contains(y)
        {
          precondition(a > 220)
        } else if a != 0 {
          noise += 1
        }
      }
    }
    print("Residual background pixels: \(noise)")
    precondition(noise == 0)
    precondition(IconTransparency.isMonochrome(result))

    // A colorful glyph should not be treated as monochrome.
    let colorful = CGContext(
      data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 128, space: space,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    colorful.setFillColor(red: 0.15, green: 0.55, blue: 0.95, alpha: 1)
    colorful.fill(CGRect(x: 8, y: 8, width: 16, height: 16))
    precondition(!IconTransparency.isMonochrome(colorful.makeImage()!))

    // A dark monochrome glyph on transparent background must be detected as monochrome.
    let dark = CGContext(
      data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 128, space: space,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    dark.setFillColor(red: 0.05, green: 0.05, blue: 0.05, alpha: 1)
    dark.fill(CGRect(x: 8, y: 8, width: 16, height: 16))
    precondition(IconTransparency.hasVisibleInk(dark.makeImage()!))
    precondition(IconTransparency.isMonochrome(dark.makeImage()!))
    let blank = CGContext(
      data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 128, space: space,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    precondition(!IconTransparency.hasVisibleInk(blank.makeImage()!))
    print("Icon transparency and edge colors verified")
  }
}
