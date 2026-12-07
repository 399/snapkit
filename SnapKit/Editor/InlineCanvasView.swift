import AppKit

/// 选中标注后可拖拽的控制点；线/箭头只露出两个端点。
private enum EditHandle: CaseIterable {
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left
    case lineStart, lineEnd, rotate

    var affectsLeft: Bool {
        self == .topLeft || self == .left || self == .bottomLeft
    }

    var affectsRight: Bool {
        self == .topRight || self == .right || self == .bottomRight
    }

    var affectsTop: Bool {
        self == .topLeft || self == .top || self == .topRight
    }

    var affectsBottom: Bool {
        self == .bottomLeft || self == .bottom || self == .bottomRight
    }

    var cursor: NSCursor {
        switch self {
        case .topLeft, .bottomRight: return .crosshair
        case .topRight, .bottomLeft: return .crosshair
        case .top, .bottom: return .resizeUpDown
        case .left, .right: return .resizeLeftRight
        case .lineStart, .lineEnd, .rotate: return .crosshair
        }
    }
}

/// 原位标注画布：截图按屏幕原始位置绘制，不压暗桌面；截图带阴影，可拖动和滚轮缩放。
final class InlineCanvasView: NSView {
    let sourceImage: CGImage

    /// 截图在视图坐标里的位置（视图铺满目标屏幕）。
    var imageRect: CGRect {
        didSet {
            // 缩放/拖动过程中不要每个事件都重算光标矩形，结束后再统一刷新。
            if !isZooming, moveStartPoint == nil {
                window?.invalidateCursorRects(for: self)
            }
            needsDisplay = true
            onImageRectChange?()
        }
    }

    var annotations: [Annotation] = [] {
        didSet {
            if let selectedIndex, !annotations.indices.contains(selectedIndex) {
                self.selectedIndex = nil
            }
            if let hoveredIndex, !annotations.indices.contains(hoveredIndex) {
                self.hoveredIndex = nil
            }
            needsDisplay = true
        }
    }
    var selectedIndex: Int? {
        didSet {
            if oldValue != selectedIndex {
                needsDisplay = true
                window?.invalidateCursorRects(for: self)
                widthEditSession = false
                widthEditToken = UUID()
            }
            onSelectionChange?(selectedIndex)
        }
    }
    var tool: AnnotationTool = .select {
        didSet { window?.invalidateCursorRects(for: self) }
    }
    var color: NSColor = .systemRed
    var lineWidth: CGFloat = 4
    /// 新建文字的描边比例与底色开关；选中已有文字时会从该文字同步。
    var textOutlineRatio: CGFloat = 0
    var textBackgroundFill = false
    /// 新建文字的默认字号（图像像素）；选中文字时同步该字号，可直接在工具条改。
    var textFontSize: CGFloat = 24
    /// 文字输入期间暂停悬停高亮。
    var isEditingText = false {
        didSet {
            if isEditingText { setHovered(nil) }
        }
    }

    var onAdd: ((Annotation) -> Void)?
    var onTextRequest: ((CGPoint) -> Void)?
    var onTextEditRequest: ((Int) -> Void)?
    var onCancel: (() -> Void)?
    var onTab: (() -> Void)?
    var onLineWidthChange: ((CGFloat) -> Void)?
    var onImageRectChange: (() -> Void)?
    var onSelectionChange: ((Int?) -> Void)?
    var onEditBegin: (() -> Void)?
    var onAnnotationsChanged: (([Annotation]) -> Void)?

    var statusMessage: String? {
        didSet { needsDisplay = true }
    }

    private var draft: Annotation?
    /// 正在用输入框编辑的文字标注；绘制时跳过它，避免和输入框叠出重影。
    var editingAnnotationIndex: Int? {
        didSet { needsDisplay = true }
    }
    private var hoveredIndex: Int?
    private var trackingArea: NSTrackingArea?
    private(set) var isMouseDown = false
    private var moveStartPoint: CGPoint?
    private var moveStartRect: CGRect?
    private var editIndex: Int?
    private var editStartPoint: CGPoint?
    private var editOriginal: Annotation?
    private var editNeedsUndo = false
    private var editCloneOnDrag = false
    private var activeHandle: EditHandle?
    private var widthEditSession = false
    private var widthEditToken = UUID()
    private var baseScale: CGFloat = 1
    private var isZooming = false
    private var zoomEndWorkItem: DispatchWorkItem?
    private var zoomStatus: String?
    private var zoomStatusToken = UUID()

    var imageSize: CGSize {
        CGSize(width: sourceImage.width, height: sourceImage.height)
    }

