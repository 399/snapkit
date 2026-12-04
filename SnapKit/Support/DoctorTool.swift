import AppKit
import ScreenCaptureKit

/// 诊断模式：在正常 App 事件循环里做一次真实采集，结果写到 /tmp。
@MainActor
enum DoctorTool {
    static var isEnabled: Bool { CommandLine.arguments.contains("--doctor") }

    private static let logURL = URL(fileURLWithPath: "/tmp/snapkit-doctor.txt")

    static func run() {
        try? FileManager.default.removeItem(at: logURL)
        log("bundle=\(Bundle.main.bundleIdentifier ?? "-")")
        log("path=\(Bundle.main.bundlePath)")
        log("screenPermission=\(ScreenPermission.isGranted)")
        log("inputMonitoring=\(InputPermission.isGranted)")

        guard ScreenPermission.isGranted else {
            log("RESULT: 权限未授予")
            exit(2)
        }

        NSApp.activate(ignoringOtherApps: true)

        // 防止采集接口异常时进程一直挂着。
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) {
            log("RESULT: 超时，未拿到截图")
            exit(1)
        }

        Task {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                log("displays=\(content.displays.count) windows=\(content.windows.count)")

                guard let screen = NSScreen.screens.first else {
                    log("RESULT: 没有可用显示器")
                    exit(1)
                }

                let image = try await ScreenCapturer.captureScreen(screen)
                let url = URL(fileURLWithPath: "/tmp/snapkit-doctor.png")
                try ImageExporter.savePNG(image, to: url)
                log("RESULT: 采集成功 \(image.width)×\(image.height) -> \(url.path)")
                exit(0)
            } catch {
                log("RESULT: 采集失败 \(error.localizedDescription)")
                exit(1)
            }
        }
    }

    private static func log(_ text: String) {
        print(text)
        let line = text + "\n"
        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: logURL) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: logURL)
        }
    }
}
