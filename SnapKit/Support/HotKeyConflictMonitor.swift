import AppKit

/// 全局按键监听：只观察、不拦截。用于判断按下快捷键后本应用是否真的收到了。
@MainActor
final class HotKeyConflictMonitor {
    static let shared = HotKeyConflictMonitor()

    private var monitor: Any?
    var onKeyObserved: ((KeyCombo) -> Void)?

    var isRunning: Bool { monitor != nil }

    @discardableResult
    func start() -> Bool {
        guard monitor == nil else { return true }
        guard InputPermission.isGranted else { return false }

        monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let combo = KeyCombo.from(event: event) else { return }
            // 全局监听回调不保证在主线程，交回主 actor 再改 UI 状态。
            Task { @MainActor [weak self] in
                self?.onKeyObserved?(combo)
            }
        }
        return monitor != nil
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}
