import AppKit
import CoreGraphics

enum ScreenPermission {
    static var isGranted: Bool { CGPreflightScreenCaptureAccess() }

    /// 先激活应用，否则 LSUIElement 应用的系统授权弹窗可能不出现。
    @discardableResult
    static func request() -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        return CGRequestScreenCaptureAccess()
    }

    static func openSystemSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
        if let url { NSWorkspace.shared.open(url) }
    }

    static func explainAndOpenSettings() {
        let alert = NSAlert()
        alert.messageText = "需要“屏幕录制”权限"
        alert.informativeText = "SnapKit 使用系统 ScreenCaptureKit 截图。请在“系统设置 → 隐私与安全性 → 屏幕录制”中勾选 SnapKit，然后重新启动应用。"
        alert.addButton(withTitle: "打开系统设置")
        alert.addButton(withTitle: "取消")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            openSystemSettings()
        }
    }
}
