import AppKit
import CoreGraphics

struct WindowHit {
    let windowID: CGWindowID
    let frame: CGRect // AppKit 全局坐标（原点主屏左下）
    let owner: String
    let title: String

    var displayName: String {
        if title.isEmpty { return owner }
        if owner.isEmpty { return title }
        return "\(owner) — \(title)"
    }
}

/// 按屏幕坐标找鼠标下方最上层的普通窗口。
enum WindowHitTester {
    /// 这些进程的窗口不是用户想截的目标。
    private static let ignoredOwners: Set<String> = [
        "Window Server", "Dock", "Control Center", "Notification Center", "SystemUIServer"
    ]

    static func hit(at point: CGPoint) -> WindowHit? {
        guard let list = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else { return nil }

        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        let myPID = ProcessInfo.processInfo.processIdentifier

        for info in list {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != myPID else { continue }
            guard let alpha = info[kCGWindowAlpha as String] as? Double, alpha > 0.05 else { continue }
            guard let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  let x = (bounds["X"] as? NSNumber)?.doubleValue,
                  let y = (bounds["Y"] as? NSNumber)?.doubleValue,
                  let width = (bounds["Width"] as? NSNumber)?.doubleValue,
                  let height = (bounds["Height"] as? NSNumber)?.doubleValue
            else { continue }

            guard width >= 40, height >= 40 else { continue }

            let appKitRect = CGRect(
                x: x,
                y: mainHeight - y - height,
                width: width,
                height: height
            )
            guard appKitRect.contains(point) else { continue }

            let owner = info[kCGWindowOwnerName as String] as? String ?? ""
            guard !ignoredOwners.contains(owner) else { continue }

            let number = (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value ?? 0
            guard number != 0 else { continue }

            return WindowHit(
                windowID: number,
                frame: appKitRect,
                owner: owner,
                title: info[kCGWindowName as String] as? String ?? ""
            )
        }
        return nil
    }
}
