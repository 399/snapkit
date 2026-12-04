import AppKit

/// OCR 结果浮窗：不激活应用，不占焦点，自动消失。
@MainActor
final class OCRResultHUD {
    private var panel: NSPanel?
    private var dismissItem: DispatchWorkItem?

    func show(_ message: String, success: Bool, near rect: CGRect, on screen: NSScreen) {
        dismiss()

        let view = OCRToastView(message: message, success: success)
        let size = view.preferredSize
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.contentView = view

        // 优先放在选区上方；上方放不下就放到下方，最后再夹回屏幕内。
        var origin = CGPoint(x: rect.midX - size.width / 2, y: rect.maxY + 10)
        if origin.y + size.height > screen.frame.maxY - 8 {
            origin.y = rect.minY - size.height - 10
        }
        origin.x = min(max(screen.frame.minX + 8, origin.x), screen.frame.maxX - size.width - 8)
        origin.y = min(max(screen.frame.minY + 8, origin.y), screen.frame.maxY - size.height - 8)
        panel.setFrame(CGRect(origin: origin, size: size), display: true)
        panel.orderFrontRegardless()
        self.panel = panel

        let item = DispatchWorkItem { [weak self] in self?.dismiss() }
        dismissItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: item)
    }

    var windowForSnapshot: NSWindow? { panel }

    func dismiss() {
        dismissItem?.cancel()
        dismissItem = nil
        panel?.orderOut(nil)
        panel = nil
    }
}

private final class OCRToastView: NSView {
    private let message: String
    private let success: Bool

    init(message: String, success: Bool) {
        self.message = message
        self.success = success
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var preferredSize: CGSize {
        let attrs = textAttributes
        let textSize = (message as NSString).size(withAttributes: attrs)
        return CGSize(
            width: max(140, 40 + textSize.width + 14),
            height: max(36, textSize.height + 14)
        )
    }

    private var textAttributes: [NSAttributedString.Key: Any] {
        [
            .font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
            .foregroundColor: NSColor.white
        ]
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10)
        NSColor(calibratedWhite: 0.08, alpha: 0.92).setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.14).setStroke()
        path.lineWidth = 1
        path.stroke()

        let circle = NSRect(x: 12, y: (bounds.height - 18) / 2, width: 18, height: 18)
        (success ? NSColor.systemGreen : NSColor.systemOrange).setFill()
        NSBezierPath(ovalIn: circle).fill()

        let icon = success ? "✓" : "!"
        let iconAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .bold),
            .foregroundColor: NSColor.white
        ]
        let iconSize = (icon as NSString).size(withAttributes: iconAttrs)
        (icon as NSString).draw(
            at: CGPoint(x: circle.midX - iconSize.width / 2, y: circle.midY - iconSize.height / 2),
            withAttributes: iconAttrs
        )

        let attrs = textAttributes
        let textSize = (message as NSString).size(withAttributes: attrs)
        (message as NSString).draw(
            at: CGPoint(x: 40, y: (bounds.height - textSize.height) / 2),
            withAttributes: attrs
        )
    }
}
