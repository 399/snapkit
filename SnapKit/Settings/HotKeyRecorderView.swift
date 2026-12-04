import AppKit

/// 点击后按下新的组合键即可录制。Esc 取消。
///
/// 录制期间用本地事件监听兜底：不依赖视图是否拿到 first responder，
/// 只要事件进了本应用就能收到；同时设置窗口会临时注销全局热键，
/// 避免按到旧组合时被 Carbon 先截走。
@MainActor
final class HotKeyRecorderView: NSView {
    var combo: KeyCombo {
        didSet { needsDisplay = true }
    }
    var onChange: ((KeyCombo) -> Void)?
    /// 返回 nil 表示可用；返回字符串表示不可用，录制会继续并显示原因。
    var validate: ((KeyCombo) -> String?)?
    var onRecordingChanged: ((Bool) -> Void)?

    private var isRecording = false
    private var keyMonitor: Any?
    private var validationError: String?

    init(combo: KeyCombo) {
        self.combo = combo
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 144).isActive = true
        heightAnchor.constraint(equalToConstant: 28).isActive = true
        toolTip = "点击后按下新的快捷键"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        beginRecording()
    }

    override func keyDown(with event: NSEvent) {
        if isRecording {
            handleKey(event)
        } else {
            super.keyDown(with: event)
        }
    }

    override func resignFirstResponder() -> Bool {
        endRecording()
        return true
    }

    func cancelRecording() {
        endRecording()
    }

    // MARK: - 录制

    private func beginRecording() {
        guard !isRecording else { return }
        validationError = nil
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeFirstResponder(self)
        isRecording = true
        needsDisplay = true
        installMonitor()
        onRecordingChanged?(true)
    }

    private func installMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isRecording else { return event }
            self.handleKey(event)
            return nil
        }
    }

    private func endRecording() {
        guard isRecording || keyMonitor != nil else { return }
        isRecording = false
        validationError = nil
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        needsDisplay = true
        onRecordingChanged?(false)
    }

    private func handleKey(_ event: NSEvent) {
        if event.keyCode == 53 { // Esc
            endRecording()
            window?.makeFirstResponder(nil)
            return
        }

        validationError = nil
        guard let newCombo = KeyCombo.from(event: event) else {
            NSSound.beep()
            validationError = "需要 ⌃ 或 ⌥"
            needsDisplay = true
            return
        }

        if let error = validate?(newCombo) {
            NSSound.beep()
            validationError = error
            needsDisplay = true
            return
        }

        combo = newCombo
        onChange?(newCombo)
        endRecording()
        window?.makeFirstResponder(nil)
    }

    // MARK: - 绘制

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)

        let tint: NSColor = validationError == nil ? .controlAccentColor : .systemOrange

        if isRecording {
            tint.withAlphaComponent(0.10).setFill()
        } else {
            NSColor.controlBackgroundColor.setFill()
        }
        path.fill()

        if isRecording {
            tint.setStroke()
            path.lineWidth = 1.5
        } else {
            NSColor.separatorColor.setStroke()
            path.lineWidth = 1
        }
        path.stroke()

        let text: String
        let color: NSColor
        if isRecording {
            if let validationError {
                text = validationError
                color = .systemOrange
            } else {
                text = "按下快捷键…"
                color = .controlAccentColor
            }
        } else {
            text = combo.display
            color = .labelColor
        }

        let fontSize: CGFloat = text.count > 8 ? 10.5 : 12
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: fontSize, weight: .medium),
            .foregroundColor: color
        ]
        let size = (text as NSString).size(withAttributes: attributes)
        let origin = CGPoint(
            x: bounds.midX - size.width / 2,
            y: bounds.midY - size.height / 2
        )
        (text as NSString).draw(at: origin, withAttributes: attributes)
    }
}
