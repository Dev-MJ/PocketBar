import CoreGraphics

// ScreenCaptureKit returns the composited menu bar. Reconstruct the local
// backdrop from the margins above and below each glyph, including gradients.
enum IconTransparency {
  private typealias RGB = SIMD3<Float>

  static func extract(_ image: CGImage) -> CGImage? {
    let w = image.width
    let h = image.height
    guard w >= 3, h >= 8, let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8,
        bytesPerRow: 4 * w, space: space,
        bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue
          | CGImageAlphaInfo.premultipliedLast.rawValue),
      let data = context.data?.assumingMemoryBound(to: UInt8.self)
    else { return nil }
    context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    func rgb(_ i: Int) -> RGB {
      RGB(Float(data[4 * i]), Float(data[4 * i + 1]), Float(data[4 * i + 2]))
    }
    let inset = max(2, h / 20)
    func sample(_ x: Int, _ y: Int) -> RGB {
      let start = min(w - 3, max(0, x - 1)) + y * w
      // Ignore a bright pixel in a sample row instead of extending it
      // into a vertical streak through the entire icon.
      func row(_ offset: Int) -> RGB {
        let i = start + offset * w
        return (rgb(i) + rgb(i + 1) + rgb(i + 2)) / 3
      }
      let a = row(-1)
      let b = row(0)
      let c = row(1)
      var middle = RGB.zero
      for channel in 0..<3 {
        let lo = min(a[channel], b[channel])
        let hi = max(a[channel], b[channel])
        middle[channel] = min(hi, max(lo, c[channel]))
      }
      return middle
    }
    var delta = [RGB](repeating: .zero, count: w * h)
    var contrast = [Float](repeating: 0, count: w * h)
    for x in 0..<w {
      let top = sample(x, inset)
      let bottom = sample(x, h - 1 - inset)
      for y in 0..<h {
        let i = y * w + x
        let fraction = Float(y - inset) / Float(h - 1 - 2 * inset)
        let d = rgb(i) - (top + (bottom - top) * fraction)
        delta[i] = d
        contrast[i] = max(abs(d.x), abs(d.y), abs(d.z))
      }
    }
    // Estimate grain from the upper and lower margins. Leave the original
    // threshold in place on flat backgrounds to preserve faint details.
    let samples = [1, h - 2].flatMap { y in
      (0..<w).map { x in contrast[y * w + x] }
    }.sorted()
    let floor = min(24, max(6, samples[samples.count * 9 / 10] * 2))
    // A weak isolated patch is often a shadow or grain, not a stroke.
    // Preserve fine edges where they meet a stronger pixel of the glyph.
    let core = max(floor, min(26, (contrast.max() ?? 0) * 0.2))
    // Use nearby ink of the same hue to recover antialiasing coverage.
    // Subtract the old background contribution before compositing elsewhere.
    var ink = 0
    for i in 0..<(w * h) {
      let strength = contrast[i]
      let x = i % w
      let y = i / w
      let margin = h >= 20 && (y == 0 || y == h - 1)
      var hasNeighbor = false
      var hasCore = strength >= core
      if strength > floor && !margin {
        for row in max(0, y - 1)...min(h - 1, y + 1) {
          for column in max(0, x - 1)...min(w - 1, x + 1) {
            let j = row * w + column
            if j != i && contrast[j] > floor {
              hasNeighbor = true
              if contrast[j] >= core { hasCore = true }
            }
          }
        }
      }
      if !hasNeighbor || !hasCore {
        data[4 * i] = 0
        data[4 * i + 1] = 0
        data[4 * i + 2] = 0
        data[4 * i + 3] = 0
        continue
      }
      if strength >= max(20, core) { ink += 1 }
      let direction = delta[i] / strength
      var peak = max(strength, 18)
      for row in max(0, y - 1)...min(h - 1, y + 1) {
        for column in max(0, x - 1)...min(w - 1, x + 1) {
          let j = row * w + column
          guard contrast[j] > peak else { continue }
          let diff = direction - delta[j] / contrast[j]
          if (diff * diff).sum() < 0.08 { peak = contrast[j] }
        }
      }
      let alpha = strength >= peak - 2 ? 1 : strength / peak
      let color = rgb(i) * alpha + delta[i] * (1 - alpha)
      let limit = (255 * alpha).rounded()
      for channel in 0..<3 {
        data[4 * i + channel] = UInt8(min(limit, max(0, color[channel].rounded())))
      }
      data[4 * i + 3] = UInt8(limit)
    }
    // A blank slot or a full rectangle of texture is not a usable glyph.
    guard ink >= max(4, w * h / 200), ink * 4 < w * h * 3 else { return nil }
    return context.makeImage()
  }

  // Verify a direct alpha-channel capture actually contains visible glyph ink.
  static func hasVisibleInk(_ image: CGImage) -> Bool {
    let w = image.width
    let h = image.height
    guard w >= 3, h >= 8, let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8,
        bytesPerRow: 4 * w, space: space,
        bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue
          | CGImageAlphaInfo.premultipliedLast.rawValue),
      let data = context.data?.assumingMemoryBound(to: UInt8.self)
    else { return false }
    context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    var ink = 0
    for i in 0..<(w * h) {
      if data[4 * i + 3] >= 24 { ink += 1 }
    }
    return ink >= max(4, w * h / 200)
  }

  // Distinguish single-ink template glyphs from multicolor app icons so tinting
  // improves dark/light contrast without flattening colorful logos or badges.
  static func isMonochrome(_ image: CGImage) -> Bool {
    let w = image.width
    let h = image.height
    guard w > 0, h > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8,
        bytesPerRow: 4 * w, space: space,
        bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue
          | CGImageAlphaInfo.premultipliedLast.rawValue),
      let data = context.data?.assumingMemoryBound(to: UInt8.self)
    else { return false }
    context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    var total = 0
    var colored = 0
    for i in 0..<(w * h) {
      let alpha = Int(data[4 * i + 3])
      guard alpha >= 32 else { continue }
      total += 1
      let r = Int(data[4 * i])
      let g = Int(data[4 * i + 1])
      let b = Int(data[4 * i + 2])
      let spread = max(r, g, b) - min(r, g, b)
      if spread * 255 > 28 * alpha { colored += 1 }
    }
    guard total > 0 else { return false }
    return colored * 100 < total * 8
  }
}