    init(image: CGImage, imageRect: CGRect) {
        self.sourceImage = image
        self.imageRect = imageRect
        self.baseScale = imageRect.width / CGFloat(max(image.width, 1))
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { false }

    /// 非活动窗口的第一次点击也直接落入选区/标注，而不是只用来激活窗口。
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        let cursor: NSCursor
        if tool == .select {
            cursor = moveStartPoint == nil ? .openHand : .closedHand
        } else {
            cursor = .crosshair
        }
        addCursorRect(imageRect, cursor: cursor)

        guard let selectedIndex, annotations.indices.contains(selectedIndex) else { return }
        for (handle, point) in handlePoints(for: annotations[selectedIndex]) {
            addCursorRect(handleRect(at: point), cursor: handle.cursor)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        guard !isMouseDown, !isEditingText else { return }
        updateHover(at: convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        setHovered(nil)
    }

    private func updateHover(at point: CGPoint) {
        guard imageRect.contains(point) else {
            setHovered(nil)
            return
        }
        setHovered(topmostIndex(at: imagePoint(from: point)))
    }

    private func setHovered(_ index: Int?) {
        guard hoveredIndex != index else { return }
        hoveredIndex = index
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
    }

    /// 进入文字编辑时清掉悬停高亮，避免输入框和阴影叠在一起。
    func clearHover() {
        setHovered(nil)
    }

    /// 诊断用：当前鼠标悬停的标注索引。
    var hoveredAnnotationIndex: Int? { hoveredIndex }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        // 不压暗屏幕其他内容；截图像一张 pin 在桌面上的纸，只带阴影。
        // 缩放/拖动时临时关闭模糊阴影并降低采样质量，避免每个滚轮事件都重绘大阴影。
        let transforming = isZooming || moveStartPoint != nil
        ctx.saveGState()
        ctx.interpolationQuality = transforming ? .medium : .high
        if !transforming {
            ctx.setShadow(
                offset: CGSize(width: 0, height: -10),
                blur: 30,
                color: NSColor.black.withAlphaComponent(0.42).cgColor
            )
        }
        ctx.draw(sourceImage, in: imageRect)
        ctx.restoreGState()

        // 极细的暗边只用来压住截图边缘，不抢阴影的视觉效果。
        ctx.saveGState()
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.16).cgColor)
        ctx.setLineWidth(1)
        ctx.stroke(imageRect.insetBy(dx: -0.5, dy: -0.5))
        ctx.restoreGState()

        let scale = imageRect.width / max(imageSize.width, 1)
        guard scale > 0 else { return }

        ctx.saveGState()
        ctx.clip(to: imageRect)
        ctx.translateBy(x: imageRect.minX, y: imageRect.minY)
        ctx.scaleBy(x: scale, y: scale)
        var visibleAnnotations = annotations
        if let editingAnnotationIndex,
           visibleAnnotations.indices.contains(editingAnnotationIndex) {
            visibleAnnotations.remove(at: editingAnnotationIndex)
        }
        AnnotationRenderer.draw(
            visibleAnnotations,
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

        if let hoveredIndex,
           hoveredIndex != selectedIndex,
           hoveredIndex != editingAnnotationIndex,
           annotations.indices.contains(hoveredIndex) {
            drawHoverHighlight(for: annotations[hoveredIndex])
        }

        if let selectedIndex,
           selectedIndex != editingAnnotationIndex,
           annotations.indices.contains(selectedIndex) {
            drawSelection(for: annotations[selectedIndex])
        }

        if let statusMessage {
            drawStatus(statusMessage)
        }
        if let zoomStatus {
            drawZoomStatus(zoomStatus)
        }
    }

    func imagePoint(from viewPoint: CGPoint) -> CGPoint {
        guard imageRect.width > 0, imageRect.height > 0 else { return .zero }
        let x = (viewPoint.x - imageRect.minX) / imageRect.width * imageSize.width
        let y = (viewPoint.y - imageRect.minY) / imageRect.height * imageSize.height
        return CGPoint(
            x: min(max(0, x), imageSize.width),
            y: min(max(0, y), imageSize.height)
        )
    }

    func viewPoint(forImagePoint point: CGPoint) -> CGPoint {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        return CGPoint(
            x: imageRect.minX + point.x / imageSize.width * imageRect.width,
            y: imageRect.minY + point.y / imageSize.height * imageRect.height
        )
    }

    // MARK: - 鼠标

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard imageRect.contains(point) else { return }

        isMouseDown = true
        setHovered(nil)
        // 浮层在无焦点时仍然可见；点击截图本身时把焦点拿回来。
        if !NSApp.isActive {
            NSApp.activate(ignoringOtherApps: true)
        }
        window?.makeKey()
        window?.makeFirstResponder(self)

