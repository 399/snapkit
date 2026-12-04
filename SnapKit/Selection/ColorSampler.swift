import CoreGraphics

struct SampledColor {
    let r: UInt8
    let g: UInt8
    let b: UInt8
    let px: Int
    let py: Int

    var hex: String {
        String(format: "#%02X%02X%02X", r, g, b)
    }

    var rgb: String {
        "rgb(\(r), \(g), \(b))"
    }
}

enum ColorSampler {
    /// 从图像像素坐标取色，统一转换到 sRGB，避免不同显示器色彩空间导致 Hex 不一致。
    static func sample(_ image: CGImage, px: Int, py: Int) -> SampledColor? {
        guard px >= 0, py >= 0, px < image.width, py < image.height else { return nil }
        guard let pixel = image.cropping(to: CGRect(x: px, y: py, width: 1, height: 1)) else { return nil }

        var bytes = [UInt8](repeating: 0, count: 4)
        let ok = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let base = raw.baseAddress,
                  let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let ctx = CGContext(
                    data: base,
                    width: 1,
                    height: 1,
                    bitsPerComponent: 8,
                    bytesPerRow: 4,
                    space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else {
                return false
            }
            ctx.interpolationQuality = .none
            ctx.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }

        guard ok else { return nil }
        return SampledColor(r: bytes[0], g: bytes[1], b: bytes[2], px: px, py: py)
    }
}
