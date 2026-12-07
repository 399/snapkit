import AppKit

final class SelectionView: NSView {
    let mode: SelectionMode
    weak var screenRef: NSScreen?
    var backgroundImage: CGImage?

    var onRegion: ((CGRect) -> Void)?
    var onWindow: ((WindowHit) -> Void)?
    var onCancel: (() -> Void)?
    var onActivate: (() -> Void)?

    /// 当前是否是指针所在屏；多屏时只有这一块遮罩显示提示和取色 HUD。
    var isActiveScreen = false {
        didSet { if oldValue != isActiveScreen { needsDisplay = true } }
    }

    private enum ColorFormat {
        case hex
        case rgb
    }

    private var dragStart: CGPoint?
    private var dragCurrent: CGPoint?
    private var pressPoint: CGPoint?
    private var pendingWindow: WindowHit?
    private var hoverWindow: WindowHit?

    private var lastMousePoint: CGPoint?
    private var lastSample: SampledColor?
    private var colorFormat: ColorFormat = .hex
    private var shiftIsDown = false
    private var copyFlashText: String?
    private var copyToken = UUID()

    init(frame frameRect: NSRect, mode: SelectionMode) {
        self.mode = mode
        super.init(frame: frameRect)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var acceptsFirstResponder: Bool { true }

    /// 非当前屏的第一次点击也要直接落到选区，而不是只用来激活窗口。
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            updatePointer(at: NSEvent.mouseLocation)
        }
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: mode == .window ? .pointingHand : .crosshair)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    // MARK: - 绘制

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        if let image = backgroundImage {
            drawBackground(image, in: ctx)
        }

        let hole: CGRect?
        switch mode {
        case .region, .ocr:
            if isActiveScreen, dragStart != nil {
                hole = selectionRect
            } else if isActiveScreen {
                hole = hoverWindow.flatMap(highlightRect(for:))
            } else {
                hole = nil
            }
        case .window:
            hole = isActiveScreen ? hoverWindow.flatMap(highlightRect(for:)) : nil
        }

        // 不做全屏压暗；只给当前窗口/拖拽选区加一层浅灰。
        if let hole, hole.width > 0, hole.height > 0 {
            let path = NSBezierPath(rect: hole)
            NSColor(calibratedWhite: 0.52, alpha: 0.20).setFill()
            path.fill()
        }

        if isActiveScreen {
            switch mode {
            case .region, .ocr:
                if let hole, dragStart != nil {
                    drawRegionChrome(hole, in: ctx)
                } else if let hole, let hit = hoverWindow {
                    let hint = mode == .ocr
                        ? "单击识别窗口 · 拖拽选择文字"
                        : "单击截取窗口 · 拖拽自由选择"
                    drawWindowChrome(hole, hit: hit, hint: hint)
                } else if mode == .ocr {
                    drawBottomHint("拖拽选择文字区域 · Esc 取消")
                } else {
                    drawHint("拖拽选择区域 · 单击窗口直接截取 · Esc 取消")
                }
            case .window:
                if let hole, let hit = hoverWindow {
                    drawWindowChrome(hole, hit: hit, hint: "单击选择窗口")
                } else {
                    drawHint("点击选择窗口 · Esc 取消")
                }
            }
        }

        // 多屏时只在实际有指针的那块遮罩上画 HUD，避免其他屏边缘也冒出一个。
        if isActiveScreen,
           let point = lastMousePoint,
           bounds.insetBy(dx: -1, dy: -1).contains(point) {
            drawColorHUD(at: point, sample: lastSample)
        }
    }

    private func drawBackground(_ image: CGImage, in ctx: CGContext) {
        ctx.saveGState()
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(origin: .zero, size: bounds.size))
        ctx.restoreGState()
    }

    private var selectionRect: CGRect? {
        guard let start = dragStart, let current = dragCurrent else { return nil }
        return CGRect(
            x: min(start.x, current.x),
            y: min(start.y, current.y),
            width: abs(current.x - start.x),
            height: abs(current.y - start.y)
        )
    }

    private func drawRegionChrome(_ rect: CGRect, in ctx: CGContext) {
        // 双色描边：深色垫底 + 蓝色主线，浅色/深色背景都看得清。
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.55).cgColor)
        ctx.setLineWidth(3)
        ctx.stroke(rect)
        ctx.setStrokeColor(NSColor.systemBlue.cgColor)
        ctx.setLineWidth(1)
        ctx.stroke(rect)

        let handle: CGFloat = 7
        let points: [CGPoint] = [
            CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.midX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.minX, y: rect.midY),
            CGPoint(x: rect.maxX, y: rect.midY), CGPoint(x: rect.minX, y: rect.maxY),
            CGPoint(x: rect.midX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY)
        ]
        ctx.setFillColor(NSColor.systemBlue.cgColor)
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.55).cgColor)
        for p in points {
            let handleRect = CGRect(x: p.x - handle / 2, y: p.y - handle / 2, width: handle, height: handle)
            ctx.fill(handleRect)
            ctx.setLineWidth(1)
            ctx.stroke(handleRect)
        }

        let scale = screenRef?.backingScaleFactor ?? 2
        let w = Int((rect.width * scale).rounded())
        let h = Int((rect.height * scale).rounded())
        drawPill("\(w) × \(h)", near: rect, onTop: true)
    }

    private func drawWindowChrome(_ rect: CGRect, hit: WindowHit, hint: String?) {
        let border = NSBezierPath(rect: rect.insetBy(dx: -1, dy: -1))
        NSColor.black.withAlphaComponent(0.55).setStroke()
        border.lineWidth = 3
        border.stroke()
        NSColor.systemBlue.setStroke()
        border.lineWidth = 1
        border.stroke()

        let scale = screenRef?.backingScaleFactor ?? 2
        let w = Int((hit.frame.width * scale).rounded())
        let h = Int((hit.frame.height * scale).rounded())
        let title = hit.displayName.isEmpty ? "\(w) × \(h)" : "\(hit.displayName) · \(w) × \(h)"
        drawPill(title, near: rect, onTop: true)
        if let hint {
            drawBottomHint(hint)
        }
    }

    private func drawHint(_ text: String) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.95)
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let padding = CGSize(width: 12, height: 7)
        let panelSize = CGSize(width: size.width + padding.width * 2, height: size.height + padding.height * 2)
        let origin = CGPoint(x: bounds.midX - panelSize.width / 2, y: bounds.midY - panelSize.height / 2)
        let panel = CGRect(origin: origin, size: panelSize)
        let path = NSBezierPath(roundedRect: panel, xRadius: 7, yRadius: 7)
        NSColor.black.withAlphaComponent(0.72).setFill()
        path.fill()
        (text as NSString).draw(
            at: CGPoint(x: panel.minX + padding.width, y: panel.minY + padding.height),
            withAttributes: attrs
        )
    }

    private func drawBottomHint(_ text: String) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let textSize = (text as NSString).size(withAttributes: attrs)
        let padding = CGSize(width: 9, height: 5)
        let pillSize = CGSize(width: textSize.width + padding.width * 2, height: textSize.height + padding.height * 2)
        let origin = CGPoint(
            x: bounds.midX - pillSize.width / 2,
            y: max(18, bounds.minY + 24)
        )
        let rect = CGRect(origin: origin, size: pillSize)
        let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)
        NSColor.black.withAlphaComponent(0.72).setFill()
        path.fill()
        (text as NSString).draw(
            at: CGPoint(x: rect.minX + padding.width, y: rect.minY + padding.height),
            withAttributes: attrs
        )
    }

    /// 在选区上方画尺寸/标题胶囊，空间不够时放进选区内部。
    private func drawPill(_ text: String, near rect: CGRect, onTop: Bool) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let textSize = (text as NSString).size(withAttributes: attrs)
        let padding = CGSize(width: 8, height: 4)
        let pillSize = CGSize(width: textSize.width + padding.width * 2, height: textSize.height + padding.height * 2)

        var origin = CGPoint(x: rect.minX, y: rect.maxY + 8)
        if onTop, origin.y + pillSize.height > bounds.maxY {
            origin.y = rect.maxY - pillSize.height - 8
        }
        if origin.y < 0 { origin.y = rect.maxY + 8 }
        origin.x = max(0, min(origin.x, bounds.maxX - pillSize.width))

        let pillRect = CGRect(origin: origin, size: pillSize)
        let pill = NSBezierPath(roundedRect: pillRect, xRadius: 5, yRadius: 5)
        NSColor.black.withAlphaComponent(0.72).setFill()
        pill.fill()

        (text as NSString).draw(
            at: CGPoint(x: pillRect.minX + padding.width, y: pillRect.minY + padding.height),
            withAttributes: attrs
        )
    }

    // MARK: - 取色 HUD

    private func drawColorHUD(at point: CGPoint, sample: SampledColor?) {
        let colorText: String
        if let sample {
            colorText = colorFormat == .hex ? sample.hex : sample.rgb
        } else {
            colorText = "取色不可用"
        }

        let px: Int
        let py: Int
        if let sample {
            px = sample.px
            py = sample.py
        } else {
            let scale = screenRef?.backingScaleFactor ?? 2
            px = Int((point.x * scale).rounded(.down))
            py = Int(((bounds.height - point.y) * scale).rounded(.down))
        }

        let coordText = "X \(px)  Y \(py) px"
        let hintText = copyFlashText ?? "⇧ \(colorFormat == .hex ? "RGB" : "HEX") · C 复制并退出"

        let colorAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let smallAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular),
            .foregroundColor: NSColor.white.withAlphaComponent(0.82)
        ]
        let hintAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .medium),
            .foregroundColor: copyFlashText == nil ? NSColor.white.withAlphaComponent(0.65) : NSColor.systemGreen
        ]

        let colorSize = (colorText as NSString).size(withAttributes: colorAttrs)
        let coordSize = (coordText as NSString).size(withAttributes: smallAttrs)
        let hintSize = (hintText as NSString).size(withAttributes: hintAttrs)

        let width = max(colorSize.width + 34, max(coordSize.width, hintSize.width)) + 22
        let height: CGFloat = 64

        var origin = CGPoint(x: point.x + 18, y: point.y - height - 18)
        if origin.y < 8 { origin.y = point.y + 18 }
        origin.x = max(8, min(origin.x, bounds.maxX - width - 8))
        origin.y = max(8, min(origin.y, bounds.maxY - height - 8))

        let panel = CGRect(origin: origin, size: CGSize(width: width, height: height))
        let path = NSBezierPath(roundedRect: panel, xRadius: 8, yRadius: 8)
        NSColor.black.withAlphaComponent(0.80).setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.14).setStroke()
        path.lineWidth = 1
        path.stroke()

        if let sample {
            let swatch = CGRect(x: panel.minX + 10, y: panel.maxY - 27, width: 12, height: 12)
            NSColor(srgbRed: CGFloat(sample.r) / 255, green: CGFloat(sample.g) / 255, blue: CGFloat(sample.b) / 255, alpha: 1).setFill()
            NSBezierPath(roundedRect: swatch, xRadius: 3, yRadius: 3).fill()
            NSColor.white.withAlphaComponent(0.35).setStroke()
            let border = NSBezierPath(roundedRect: swatch, xRadius: 3, yRadius: 3)
            border.lineWidth = 1
            border.stroke()
        }

        (colorText as NSString).draw(
            at: CGPoint(x: panel.minX + 28, y: panel.maxY - 11 - colorSize.height),
            withAttributes: colorAttrs
        )
        (coordText as NSString).draw(
            at: CGPoint(x: panel.minX + 11, y: panel.maxY - 30 - coordSize.height),
            withAttributes: smallAttrs
        )
        (hintText as NSString).draw(
            at: CGPoint(x: panel.minX + 11, y: panel.minY + 7),
            withAttributes: hintAttrs
        )
    }

    private func copyColorAndClose() {
        guard let sample = lastSample else {
            NSSound.beep()
            return
        }
        let text = colorFormat == .hex ? sample.hex : sample.rgb
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        // 纯颜色复制：不再等待鼠标释放/区域确认，也不进入后续截图流程。
        onCancel?()
    }

    // MARK: - 鼠标 / 键盘

    /// 仅用于集成自检：模拟一次拖拽选区，走与鼠标相同的完成路径。
    func simulateSelection(from start: CGPoint, to end: CGPoint) {
        dragStart = start
        dragCurrent = end
        needsDisplay = true
        guard let rect = selectionRect, rect.width >= 3, rect.height >= 3 else {
            onCancel?()
            return
        }
        onRegion?(rect)
    }

    func refreshPointer() {
        updatePointer(at: NSEvent.mouseLocation)
    }

    /// 仅用于 UI 快照：切换 Hex / RGB 显示。
    func simulateColorFormat(rgb: Bool) {
        colorFormat = rgb ? .rgb : .hex
        needsDisplay = true
    }

    /// 仅用于 UI 快照：把指针和取色状态放到指定位置。
    func simulatePointer(at point: CGPoint) {
        lastMousePoint = point
        lastSample = sample(at: point)
        hoverWindow = nil
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        activateScreen()
        let point = convert(event.locationInWindow, from: nil)
        lastMousePoint = point
        lastSample = sample(at: point)

        switch mode {
        case .region, .ocr:
            pressPoint = point
            dragStart = nil
            dragCurrent = nil
            pendingWindow = WindowHitTester.hit(at: NSEvent.mouseLocation) ?? hoverWindow
            needsDisplay = true
        case .window:
            if let hit = WindowHitTester.hit(at: NSEvent.mouseLocation) ?? hoverWindow {
                onWindow?(hit)
            } else {
                NSSound.beep()
            }
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard mode == .region || mode == .ocr, let press = pressPoint else { return }
        let point = convert(event.locationInWindow, from: nil)
        if dragStart == nil {
            let distance = hypot(point.x - press.x, point.y - press.y)
            guard distance >= 3 else { return }
            dragStart = press
            pendingWindow = nil
        }
        dragCurrent = point
        lastMousePoint = point
        lastSample = sample(at: point)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard mode == .region || mode == .ocr, pressPoint != nil else { return }

        if dragStart != nil, let rect = selectionRect, rect.width >= 3, rect.height >= 3 {
            resetInteraction()
            onRegion?(rect)
            return
        }

        let hit = pendingWindow ?? WindowHitTester.hit(at: NSEvent.mouseLocation)
        resetInteraction()
        if let hit {
            onWindow?(hit)
        } else {
            NSSound.beep()
        }
    }

    override func mouseMoved(with event: NSEvent) {
        activateScreen()
        updatePointer(at: NSEvent.mouseLocation)
    }

    override func mouseEntered(with event: NSEvent) {
        activateScreen()
        updatePointer(at: NSEvent.mouseLocation)
    }

    /// 让当前屏的遮罩成为 key window；非 key 窗口的首次点击也由 acceptsFirstMouse 直接处理。
    private func activateScreen() {
        guard !isActiveScreen else { return }
        onActivate?()
        window?.makeKey()
        window?.makeFirstResponder(self)
    }

    override func rightMouseDown(with event: NSEvent) {
        // 非编辑的选区界面里，右键直接取消当前截图。
        onCancel?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onCancel?()
            return
        }

        if event.keyCode == 36 || event.keyCode == 76 {
            if let hit = pendingWindow ?? hoverWindow {
                onWindow?(hit)
            } else if let rect = selectionRect, rect.width >= 3, rect.height >= 3 {
                onRegion?(rect)
            } else {
                NSSound.beep()
            }
            return
        }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if !flags.contains(.command),
           !flags.contains(.control),
           !flags.contains(.option),
           (event.charactersIgnoringModifiers ?? "").lowercased() == "c" {
            copyColorAndClose()
            return
        }

        super.keyDown(with: event)
    }

    override func flagsChanged(with event: NSEvent) {
        // Shift 是“按一下切换”，不是按住临时改变；松开不移回原格式。
        let shift = event.modifierFlags.contains(.shift)
        if shift, !shiftIsDown {
            colorFormat = colorFormat == .hex ? .rgb : .hex
            needsDisplay = true
        }
        shiftIsDown = shift
    }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    // MARK: - 命中与取色

    private func updatePointer(at globalPoint: CGPoint) {
        guard let window else { return }
        let inWindow = window.convertFromScreen(NSRect(origin: globalPoint, size: .zero)).origin
        let point = convert(inWindow, from: nil)

        lastMousePoint = point
        lastSample = sample(at: point)
        if !isActiveScreen, bounds.insetBy(dx: -1, dy: -1).contains(point) {
            activateScreen()
            window.makeFirstResponder(self)
        }

        if dragStart == nil {
            let hit = WindowHitTester.hit(at: globalPoint)
            if let hit, highlightRect(for: hit) != nil {
                hoverWindow = hit
            } else {
                hoverWindow = nil
            }
        }

        // 不根据当前 Shift 状态重置格式；格式由用户按 Shift 切换后保持。
        needsDisplay = true
    }

    private func sample(at point: CGPoint) -> SampledColor? {
        guard let image = backgroundImage else { return nil }
        let sx = CGFloat(image.width) / max(bounds.width, 1)
        let sy = CGFloat(image.height) / max(bounds.height, 1)
        let px = min(max(Int((point.x * sx).rounded(.down)), 0), image.width - 1)
        let py = min(max(Int(((bounds.height - point.y) * sy).rounded(.down)), 0), image.height - 1)
        return ColorSampler.sample(image, px: px, py: py)
    }

    private func resetInteraction() {
        dragStart = nil
        dragCurrent = nil
        pressPoint = nil
        pendingWindow = nil
        hoverWindow = nil
        needsDisplay = true
    }

    private func highlightRect(for hit: WindowHit) -> CGRect? {
        guard let window else { return nil }
        let inWindow = window.convertFromScreen(hit.frame)
        let inView = convert(inWindow, from: nil)
        let clipped = inView.intersection(bounds)
        return clipped.width > 1 && clipped.height > 1 ? clipped : nil
    }
}
