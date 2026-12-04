import AppKit

final class AnnotationCanvasView: NSView {
    let sourceImage: CGImage

    var annotations: [Annotation] = [] {
        didSet { needsDisplay = true }
    }
    var tool: AnnotationTool = .select {
        didSet { window?.invalidateCursorRects(for: self) }
    }
    var color: NSColor = .systemRed
    var lineWidth: CGFloat = 4

    var onAdd: ((Annotation) -> Void)?
    var onTextRequest: ((CGPoint) -> Void)?

    private var draft: Annotation?

    var imageSize: CGSize {
        CGSize(width: sourceImage.width, height: sourceImage.height)
    }

    /// 图片在视图里的等比显示区域（原点左下）。
    var imageRect: CGRect {
        let available = bounds.insetBy(dx: 12, dy: 12)
        guard imageSize.width > 0, imageSize.height > 0,
              available.width > 10, available.height > 10 else { return .zero }
        let scale = min(available.width / imageSize.width, available.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: available.midX - size.width / 2,
            y: available.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }

    init(image: CGImage) {
        self.sourceImage = image
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var acceptsFirstResponder: Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        ctx.setFillColor(NSColor(calibratedWhite: 0.11, alpha: 1).cgColor)
        ctx.fill(bounds)

        let rect = imageRect
        guard rect.width > 0 else { return }

        // 白底衬托 + 阴影，透明截图也能看清边界。
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 18, color: NSColor.black.withAlphaComponent(0.55).cgColor)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(rect.insetBy(dx: -1, dy: -1))
        ctx.restoreGState()

        ctx.saveGState()
        ctx.interpolationQuality = .high
        ctx.draw(sourceImage, in: rect)
        ctx.restoreGState()

        let scale = rect.width / imageSize.width
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.minY)
        ctx.scaleBy(x: scale, y: scale)
        AnnotationRenderer.draw(
            annotations,
            in: ctx,
            source: sourceImage,
            imageSize: imageSize,
            scale: 1
        )
        if let draft {
            AnnotationRenderer.draw(
                draft,
                in: ctx,
                source: sourceImage,
                imageSize: imageSize,
                scale: 1
            )
        }
        ctx.restoreGState()
    }

    func imagePoint(from viewPoint: CGPoint) -> CGPoint {
        let rect = imageRect
        guard rect.width > 0, rect.height > 0 else { return .zero }
        let x = (viewPoint.x - rect.minX) / rect.width * imageSize.width
        let y = (viewPoint.y - rect.minY) / rect.height * imageSize.height
        return CGPoint(
            x: min(max(0, x), imageSize.width),
            y: min(max(0, y), imageSize.height)
        )
    }

    func viewPoint(forImagePoint point: CGPoint) -> CGPoint {
        let rect = imageRect
        guard imageSize.width > 0 else { return .zero }
        return CGPoint(
            x: rect.minX + point.x / imageSize.width * rect.width,
            y: rect.minY + point.y / imageSize.height * rect.height
        )
    }

    // MARK: - 鼠标

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard imageRect.contains(point) else { return }
        window?.makeFirstResponder(self)

        let imagePoint = self.imagePoint(from: point)

        if tool == .text {
            onTextRequest?(imagePoint)
            return
        }

        var annotation = Annotation(tool: tool, start: imagePoint, end: imagePoint)
        annotation.color = color
        annotation.lineWidth = lineWidth
        annotation.points = [imagePoint]
        draft = annotation
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard var annotation = draft else { return }
        let point = convert(event.locationInWindow, from: nil)
        let imagePoint = self.imagePoint(from: point)
        annotation.end = imagePoint

        if tool == .pen || tool == .highlighter {
            if let last = annotation.points.last {
                let dx = imagePoint.x - last.x
                let dy = imagePoint.y - last.y
                if dx * dx + dy * dy > 1.5 {
                    annotation.points.append(imagePoint)
                }
            } else {
                annotation.points.append(imagePoint)
            }
        }

        draft = annotation
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let annotation = draft else { return }
        draft = nil
        needsDisplay = true

        guard annotation.isMeaningful else { return }
        onAdd?(annotation)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            window?.close()
        } else {
            super.keyDown(with: event)
        }
    }
}
