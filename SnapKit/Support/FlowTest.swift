import AppKit

/// 区域截图集成自检：创建真实遮罩 → 模拟拖拽 → 真实采集/裁剪 → 打开编辑器 → 快照。
@MainActor
enum FlowTest {
    static var isEnabled: Bool {
        CommandLine.arguments.contains("--region-test") || CommandLine.arguments.contains("--fullscreen-test")
    }

    private static let logURL = URL(fileURLWithPath: "/tmp/snapkit-region-test.txt")

    static func run() {
        try? FileManager.default.removeItem(at: logURL)
        guard ScreenPermission.isGranted else {
            log("permission=false")
            exit(2)
        }

        NSApp.activate(ignoringOtherApps: true)

        if CommandLine.arguments.contains("--fullscreen-test") {
            runFullscreen()
            return
        }
        Task { @MainActor in
            let screen = NSScreen.main ?? NSScreen.screens[0]
            var images: [CGDirectDisplayID: CGImage] = [:]
            if let frozen = try? await ScreenCapturer.captureScreen(screen) {
                images[screen.displayID] = frozen
            }

            let session = SelectionSession(mode: .region)
            session.onRegion = { rect, screen, frozen in
                Task { @MainActor in
                    do {
                        let full: CGImage
                        if let frozen {
                            full = frozen
                        } else {
                            // 没有冻结图时等遮罩窗口消失，避免把蒙层截进去。
                            try? await Task.sleep(nanoseconds: 150_000_000)
                            full = try await ScreenCapturer.captureScreen(screen)
                        }
                        guard let cropped = ScreenCapturer.crop(full, selection: rect, screenFrame: screen.frame) else {
                            throw CaptureError.imageUnavailable
                        }
                        log("selection=\(Int(rect.width))x\(Int(rect.height))pt full=\(full.width)x\(full.height) cropped=\(cropped.width)x\(cropped.height)")

                        let editor = InlineEditorController(image: cropped, screen: screen, captureRect: rect)
                        editor.showWindow(nil)

                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                            if let window = editor.window {
                                snapshot(window, to: "/tmp/snapkit-inline-region.png")
                            }
                            log("RESULT: OK")
                            exit(0)
                        }
                    } catch {
                        log("RESULT: FAIL \(error.localizedDescription)")
                        exit(1)
                    }
                }
            }
            session.onCancel = {
                log("RESULT: cancelled")
                exit(1)
            }
            session.begin(images: images)

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                session.simulateSelection(from: CGPoint(x: 300, y: 200), to: CGPoint(x: 1100, y: 800))
            }
        }
    }

    private static func runFullscreen() {
        Task { @MainActor in
            guard let screen = NSScreen.main ?? NSScreen.screens.first else {
                log("RESULT: no screen")
                exit(1)
            }
            do {
                let image = try await ScreenCapturer.captureScreen(screen)
                let editor = InlineEditorController(image: image, screen: screen, captureRect: screen.frame)
                editor.showWindow(nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    if let window = editor.window {
                        snapshot(window, to: "/tmp/snapkit-inline-fullscreen.png")
                    }
                    log("fullscreen=\(image.width)x\(image.height) RESULT: OK")
                    exit(0)
                }
            } catch {
                log("RESULT: FAIL \(error.localizedDescription)")
                exit(1)
            }
        }
    }

    private static func snapshot(_ window: NSWindow, to path: String) {
        guard let view = window.contentView, view.bounds.width > 1 else { return }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: URL(fileURLWithPath: path))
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
