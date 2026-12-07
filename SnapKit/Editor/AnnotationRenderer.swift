import AppKit
import CoreText

enum AnnotationRenderer {
    /// `scale` 用于把图像像素尺寸映射到当前绘图上下文（画布预览时 < 1，导出时为 1）。
    static func draw(
        _ annotations: [Annotation],
        in ctx: CGContext,
        source: CGImage,
        imageSize: CGSize,
        scale: CGFloat
    ) {
        for annotation in annotations {
            draw(annotation, in: ctx, source: source, imageSize: imageSize, scale: scale)
        }
    }

    static func draw(
        _ annotation: Annotation,
        in ctx: CGContext,
        source: CGImage,
        imageSize: CGSize,
        scale: CGFloat
    ) {
        let width = max(1, annotation.lineWidth * scale)
        let color = annotation.color.usingColorSpace(.sRGB) ?? annotation.color

        switch annotation.tool {
        case .select:
            return
        case .rectangle:
            stroke(CGPath(rect: annotation.rect, transform: nil), ctx, color, width)
        case .ellipse:
            stroke(CGPath(ellipseIn: annotation.rect, transform: nil), ctx, color, width)
        case .line:
            let path = CGMutablePath()
            path.move(to: annotation.start)
            path.addLine(to: annotation.end)
            stroke(path, ctx, color, width)
        case .arrow:
            drawArrow(annotation, in: ctx, color: color, width: width, scale: scale)
        case .pen:
            drawFreehand(annotation, in: ctx, color: color, width: width, alpha: 1)
        case .highlighter:
            drawFreehand(annotation, in: ctx, color: color, width: width * 3.5, alpha: 0.32)
        case .text:
            drawText(annotation, in: ctx, color: color, scale: scale)
        case .mosaic:
            drawMosaic(annotation, in: ctx, source: source, imageSize: imageSize, scale: scale)
        }
    }

    // MARK: - 基础图元

    private static func stroke(_ path: CGPath, _ ctx: CGContext, _ color: NSColor, _ width: CGFloat) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func drawArrow(
        _ annotation: Annotation,
        in ctx: CGContext,
        color: NSColor,
        width: CGFloat,
        scale: CGFloat
    ) {
        let start = annotation.start
        let end = annotation.end
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = sqrt(dx * dx + dy * dy)
        guard length > 1 else { return }

        let angle = atan2(dy, dx)
        let headLength = min(max(10 * scale, width * 3.5), length * 0.5)
        let headAngle = CGFloat.pi / 7

        let path = CGMutablePath()
        path.move(to: start)
        path.addLine(to: end)
        path.move(to: end)
        path.addLine(to: CGPoint(
            x: end.x - headLength * cos(angle - headAngle),
            y: end.y - headLength * sin(angle - headAngle)
        ))
        path.move(to: end)
        path.addLine(to: CGPoint(
            x: end.x - headLength * cos(angle + headAngle),
            y: end.y - headLength * sin(angle + headAngle)
        ))

        stroke(path, ctx, color, width)
    }

    private static func drawFreehand(
        _ annotation: Annotation,
        in ctx: CGContext,
        color: NSColor,
        width: CGFloat,
        alpha: CGFloat
    ) {
        let points = annotation.points.isEmpty ? [annotation.start, annotation.end] : annotation.points
        guard let first = points.first else { return }

        let path = CGMutablePath()
        path.move(to: first)
        if points.count == 2 {
            path.addLine(to: points[1])
        } else {
            for point in points.dropFirst() { path.addLine(to: point) }
        }

        ctx.saveGState()
        ctx.addPath(path)
        ctx.setStrokeColor(color.withAlphaComponent(alpha).cgColor)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func drawText(
        _ annotation: Annotation,
        in ctx: CGContext,
        color: NSColor,
        scale: CGFloat
    ) {
        guard !annotation.text.isEmpty else { return }
        let font = NSFont.systemFont(ofSize: annotation.fontSize * scale, weight: .semibold)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor
        ]
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: annotation.text, attributes: attributes)
        )

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setShadow(
            offset: CGSize(width: 0, height: -1),
            blur: 3,
            color: NSColor.black.withAlphaComponent(0.55).cgColor
        )
        let rect = textRect(for: annotation, scale: scale)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: annotation.rotation)
        ctx.translateBy(x: -center.x, y: -center.y)
        ctx.translateBy(x: annotation.start.x, y: annotation.start.y)
        if abs(annotation.textScaleX - 1) > 0.001 {
            ctx.scaleBy(x: max(0.01, annotation.textScaleX), y: 1)
        }
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    /// 文字未旋转时的包围盒（图像坐标）；画布和导出共用同一套尺寸规则。
    static func textRect(for annotation: Annotation, scale: CGFloat) -> CGRect {
        let font = NSFont.systemFont(ofSize: annotation.fontSize * scale, weight: .semibold)
        let width = (annotation.text as NSString).size(withAttributes: [.font: font]).width
        return CGRect(
            x: annotation.start.x,
            y: annotation.start.y - annotation.fontSize * scale,
            width: max(4, width * max(annotation.textScaleX, 0.01)),
            height: annotation.fontSize * 1.3 * scale
        )
    }

    private static func drawMosaic(
        _ annotation: Annotation,
        in ctx: CGContext,
        source: CGImage,
        imageSize: CGSize,
        scale: CGFloat
    ) {
        let rect = annotation.rect
        guard rect.width >= 2, rect.height >= 2 else { return }

        let clipped = rect.intersection(CGRect(origin: .zero, size: imageSize))
        guard clipped.width >= 2, clipped.height >= 2 else { return }

        // CGImage.cropping 使用左上原点，这里把左下坐标翻过去。
        let cropRect = CGRect(
            x: clipped.minX,
            y: imageSize.height - clipped.maxY,
            width: clipped.width,
            height: clipped.height
        ).integral
        guard let cropped = source.cropping(to: cropRect) else { return }

        let block = max(6, 12 * scale)
        let smallWidth = max(1, Int((clipped.width / block).rounded()))
        let smallHeight = max(1, Int((clipped.height / block).rounded()))

        guard let smallCtx = CGContext(
            data: nil,
            width: smallWidth,
            height: smallHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }

        smallCtx.interpolationQuality = .none
        smallCtx.draw(cropped, in: CGRect(x: 0, y: 0, width: smallWidth, height: smallHeight))
        guard let smallImage = smallCtx.makeImage() else { return }

        ctx.saveGState()
        ctx.clip(to: clipped)
        ctx.interpolationQuality = .none
        ctx.draw(smallImage, in: clipped)
        ctx.restoreGState()
    }
}