        let imagePoint = self.imagePoint(from: point)

        // 已选中的标注优先响应控制点，不要求当前工具与标注类型一致。
        if let index = selectedIndex,
           annotations.indices.contains(index),
           let handle = hitEditHandle(at: point, annotation: annotations[index]) {
            beginEditing(index: index, at: imagePoint, handle: handle, modifiers: event.modifierFlags)
            activeHandle?.cursor.set()
            return
        }

        // 单击任意已绘制标注：进入编辑态并等待拖动/改色；文字双击进入内容编辑。
        if let index = topmostIndex(at: imagePoint) {
            if annotations[index].tool == .text, event.clickCount >= 2 {
                selectedIndex = index
                isMouseDown = false
                onTextEditRequest?(index)
                return
            }
            beginEditing(index: index, at: imagePoint, handle: nil, modifiers: event.modifierFlags)
            return
        }

        selectedIndex = nil

        if tool == .select {
            moveStartPoint = point
            moveStartRect = imageRect
            NSCursor.closedHand.set()
            return
        }

        if tool == .text {
            isMouseDown = false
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

    private func beginEditing(
        index: Int,
        at imagePoint: CGPoint,
        handle: EditHandle?,
        modifiers: NSEvent.ModifierFlags
    ) {
        selectedIndex = index
        // 选中已有标注时，滚轮/滑杆从该标注自己的线宽继续调整。
        lineWidth = annotations[index].lineWidth
        onLineWidthChange?(lineWidth)
        editIndex = index
        editStartPoint = imagePoint
        editOriginal = annotations[index]
        editNeedsUndo = true
        editCloneOnDrag = modifiers.contains(.control)
        activeHandle = handle
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)

        // 选中标注后，即使当前工具是“鼠标”，拖动也编辑标注而不是拖截图。
        if editIndex != nil {
            let imagePoint = self.imagePoint(from: point)
            guard let start = editStartPoint, let original = editOriginal else { return }

            // 第一次真正拖动时才记录撤销点；Ctrl 拖拽在此时生成副本。
            if editNeedsUndo {
                onEditBegin?()
                editNeedsUndo = false
                editCloneOnDrag = editCloneOnDrag || event.modifierFlags.contains(.control)
                if editCloneOnDrag {
                    let clone = original
                    annotations.append(clone)
                    let newIndex = annotations.count - 1
                    selectedIndex = newIndex
                    editIndex = newIndex
                    editOriginal = clone
                    // 保持起始点不变，让副本在本次拖动事件里就跟随指针。
                    editCloneOnDrag = false
                    onAnnotationsChanged?(annotations)
                    onSelectionChange?(newIndex)
                }
            }

            guard let current = editOriginal,
                  let currentIndex = editIndex,
                  annotations.indices.contains(currentIndex) else { return }
            let updated: Annotation
            if let handle = activeHandle {
                updated = resized(
                    current,
                    handle: handle,
                    to: imagePoint,
                    resetRotation: event.modifierFlags.contains(.shift)
                )
            } else {
                updated = current.translated(
                    byX: imagePoint.x - start.x,
                    y: imagePoint.y - start.y
                )
            }
            annotations[currentIndex] = updated
            onAnnotationsChanged?(annotations)
            needsDisplay = true
            return
        }

        if tool == .select {
            guard let start = moveStartPoint, let startRect = moveStartRect else { return }
            let moved = startRect.offsetBy(dx: point.x - start.x, dy: point.y - start.y)
            imageRect = clampedImageRect(moved)
            return
        }

        guard var annotation = draft else { return }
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
        isMouseDown = false
        if !isEditingText {
            updateHover(at: convert(event.locationInWindow, from: nil))
        }

        if editIndex != nil {
            editIndex = nil
            editStartPoint = nil
            editOriginal = nil
            editNeedsUndo = false
            editCloneOnDrag = false
            activeHandle = nil
            needsDisplay = true
            window?.invalidateCursorRects(for: self)
            return
        }

        if tool == .select {
            moveStartPoint = nil
            moveStartRect = nil
            NSCursor.openHand.set()
            window?.invalidateCursorRects(for: self)
            needsDisplay = true
            return
        }

        guard let annotation = draft else { return }
        draft = nil
        needsDisplay = true

        guard annotation.isMeaningful else { return }
        onAdd?(annotation)
    }

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.keyCode == 48,
           !flags.contains(.command),
           !flags.contains(.control),
           !flags.contains(.option),
           !flags.contains(.shift) {
            onTab?()
            return
        }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    // MARK: - 选中与二次编辑


