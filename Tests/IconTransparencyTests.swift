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
    print("Icon transparency and edge colors verified")
  }
}
