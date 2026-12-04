import AppKit

/// 窗口截图自检：找一个屏幕上的普通窗口，走真实的命中与采集路径。
@MainActor
enum WindowTest {
    static var isEnabled: Bool { CommandLine.arguments.contains("--window-test") }

    private static let logURL = URL(fileURLWithPath: "/tmp/snapkit-window-test.txt")

    static func run() {
        try? FileManager.default.removeItem(at: logURL)
        guard ScreenPermission.isGranted else {
            log("permission=false")
            exit(2)
        }

        NSApp.activate(ignoringOtherApps: true)

        guard let screen = NSScreen.screens.first else {
            log("RESULT: no screen")
            exit(1)
        }

        Task { @MainActor in
            guard let hit = findWindow(on: screen) else {
                log("RESULT: 没找到可截的窗口")
                exit(1)
            }
            log("target=\(hit.owner) — \(hit.title) frame=\(hit.frame)")

            do {
                let scale = NSScreen.screen(containing: hit.frame)?.backingScaleFactor ?? screen.backingScaleFactor
                let image = try await ScreenCapturer.captureWindow(id: hit.windowID, scale: scale)
                let url = URL(fileURLWithPath: "/tmp/snapkit-window-test.png")
                try ImageExporter.savePNG(image, to: url)

                let editor = InlineEditorController(image: image, screen: screen, captureRect: hit.frame)
                editor.showWindow(nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    if let window = editor.window {
                        snapshot(window, to: "/tmp/snapkit-inline-window.png")
                    }
                    log("RESULT: OK \(image.width)x\(image.height) -> \(url.path)")
                    exit(0)
                }
            } catch {
                log("RESULT: FAIL \(error.localizedDescription)")
                exit(1)
            }
        }
    }

    private static func findWindow(on screen: NSScreen) -> WindowHit? {
        var y = screen.frame.minY + 40
        while y < screen.frame.maxY - 40 {
            var x = screen.frame.minX + 40
            while x < screen.frame.maxX - 40 {
                if let hit = WindowHitTester.hit(at: CGPoint(x: x, y: y)),
                   hit.frame.width >= 400, hit.frame.height >= 300 {
                    return hit
                }
                x += 120
            }
            y += 120
        }
        return nil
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