    /// 悬停标注时在边缘画一层柔和阴影，提示“这里可单击编辑”。
    private func drawHoverHighlight(for annotation: Annotation) {
        let path = hoverPath(for: annotation)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.55)
        shadow.shadowBlurRadius = 9
        shadow.shadowOffset = .zero
        shadow.set()
        NSColor.systemBlue.withAlphaComponent(0.92).setStroke()
        path.lineJoinStyle = .round
        path.lineWidth = 1.5
        path.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    private func hoverPath(for annotation: Annotation) -> NSBezierPath {
        if annotation.tool == .text {
            let corners = handlePoints(for: annotation)
                .filter { $0.0 != .rotate }
                .map(\.1)
            if corners.count == 4 {
                let path = NSBezierPath()
                path.move(to: corners[0])
                for point in corners.dropFirst() { path.line(to: point) }
                path.close()
                return path
            }
        }
        return NSBezierPath(
            roundedRect: selectionViewRect(for: annotation).insetBy(dx: -1, dy: -1),
            xRadius: 4,
            yRadius: 4
        )
    }

    private func drawSelection(for annotation: Annotation) {
        // 线/箭头没有可拉伸的矩形包围盒，只显示两个端点。
        if annotation.tool == .line || annotation.tool == .arrow {
            for (handle, point) in handlePoints(for: annotation) {
                drawHandle(handle, at: point, active: handle == activeHandle)
            }
            return
        }

        if annotation.tool == .text {
            drawTextSelection(for: annotation)
            return
        }

        let bounds = selectionViewRect(for: annotation)
        let path = NSBezierPath(rect: bounds)
        path.lineWidth = 1.5
        path.setLineDash([5, 3], count: 2, phase: 0)
        NSColor.white.withAlphaComponent(0.9).setStroke()
        path.stroke()

        let accent = NSBezierPath(rect: bounds.insetBy(dx: 1, dy: 1))
        accent.lineWidth = 1
        accent.setLineDash([4, 3], count: 2, phase: 0)
        NSColor.systemBlue.setStroke()
        accent.stroke()

        for (handle, point) in handlePoints(for: annotation) {
            drawHandle(handle, at: point, active: handle == activeHandle)
        }
    }

    private func drawTextSelection(for annotation: Annotation) {
        let points = handlePoints(for: annotation)
        let corners = points.compactMap { pair in
            pair.0 == .rotate ? nil : pair.1
        }
        guard corners.count == 4 else { return }

        let path = NSBezierPath()
        path.move(to: corners[0])
        for point in corners.dropFirst() { path.line(to: point) }
        path.close()
        path.lineWidth = 1.5
        path.setLineDash([5, 3], count: 2, phase: 0)
        NSColor.white.withAlphaComponent(0.9).setStroke()
        path.stroke()

        path.lineWidth = 1
        path.setLineDash([4, 3], count: 2, phase: 0)
        NSColor.systemBlue.setStroke()
        path.stroke()

        // 旋转手柄：上方小圆点，并用一条细线连到文字框顶边。
        if let rotatePoint = points.first(where: { $0.0 == .rotate })?.1 {
            let topMid = CGPoint(x: (corners[0].x + corners[1].x) / 2, y: (corners[0].y + corners[1].y) / 2)
            let stem = NSBezierPath()
            stem.move(to: topMid)
            stem.line(to: rotatePoint)
            stem.lineWidth = 1
            NSColor.white.withAlphaComponent(0.7).setStroke()
            stem.stroke()
        }

        for (handle, point) in points {
            drawHandle(handle, at: point, active: handle == activeHandle)
        }
    }

    private func drawHandle(_ handle: EditHandle, at point: CGPoint, active: Bool) {
        let rect = handleRect(at: point)
        if handle == .rotate {
            let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
            (active ? NSColor.controlAccentColor : NSColor.white).setFill()
            circle.fill()
            NSColor.systemBlue.setStroke()
            circle.lineWidth = 1.4
            circle.stroke()
            let dot = NSBezierPath(ovalIn: rect.insetBy(dx: 3, dy: 3))
            (active ? NSColor.white : NSColor.systemBlue).setFill()
            dot.fill()
            return
        }

        let path = NSBezierPath(rect: rect)
        (active ? NSColor.controlAccentColor : NSColor.white).setFill()
        path.fill()
        (active ? NSColor.white : NSColor.black.withAlphaComponent(0.8)).setStroke()
        path.lineWidth = 1.3
        path.stroke()
    }

    private func handleRect(at point: CGPoint) -> CGRect {
        CGRect(x: point.x - 4.5, y: point.y - 4.5, width: 9, height: 9)
    }

