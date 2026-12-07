import AppKit

/// 一次选区会话：在所有屏幕上铺遮罩，完成或取消后统一收尾。
@MainActor
final class SelectionSession {
    let mode: SelectionMode

    var onRegion: ((CGRect, NSScreen, CGImage?) -> Void)?
    var onWindow: ((WindowHit, NSScreen) -> Void)?
    var onCancel: (() -> Void)?

    private var windows: [SelectionOverlayWindow] = []
    private var activeWindow: SelectionOverlayWindow?
    private var isFinished = false
    private var activationObserver: NSObjectProtocol?

    /// 当前指针所在屏（诊断/测试用）。
    var activeScreen: NSScreen? { activeWindow?.hostScreen }

    init(mode: SelectionMode) {
        self.mode = mode
    }

    func begin(images: [CGDirectDisplayID: CGImage] = [:]) {
        guard windows.isEmpty else { return }
        NSApp.activate(ignoringOtherApps: true)

        for screen in NSScreen.screens {
            let window = SelectionOverlayWindow(
                screen: screen,
                mode: mode,
                background: images[screen.displayID]
            )
            let view = window.selectionView
            view.onRegion = { [weak self] rect in
                self?.finishRegion(rect, on: screen)
            }
            view.onWindow = { [weak self] hit in
                self?.finishWindow(hit, on: screen)
            }
            view.onCancel = { [weak self] in
                self?.cancel()
            }
            view.onActivate = { [weak self, weak window] in
                guard let self, let window else { return }
                self.activate(window)
            }
            windows.append(window)
            window.orderFrontRegardless()
        }

        let mouse = NSEvent.mouseLocation
        if let active = windows.first(where: { $0.frame.contains(mouse) }) ?? windows.first {
            activate(active)
        }

        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            Task { @MainActor in
                self?.cancelIfOtherAppActivated(note)
            }
        }
    }

    func simulateSelection(from start: CGPoint, to end: CGPoint) {
        windows.first?.selectionView.simulateSelection(from: start, to: end)
    }

    func close() {
        isFinished = true
        if let activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(activationObserver)
            self.activationObserver = nil
        }
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        activeWindow = nil
    }

    private func activate(_ window: SelectionOverlayWindow) {
        guard !isFinished, windows.contains(where: { $0 === window }) else { return }
        activeWindow = window
        for candidate in windows {
            candidate.selectionView.isActiveScreen = candidate === window
        }
        window.makeKey()
        window.makeFirstResponder(window.selectionView)
        window.selectionView.refreshPointer()
    }

    private func cancelIfOtherAppActivated(_ note: Notification) {
        guard !isFinished, Prefs.cancelOnAppSwitch else { return }
        let activated = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            ?? NSWorkspace.shared.frontmostApplication
        guard let activated,
              activated.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
        cancel()
    }

    private func finishRegion(_ rect: CGRect, on screen: NSScreen) {
        guard !isFinished else { return }
        let globalRect = rect.offsetBy(dx: screen.frame.minX, dy: screen.frame.minY)
        let background = windows.first(where: { $0.hostScreen === screen })?.selectionView.backgroundImage
        close()
        onRegion?(globalRect, screen, background)
    }

    private func finishWindow(_ hit: WindowHit, on screen: NSScreen) {
        guard !isFinished else { return }
        close()
        onWindow?(hit, screen)
    }

    private func cancel() {
        guard !isFinished else { return }
        close()
        onCancel?()
    }
}
