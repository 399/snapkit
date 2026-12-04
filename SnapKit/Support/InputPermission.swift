import AppKit
import ApplicationServices
import CoreGraphics

/// 输入监控权限。授权后可以用全局按键监听判断快捷键是否真的被本应用收到。
enum InputPermission {
    static var isGranted: Bool {
        CGPreflightListenEventAccess() || AXIsProcessTrusted()
    }

    @discardableResult
    static func request() -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        if CGPreflightListenEventAccess() { return true }

        // 系统会弹“输入监控”授权提示；授权后通常需要重启应用才生效。
        let granted = CGRequestListenEventAccess()
        if !granted {
            openSystemSettings()
        }
        return CGPreflightListenEventAccess()
    }

    static func openSystemSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")
        if let url { NSWorkspace.shared.open(url) }
    }
}