    private func handlePoints(for annotation: Annotation) -> [(EditHandle, CGPoint)] {
        if annotation.tool == .line || annotation.tool == .arrow {
            return [
                (.lineStart, viewPoint(forImagePoint: annotation.start)),
                (.lineEnd, viewPoint(forImagePoint: annotation.end))
            ]
        }

        if annotation.tool == .text {
            let rect = geometryBounds(for: annotation)
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let scale = imageRect.width / max(imageSize.width, 1)
            let handleOffset = 18 / max(scale, 0.001)
            let corners: [(EditHandle, CGPoint)] = [
                (.topLeft, CGPoint(x: rect.minX, y: rect.maxY)),
                (.topRight, CGPoint(x: rect.maxX, y: rect.maxY)),
                (.bottomRight, CGPoint(x: rect.maxX, y: rect.minY)),
                (.bottomLeft, CGPoint(x: rect.minX, y: rect.minY))
            ]
            var points = corners.map { pair -> (EditHandle, CGPoint) in
                (pair.0, viewPoint(forImagePoint: rotatedPoint(pair.1, around: center, by: annotation.rotation)))
            }
            let rotateAnchor = CGPoint(x: center.x, y: rect.maxY + handleOffset)
            points.append((.rotate, viewPoint(forImagePoint: rotatedPoint(rotateAnchor, around: center, by: annotation.rotation))))
            return points
        }

        let rect = viewRect(forImageRect: geometryBounds(for: annotation))
        let midX = rect.midX
        let midY = rect.midY
        return [
            (.topLeft, CGPoint(x: rect.minX, y: rect.maxY)),
            (.top, CGPoint(x: midX, y: rect.maxY)),
            (.topRight, CGPoint(x: rect.maxX, y: rect.maxY)),
            (.right, CGPoint(x: rect.maxX, y: midY)),
            (.bottomRight, CGPoint(x: rect.maxX, y: rect.minY)),
            (.bottom, CGPoint(x: midX, y: rect.minY)),
            (.bottomLeft, CGPoint(x: rect.minX, y: rect.minY)),
            (.left, CGPoint(x: rect.minX, y: midY))
        ]
    }

    private func hitEditHandle(at viewPoint: CGPoint, annotation: Annotation) -> EditHandle? {
        for (handle, point) in handlePoints(for: annotation) {
            if handleRect(at: point).insetBy(dx: -4, dy: -4).contains(viewPoint) {
                return handle
            }
        }
        return nil
    }

    private func selectionViewRect(for annotation: Annotation) -> CGRect {
        viewRect(forImageRect: geometryBounds(for: annotation)).insetBy(dx: -4, dy: -4)
    }

    private func viewRect(forImageRect rect: CGRect) -> CGRect {
        let p1 = viewPoint(forImagePoint: CGPoint(x: rect.minX, y: rect.minY))
        let p2 = viewPoint(forImagePoint: CGPoint(x: rect.maxX, y: rect.maxY))
        return CGRect(
            x: min(p1.x, p2.x),
            y: min(p1.y, p2.y),
            width: abs(p2.x - p1.x),
            height: abs(p2.y - p1.y)
        )
    }

    private func geometryBounds(for annotation: Annotation) -> CGRect {
        switch annotation.tool {
        case .line, .arrow:
            return CGRect(
                x: min(annotation.start.x, annotation.end.x),
                y: min(annotation.start.y, annotation.end.y),
                width: abs(annotation.end.x - annotation.start.x),
                height: abs(annotation.end.y - annotation.start.y)
            )
        case .pen, .highlighter:
            let points = annotation.points.isEmpty ? [annotation.start, annotation.end] : annotation.points
            let xs = points.map(\.x), ys = points.map(\.y)
            return CGRect(
                x: xs.min() ?? 0,
                y: ys.min() ?? 0,
                width: (xs.max() ?? 0) - (xs.min() ?? 0),
                height: (ys.max() ?? 0) - (ys.min() ?? 0)
            )
        case .text:
            return AnnotationRenderer.textRect(for: annotation, scale: 1)
        case .select:
            return .zero
        default:
            return annotation.rect
        }
    }

