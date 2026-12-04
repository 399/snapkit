import AppKit

enum SelectionMode {
    case region
    case window
    /// 快速 OCR：不压暗屏幕，只给窗口/选区加浅灰，拖拽或单击窗口后直接识别。
    case ocr
}

/// 每块屏幕一个全屏透明遮罩窗口。
final class SelectionOverlayWindow: NSWindow {
    let selectionView: SelectionView
    let hostScreen: NSScreen

    init(screen: NSScreen, mode: SelectionMode, background: CGImage? = nil) {
        let frame = screen.frame
        hostScreen = screen
        selectionView = SelectionView(frame: CGRect(origin: .zero, size: frame.size), mode: mode)
        selectionView.backgroundImage = background
        super.init(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)

        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        ignoresMouseEvents = false
        contentView = selectionView
        selectionView.screenRef = screen
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
