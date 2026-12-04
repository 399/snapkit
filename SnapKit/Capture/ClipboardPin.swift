import AppKit
import ImageIO
import UniformTypeIdentifiers

/// 把剪贴板里的图片或纯文本变成可钉在屏幕上的 CGImage。
enum ClipboardPin {
    static func imageFromPasteboard() -> CGImage? {
        let pasteboard = NSPasteboard.general

        if let data = pasteboard.data(forType: .png),
           let image = decode(data) {
            return image
        }
        if let data = pasteboard.data(forType: .tiff),
           let image = decode(data) {
            return image
        }
        if let image = NSImage(pasteboard: pasteboard) {
            var rect = CGRect(origin: .zero, size: image.size)
            if let cgImage = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) {
                return cgImage
            }
        }
        if let text = pasteboard.string(forType: .string),
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return renderText(text)
        }
        return nil
    }

    private static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// 文字剪贴板也按图片处理：白底、自动换行，宽度控制在适合浮层的大小。
    static func renderText(_ text: String) -> CGImage? {
        // 避免把整篇长文档一次性渲染成超大位图；正常剪贴板文本远小于此上限。
        let body = String(text.prefix(20_000))
        let font = NSFont.systemFont(ofSize: 16, weight: .regular)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4
        paragraph.lineBreakMode = .byWordWrapping
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.black,
            .paragraphStyle: paragraph
        ]

        let maxTextWidth: CGFloat = 640
        let measured = (body as NSString).boundingRect(
            with: CGSize(width: maxTextWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attrs
        )
        let textWidth = max(160, min(maxTextWidth, ceil(measured.width)))
        let padding: CGFloat = 20
        let width = ceil(textWidth + padding * 2)
        let height = ceil(min(2_400, max(48, measured.height)) + padding * 2)
        let scale: CGFloat = 2

        guard let ctx = CGContext(
            data: nil,
            width: Int(width * scale),
            height: Int(height * scale),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.scaleBy(x: scale, y: scale)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let attributed = NSAttributedString(string: body, attributes: attrs)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        attributed.draw(
            with: CGRect(
                x: padding,
                y: padding,
                width: textWidth,
                height: max(1, measured.height + 2)
            ),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }
}