    private func resizedRect(_ rect: CGRect, handle: EditHandle, to point: CGPoint) -> CGRect {
        var minX = rect.minX, maxX = rect.maxX
        var minY = rect.minY, maxY = rect.maxY

        if handle.affectsLeft { minX = point.x }
        if handle.affectsRight { maxX = point.x }
        if handle.affectsBottom { minY = point.y }
        if handle.affectsTop { maxY = point.y }

        if minX > maxX { swap(&minX, &maxX) }
        if minY > maxY { swap(&minY, &maxY) }

        let minimum: CGFloat = 2
        if maxX - minX < minimum {
            if handle.affectsLeft {
                minX = maxX - minimum
            } else {
                maxX = minX + minimum
            }
        }
        if maxY - minY < minimum {
            if handle.affectsBottom {
                minY = maxY - minimum
            } else {
                maxY = minY + minimum
            }
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private func resized(
        _ annotation: Annotation,
        handle: EditHandle,
        to point: CGPoint,
        resetRotation: Bool
    ) -> Annotation {
        if annotation.tool == .text {
            if handle == .rotate {
                return rotatedText(annotation, to: point)
            }
            return resizedText(annotation, handle: handle, to: point, resetRotation: resetRotation)
        }

        if annotation.tool == .line || annotation.tool == .arrow {
            var copy = annotation
            if handle == .lineStart {
                copy.start = point
            } else if handle == .lineEnd {
                copy.end = point
            }
            return copy
        }

        let old = geometryBounds(for: annotation)
        let new = resizedRect(old, handle: handle, to: point)

        switch annotation.tool {
        case .pen, .highlighter:
            var copy = annotation
            func mapPoint(_ p: CGPoint) -> CGPoint {
                let x = old.width > 0.001 ? new.minX + (p.x - old.minX) / old.width * new.width : new.midX
                let y = old.height > 0.001 ? new.minY + (p.y - old.minY) / old.height * new.height : new.midY
                return CGPoint(x: x, y: y)
            }
            copy.points = annotation.points.map(mapPoint)
            copy.start = mapPoint(annotation.start)
            copy.end = mapPoint(annotation.end)
            return copy
        case .text:
            var copy = annotation
            copy.start = CGPoint(x: new.minX, y: new.minY + annotation.fontSize)
            copy.end = copy.start
            return copy
        default:
            var copy = annotation
            copy.start = CGPoint(x: new.minX, y: new.minY)
            copy.end = CGPoint(x: new.maxX, y: new.maxY)
            return copy
        }
    }

    private func resizedText(
        _ annotation: Annotation,
        handle: EditHandle,
        to point: CGPoint,
        resetRotation: Bool
    ) -> Annotation {
        let signs: (x: CGFloat, y: CGFloat)
        switch handle {
        case .topLeft: signs = (-1, 1)
        case .topRight: signs = (1, 1)
        case .bottomRight: signs = (1, -1)
        case .bottomLeft: signs = (-1, -1)
        default: return annotation
        }

        // Shift + 四角的目标是把旋转文字摆正；保持字号和大小，避免摆正瞬间被拉成巨字。
        if resetRotation, abs(annotation.rotation) > 0.001 {
            var copy = annotation
            copy.rotation = 0
            return copy
        }

        let old = geometryBounds(for: annotation)
        let center = CGPoint(x: old.midX, y: old.midY)
        let oldRotation = annotation.rotation
        let newRotation: CGFloat = resetRotation ? 0 : oldRotation
        let oppositeLocal = CGPoint(
            x: old.midX - signs.x * old.width / 2,
            y: old.midY - signs.y * old.height / 2
        )
        let opposite = rotatedPoint(oppositeLocal, around: center, by: oldRotation)
        let u = CGPoint(x: cos(newRotation), y: sin(newRotation))
        let v = CGPoint(x: -sin(newRotation), y: cos(newRotation))
        let dx = point.x - opposite.x
        let dy = point.y - opposite.y
        let draggedWidth = max(8, abs(dx * u.x + dy * u.y))
        let draggedHeight = max(8, abs(dx * v.x + dy * v.y))

        // 文字只能整体缩放：横向/纵向取变化更明显的一边，换算成字号倍率。
        let widthRatio = draggedWidth / max(old.width, 0.001)
        let heightRatio = draggedHeight / max(old.height, 0.001)
        let ratio = abs(log(max(widthRatio, 0.001))) >= abs(log(max(heightRatio, 0.001)))
            ? widthRatio
            : heightRatio
        let fontSize = max(8, annotation.fontSize * ratio)

        let padding = AnnotationRenderer.textExtraPadding(
            for: annotation,
            fontPointSize: fontSize
        )
        let contentWidth = naturalTextWidth(annotation.text, fontSize: fontSize)
        let newWidth = max(8, contentWidth + padding * 2)
        let newFont = NSFont.systemFont(ofSize: fontSize, weight: .semibold)
        let newAscent = newFont.ascender
        let newDescent = max(0, -newFont.descender)
        let newLeading = max(0, newFont.leading)
        let newHeight = newAscent + newDescent + newLeading + padding * 2
        let newCenter = CGPoint(
            x: opposite.x + u.x * signs.x * newWidth / 2 + v.x * signs.y * newHeight / 2,
            y: opposite.y + u.y * signs.x * newWidth / 2 + v.y * signs.y * newHeight / 2
        )

        var copy = annotation
        copy.rotation = newRotation
        copy.fontSize = fontSize
        copy.start = CGPoint(
            x: newCenter.x - newWidth / 2 + padding,
            y: newCenter.y - newHeight / 2 + newDescent + padding
        )
        copy.end = copy.start
        return copy
    }

    private func rotatedText(_ annotation: Annotation, to point: CGPoint) -> Annotation {
        let rect = geometryBounds(for: annotation)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let start = editStartPoint ?? point
        let startAngle = atan2(start.y - center.y, start.x - center.x)
        let currentAngle = atan2(point.y - center.y, point.x - center.x)
        let angle = annotation.rotation + (currentAngle - startAngle)
        var copy = annotation
        copy.rotation = atan2(sin(angle), cos(angle))
        return copy
    }

    private func naturalTextWidth(_ text: String, fontSize: CGFloat) -> CGFloat {
        let font = NSFont.systemFont(ofSize: fontSize, weight: .semibold)
        return max(0.1, (text as NSString).size(withAttributes: [.font: font]).width)
    }

    private func rotatedPoint(_ point: CGPoint, around center: CGPoint, by angle: CGFloat) -> CGPoint {
        let cosine = cos(angle)
        let sine = sin(angle)
        let dx = point.x - center.x
        let dy = point.y - center.y
        return CGPoint(
            x: center.x + dx * cosine - dy * sine,
            y: center.y + dx * sine + dy * cosine
        )
    }

    /// 最上层的可编辑标注；与当前选中的绘图工具无关。
    private func topmostIndex(at point: CGPoint) -> Int? {
        for index in annotations.indices.reversed() {
            if hit(annotations[index], at: point) { return index }
        }
        return nil
    }

    private func hit(_ annotation: Annotation, at point: CGPoint) -> Bool {
        let scale = imageRect.width / max(imageSize.width, 1)
        let tolerance = max(3, 8 / max(scale, 0.001))
        switch annotation.tool {
        case .line, .arrow:
            return distance(point, annotation.start, annotation.end) <= tolerance
        case .pen, .highlighter:
            let points = annotation.points.isEmpty ? [annotation.start, annotation.end] : annotation.points
            if points.count <= 1 { return distance(point, points.first ?? .zero, points.first ?? .zero) <= tolerance }
            for i in 0..<(points.count - 1) {
                if distance(point, points[i], points[i + 1]) <= tolerance { return true }
            }
            return false
        case .text:
            let rect = geometryBounds(for: annotation)
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let local = rotatedPoint(point, around: center, by: -annotation.rotation)
            return rect.insetBy(dx: -tolerance, dy: -tolerance).contains(local)
        case .select:
            return false
        default:
            return annotation.rect.insetBy(dx: -tolerance, dy: -tolerance).contains(point)
        }
    }

    private func distance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let length2 = dx * dx + dy * dy
        guard length2 > 0.0001 else { return hypot(p.x - a.x, p.y - a.y) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / length2))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }

