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
    else { return image }
    context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    func rgb(_ i: Int) -> RGB {
      RGB(Float(data[4 * i]), Float(data[4 * i + 1]), Float(data[4 * i + 2]))
    }
    let inset = max(1, h / 20)
    func sample(_ x: Int, _ y: Int) -> RGB {
      let start = min(w - 3, max(0, x - 1)) + y * w
      return (rgb(start) + rgb(start + 1) + rgb(start + 2)) / 3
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
    // Use nearby ink of the same hue to recover antialiasing coverage.
    // Subtract the old background contribution before compositing elsewhere.
    for i in 0..<(w * h) {
      let strength = contrast[i]
      if strength <= 6 {
        data[4 * i] = 0
        data[4 * i + 1] = 0
        data[4 * i + 2] = 0
        data[4 * i + 3] = 0
        continue
      }
      let x = i % w
      let y = i / w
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
    return context.makeImage()
  }
}
