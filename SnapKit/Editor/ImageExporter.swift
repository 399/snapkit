import AppKit
import ImageIO
import UniformTypeIdentifiers

enum ImageExporter {
    /// 把原图与标注合成为最终位图（原始像素尺寸）。
    static func render(image: CGImage, annotations: [Annotation]) -> CGImage? {
        // 没有标注时直接复用原图，省掉一份与截图等大的位图和绘制时间。
        guard !annotations.isEmpty else { return image }

        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }

        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        AnnotationRenderer.draw(
            annotations,
            in: ctx,
            source: image,
            imageSize: CGSize(width: width, height: height),
            scale: 1
        )
        return ctx.makeImage()
    }

    static func pngData(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data as CFMutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    static func copyToPasteboard(_ image: CGImage) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        // 无边框截图通常很大；只编码 PNG，避免再生成一份未压缩 TIFF
        // 让剪贴板内存翻倍。PNG 已是 macOS 应用通用的图片粘贴格式。
        if let png = pngData(image) {
            pasteboard.setData(png, forType: .png)
        } else if let tiff = NSBitmapImageRep(cgImage: image).tiffRepresentation {
            // 只在 PNG 编码失败时兜底，正常路径不会走这里。
            pasteboard.setData(tiff, forType: .tiff)
        }
    }

    static func defaultFileName() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return "SnapKit \(formatter.string(from: Date())).png"
    }

    static func savePNG(_ image: CGImage, to url: URL) throws {
        // 直接让 ImageIO 写文件，避免先把整张 PNG 编码进 Data 再写盘。
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw NSError(domain: "SnapKit", code: 1, userInfo: [NSLocalizedDescriptionKey: "PNG 编码失败"])
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw NSError(domain: "SnapKit", code: 1, userInfo: [NSLocalizedDescriptionKey: "PNG 写入失败"])
        }
    }
}