    override func scrollWheel(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard imageRect.contains(point), event.scrollingDeltaY != 0 else {
            super.scrollWheel(with: event)
            return
        }

        // 选中标注时滚轮只调该标注的线宽；没有选中时才是缩放截图。
        // ⌥ + 滚轮在未选中状态下保留调线宽。
        if selectedIndex != nil || event.modifierFlags.contains(.option) {
            let step: CGFloat = event.hasPreciseScrollingDeltas ? 0.25 : 1
            let delta = event.scrollingDeltaY > 0 ? step : -step
            adjustLineWidth(by: delta)
            return
        }

        let factor: CGFloat
        if event.hasPreciseScrollingDeltas {
            factor = pow(1.012, event.scrollingDeltaY)
        } else {
            factor = pow(1.12, event.scrollingDeltaY)
        }
        zoom(by: factor, around: point)
    }

    private func adjustLineWidth(by delta: CGFloat) {
        let selected = selectedIndex.flatMap { annotations.indices.contains($0) ? annotations[$0] : nil }
        let current = selected?.lineWidth ?? lineWidth
        let next = min(max(1, current + delta), 16)
        guard abs(next - current) > 0.01 else { return }

        // 一次滚轮手势只记录一个撤销点，避免每个事件都塞一条撤销。
        if selected != nil, !widthEditSession {
            onEditBegin?()
            widthEditSession = true
        }
        if selected != nil {
            let token = UUID()
            widthEditToken = token
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                guard let self, self.widthEditToken == token else { return }
                self.widthEditSession = false
            }
        }

        lineWidth = next
        onLineWidthChange?(next)

        if let selectedIndex, annotations.indices.contains(selectedIndex) {
            annotations[selectedIndex].lineWidth = next
            onAnnotationsChanged?(annotations)
        }
    }

    private func zoom(by factor: CGFloat, around point: CGPoint) {
        guard factor.isFinite, factor > 0, imageRect.width > 0 else { return }
        let currentScale = imageRect.width / max(imageSize.width, 1)
        let targetScale = min(max(currentScale * factor, 0.08), 4)
        guard abs(targetScale - currentScale) > 0.0005 else { return }

        isZooming = true
        showZoomStatus(Int((targetScale / max(baseScale, 0.0001) * 100).rounded()))
        zoomEndWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.isZooming = false
            self.needsDisplay = true
            self.window?.invalidateCursorRects(for: self)
        }
        zoomEndWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: work)

        let newSize = CGSize(
            width: imageSize.width * targetScale,
            height: imageSize.height * targetScale
        )
        let relativeX = (point.x - imageRect.minX) / max(imageRect.width, 1)
        let relativeY = (point.y - imageRect.minY) / max(imageRect.height, 1)
        let rect = CGRect(
            x: point.x - newSize.width * relativeX,
            y: point.y - newSize.height * relativeY,
            width: newSize.width,
            height: newSize.height
        )
        imageRect = clampedImageRect(rect)
    }

    /// 开发期快照入口：展示与真实滚轮缩放相同的百分比提示。
    func showZoomStatusForSnapshot(_ percent: Int) {
        showZoomStatus(percent)
    }

    /// 开发期交互测试入口：等价于选中标注后滚动一次滚轮。
    func adjustLineWidthForSnapshot(by delta: CGFloat) {
        adjustLineWidth(by: delta)
    }

    private func showZoomStatus(_ percent: Int) {
        zoomStatus = "缩放 \(percent)%"
        needsDisplay = true
        let token = UUID()
        zoomStatusToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self, self.zoomStatusToken == token else { return }
            self.zoomStatus = nil
            self.needsDisplay = true
        }
    }

    private func drawZoomStatus(_ text: String) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let textSize = (text as NSString).size(withAttributes: attrs)
        let padding = CGSize(width: 10, height: 6)
        let size = CGSize(width: textSize.width + padding.width * 2, height: textSize.height + padding.height * 2)

        // 跟随截图左上角，而不是显示器左上角；截图拖动/缩放后提示仍在截图边缘。
        var origin = CGPoint(x: imageRect.minX + 8, y: imageRect.maxY - size.height - 8)
        origin.x = max(imageRect.minX + 6, min(origin.x, imageRect.maxX - size.width - 6))
        origin.y = max(imageRect.minY + 6, min(origin.y, imageRect.maxY - size.height - 6))
        origin.x = min(max(6, origin.x), bounds.maxX - size.width - 6)
        origin.y = min(max(6, origin.y), bounds.maxY - size.height - 6)

        let rect = CGRect(origin: origin, size: size)
        let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)
        NSColor.black.withAlphaComponent(0.76).setFill()
        path.fill()
        (text as NSString).draw(
            at: CGPoint(x: rect.minX + padding.width, y: rect.minY + padding.height),
            withAttributes: attrs
        )
    }

    private func clampedImageRect(_ rect: CGRect) -> CGRect {
        // 允许拖到边缘外，但至少留 80pt 在屏幕内，避免整张截图丢失。
        let visible: CGFloat = 80
        var result = rect
        result.origin.x = min(max(result.minX, visible - result.width), bounds.width - visible)
        result.origin.y = min(max(result.minY, visible - result.height), bounds.height - visible)
        return result
    }

    private func drawStatus(_ text: String) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let padding = CGSize(width: 12, height: 7)
        let panelSize = CGSize(width: size.width + padding.width * 2, height: size.height + padding.height * 2)
        var origin = CGPoint(x: imageRect.midX - panelSize.width / 2, y: imageRect.maxY - panelSize.height - 12)
        origin.x = min(max(8, origin.x), bounds.maxX - panelSize.width - 8)
        origin.y = min(max(8, origin.y), bounds.maxY - panelSize.height - 8)

        let rect = CGRect(origin: origin, size: panelSize)
        let path = NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7)
        NSColor.black.withAlphaComponent(0.78).setFill()
        path.fill()
        (text as NSString).draw(
            at: CGPoint(x: rect.minX + padding.width, y: rect.minY + padding.height),
            withAttributes: attrs
        )
    }
}
