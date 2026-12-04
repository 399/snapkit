import AppKit

/// 开发期 UI 快照：不依赖屏幕录制权限，直接把窗口内容渲染成 PNG。
@MainActor
enum SnapshotTool {
    static var isEnabled: Bool {
        CommandLine.arguments.contains("--snapshot-ui") ||
        CommandLine.arguments.contains("--snapshot-ocr-hud") ||
        CommandLine.arguments.contains("--snapshot-pin") ||
        CommandLine.arguments.contains("--snapshot-annotation") ||
        CommandLine.arguments.contains("--annotation-test") ||
        CommandLine.arguments.contains("--pin-window-test") ||
        CommandLine.arguments.contains("--snapshot-zoom")
    }

    static func run() {
        if CommandLine.arguments.contains("--snapshot-pin") {
            snapshotPin()
            return
        }
        if CommandLine.arguments.contains("--snapshot-annotation") {
            snapshotAnnotationSelection()
            return
        }
        if CommandLine.arguments.contains("--annotation-test") {
            annotationEditingTest()
            return
        }
        if CommandLine.arguments.contains("--pin-window-test") {
            pinWindowTest()
            return
        }
        if CommandLine.arguments.contains("--snapshot-zoom") {
            snapshotZoomStatus()
            return
        }
        if CommandLine.arguments.contains("--snapshot-ocr-hud") {
            snapshotOCRHUD()
            return
        }
        if CommandLine.arguments.contains("--snapshot-inline") {
            snapshotInline()
            return
        }
        if CommandLine.arguments.contains("--snapshot-selection") {
            snapshotSelection()
            return
        }

        let screen = NSScreen.main ?? NSScreen.screens[0]
        let image = demoImage()
        let rect = CGRect(
            x: screen.frame.midX - CGFloat(image.width) / 2,
            y: screen.frame.midY - CGFloat(image.height) / 2,
            width: CGFloat(image.width),
            height: CGFloat(image.height)
        )
        let editor = InlineEditorController(image: image, screen: screen, captureRect: rect)
        editor.showWindow(nil)

        let settings = SettingsWindowController()
        if CommandLine.arguments.contains("--snapshot-conflict") {
            settings.updateHotKeyStates([
                .region: .registered,
                .window: .systemConflict,
                .fullscreen: .noResponse
            ])
        }
        settings.showWindow(nil)

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if let window = editor.window {
                snapshot(window, to: "/tmp/snapkit-inline-ui.png")
            }
            if let window = settings.window {
                snapshot(window, to: "/tmp/snapkit-settings-ui.png")
            }
            NSApp.terminate(nil)
        }
    }

    private static func annotationEditingTest() {
        var ok = true

        func makeCanvas() -> (NSWindow, InlineCanvasView) {
            let size = NSSize(width: 720, height: 480)
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            let canvas = InlineCanvasView(
                image: demoImage(),
                imageRect: CGRect(x: 40, y: 40, width: 640, height: 400)
            )
            canvas.frame = CGRect(origin: .zero, size: size)
            window.contentView = canvas
            window.orderFrontRegardless()
            return (window, canvas)
        }

        func mouse(
            _ type: NSEvent.EventType,
            _ point: CGPoint,
            _ flags: NSEvent.ModifierFlags,
            _ window: NSWindow
        ) -> NSEvent? {
            NSEvent.mouseEvent(
                with: type,
                location: point,
                modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: 1,
                pressure: 0.5
            )
        }

        var rectangle = Annotation(
            tool: .rectangle,
            start: CGPoint(x: 70, y: 90),
            end: CGPoint(x: 260, y: 230)
        )
        rectangle.color = .systemRed
        rectangle.lineWidth = 4

        // 同类型工具点击形状：选中并拖动。
        let (window, canvas) = makeCanvas()
        canvas.annotations = [rectangle]
        canvas.tool = .rectangle
        let center = canvas.viewPoint(forImagePoint: CGPoint(x: 150, y: 150))
        if let down = mouse(.leftMouseDown, center, [], window) {
            canvas.mouseDown(with: down)
        }
        ok = ok && canvas.selectedIndex == 0
        if let drag = mouse(.leftMouseDragged, CGPoint(x: center.x + 20, y: center.y + 10), [], window) {
            canvas.mouseDragged(with: drag)
        }
        if let up = mouse(.leftMouseUp, CGPoint(x: center.x + 20, y: center.y + 10), [], window) {
            canvas.mouseUp(with: up)
        }
        print("step1 selected=\(String(describing: canvas.selectedIndex)) start=\(canvas.annotations[0].start)")
        ok = ok && canvas.annotations[0].start.x > 70

        // 矩形左上控制点：拖动后改变边界，仍保持选中。
        let topLeft = canvas.viewPoint(forImagePoint: CGPoint(x: 110, y: 250))
        if let down = mouse(.leftMouseDown, topLeft, [], window) {
            canvas.mouseDown(with: down)
        }
        let expandedTopLeft = canvas.viewPoint(forImagePoint: CGPoint(x: 60, y: 260))
        if let drag = mouse(.leftMouseDragged, expandedTopLeft, [], window) {
            canvas.mouseDragged(with: drag)
        }
        if let up = mouse(.leftMouseUp, expandedTopLeft, [], window) {
            canvas.mouseUp(with: up)
        }
        print("step1b rect=\(canvas.annotations[0].rect) selected=\(String(describing: canvas.selectedIndex))")
        ok = ok && canvas.annotations[0].rect.minX < 110 && canvas.annotations[0].rect.maxY > 250

        // 选中后滚轮改的是标注粗细，不是截图缩放。
        let beforeWidth = canvas.annotations[0].lineWidth
        canvas.adjustLineWidthForSnapshot(by: 1)
        print("step1b2 width=\(canvas.annotations[0].lineWidth) selected=\(String(describing: canvas.selectedIndex))")
        ok = ok && canvas.annotations[0].lineWidth > beforeWidth
        ok = ok && canvas.selectedIndex == 0
        window.close()

        // 箭头只使用两个端点控制点。
        let (arrowWindow, arrowCanvas) = makeCanvas()
        var arrow = Annotation(
            tool: .arrow,
            start: CGPoint(x: 100, y: 100),
            end: CGPoint(x: 300, y: 200)
        )
        arrow.color = .systemBlue
        arrow.lineWidth = 4
        arrowCanvas.annotations = [arrow]
        arrowCanvas.tool = .arrow
        let arrowBody = arrowCanvas.viewPoint(forImagePoint: CGPoint(x: 200, y: 150))
        if let down = mouse(.leftMouseDown, arrowBody, [], arrowWindow) { arrowCanvas.mouseDown(with: down) }
        if let up = mouse(.leftMouseUp, arrowBody, [], arrowWindow) { arrowCanvas.mouseUp(with: up) }
        let arrowStart = arrowCanvas.viewPoint(forImagePoint: CGPoint(x: 100, y: 100))
        if let down = mouse(.leftMouseDown, arrowStart, [], arrowWindow) { arrowCanvas.mouseDown(with: down) }
        let movedStart = arrowCanvas.viewPoint(forImagePoint: CGPoint(x: 60, y: 60))
        if let drag = mouse(.leftMouseDragged, movedStart, [], arrowWindow) { arrowCanvas.mouseDragged(with: drag) }
        if let up = mouse(.leftMouseUp, movedStart, [], arrowWindow) { arrowCanvas.mouseUp(with: up) }
        print("step1c arrow=\(arrowCanvas.annotations[0].start) -> \(arrowCanvas.annotations[0].end)")
        ok = ok && arrowCanvas.annotations[0].start.x < 100
        ok = ok && arrowCanvas.annotations[0].end.x == 300
        arrowWindow.close()

        // 文字也有 8 个控制点，横向拉伸走 textScaleX。
        let (textWindow, textCanvas) = makeCanvas()
        var text = Annotation(
            tool: .text,
            start: CGPoint(x: 120, y: 180),
            end: CGPoint(x: 120, y: 180)
        )
        text.text = "二次编辑"
        text.fontSize = 28
        text.color = .systemBlue
        textCanvas.annotations = [text]
        textCanvas.tool = .text
        let textBody = textCanvas.viewPoint(forImagePoint: CGPoint(x: 150, y: 170))
        if let down = mouse(.leftMouseDown, textBody, [], textWindow) { textCanvas.mouseDown(with: down) }
        if let up = mouse(.leftMouseUp, textBody, [], textWindow) { textCanvas.mouseUp(with: up) }
        // 从实际右边缘开始，避免依赖字体测量误差。
        let textFont = NSFont.systemFont(ofSize: 28, weight: .semibold)
        let textWidth = (text.text as NSString).size(withAttributes: [.font: textFont]).width
        let actualRight = textCanvas.viewPoint(forImagePoint: CGPoint(x: 120 + textWidth, y: 170))
        if let down = mouse(.leftMouseDown, actualRight, [], textWindow) { textCanvas.mouseDown(with: down) }
        if let drag = mouse(.leftMouseDragged, CGPoint(x: actualRight.x + 50, y: actualRight.y), [], textWindow) { textCanvas.mouseDragged(with: drag) }
        if let up = mouse(.leftMouseUp, CGPoint(x: actualRight.x + 50, y: actualRight.y), [], textWindow) { textCanvas.mouseUp(with: up) }
        print("step1d textSelected=\(String(describing: textCanvas.selectedIndex)) scaleX=\(textCanvas.annotations[0].textScaleX)")
        ok = ok && textCanvas.annotations[0].textScaleX > 1
        textWindow.close()

        // Ctrl 拖拽生成副本，原形状保留。
        let (cloneWindow, cloneCanvas) = makeCanvas()
        cloneCanvas.annotations = [rectangle]
        cloneCanvas.tool = .rectangle
        let cloneCenter = cloneCanvas.viewPoint(forImagePoint: CGPoint(x: 150, y: 150))
        if let down = mouse(.leftMouseDown, cloneCenter, [.control], cloneWindow) {
            cloneCanvas.mouseDown(with: down)
        }
        if let drag = mouse(.leftMouseDragged, CGPoint(x: cloneCenter.x + 30, y: cloneCenter.y), [.control], cloneWindow) {
            cloneCanvas.mouseDragged(with: drag)
        }
        if let up = mouse(.leftMouseUp, CGPoint(x: cloneCenter.x + 30, y: cloneCenter.y), [.control], cloneWindow) {
            cloneCanvas.mouseUp(with: up)
        }
        print("step2 count=\(cloneCanvas.annotations.count) selected=\(String(describing: cloneCanvas.selectedIndex)) starts=\(cloneCanvas.annotations.map { $0.start.x })")
        ok = ok && cloneCanvas.annotations.count == 2 && cloneCanvas.selectedIndex == 1
        ok = ok && cloneCanvas.annotations[0].start.x == 70
        cloneWindow.close()

        // 控制器层：绘制 → 选中 → ⌃⇧C/⌃⇧V → Del。
        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let image = demoImage()
            let rect = CGRect(
                x: screen.frame.midX - 320,
                y: screen.frame.midY - 200,
                width: 640,
                height: 400
            )
            let controller = InlineEditorController(image: image, screen: screen, captureRect: rect)
            controller.showWindow(nil)
            if let editorWindow = controller.window as? InlineEditorWindow,
               let canvas = editorWindow.contentView as? InlineCanvasView {
                canvas.tool = .rectangle
                let p1 = canvas.viewPoint(forImagePoint: CGPoint(x: 100, y: 100))
                let p2 = canvas.viewPoint(forImagePoint: CGPoint(x: 250, y: 200))
                if let down = mouse(.leftMouseDown, p1, [], controller.window!) { canvas.mouseDown(with: down) }
                if let drag = mouse(.leftMouseDragged, p2, [], controller.window!) { canvas.mouseDragged(with: drag) }
                if let up = mouse(.leftMouseUp, p2, [], controller.window!) { canvas.mouseUp(with: up) }
                print("step3 count=\(canvas.annotations.count) selected=\(String(describing: canvas.selectedIndex))")
                ok = ok && canvas.annotations.count == 1

                let center = canvas.viewPoint(forImagePoint: CGPoint(x: 180, y: 150))
                if let down = mouse(.leftMouseDown, center, [], controller.window!) { canvas.mouseDown(with: down) }
                if let up = mouse(.leftMouseUp, center, [], controller.window!) { canvas.mouseUp(with: up) }
                print("step4 selected=\(String(describing: canvas.selectedIndex))")
                ok = ok && canvas.selectedIndex == 0

                func key(_ keyCode: UInt16, _ chars: String, _ flags: NSEvent.ModifierFlags) -> NSEvent? {
                    NSEvent.keyEvent(
                        with: .keyDown,
                        location: .zero,
                        modifierFlags: flags,
                        timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: controller.window?.windowNumber ?? 0,
                        context: nil,
                        characters: chars,
                        charactersIgnoringModifiers: chars,
                        isARepeat: false,
                        keyCode: keyCode
                    )
                }

                if let copy = key(8, "c", [.control, .shift]) {
                    _ = editorWindow.keyHandler?(copy)
                }
                if let paste = key(9, "v", [.control, .shift]) {
                    _ = editorWindow.keyHandler?(paste)
                }
                print("step5 count=\(canvas.annotations.count) selected=\(String(describing: canvas.selectedIndex))")
                ok = ok && canvas.annotations.count == 2
                ok = ok && canvas.selectedIndex == 1

                if let delete = key(51, "\u{7F}", []) {
                    _ = editorWindow.keyHandler?(delete)
                }
                print("step6 count=\(canvas.annotations.count) selected=\(String(describing: canvas.selectedIndex))")
                ok = ok && canvas.annotations.count == 1
            } else {
                ok = false
            }
            controller.close()
        } else {
            ok = false
        }

        print("ANNOTATION TEST: \(ok ? "OK" : "FAIL")")
        exit(ok ? 0 : 1)
    }

    private static func pinWindowTest() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString("SnapKit 剪贴板钉图\n这是一段测试文字。", forType: .string)
        let coordinator = CaptureCoordinator()
        coordinator.pinClipboard()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            let windows = NSApp.windows.filter { $0.level == .screenSaver && $0.isVisible }
            guard let window = windows.first,
                  let canvas = window.contentView as? InlineCanvasView else {
                print("PIN WINDOW: FAIL")
                NSApp.terminate(nil)
                return
            }
            snapshot(window, to: "/tmp/snapkit-pin-window.png")
            print("PIN WINDOW: OK imageRect=\(canvas.imageRect) source=\(canvas.sourceImage.width)x\(canvas.sourceImage.height)")
            _ = coordinator
            NSApp.terminate(nil)
        }
    }

    private static func snapshotZoomStatus() {
        let size = NSSize(width: 720, height: 480)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let canvas = InlineCanvasView(
            image: demoImage(),
            imageRect: CGRect(x: 150, y: 90, width: 400, height: 300)
        )
        canvas.frame = CGRect(origin: .zero, size: size)
        window.contentView = canvas
        window.orderFrontRegardless()
        canvas.showZoomStatusForSnapshot(150)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            snapshot(window, to: "/tmp/snapkit-zoom-status.png")
            NSApp.terminate(nil)
        }
    }

    private static func snapshotAnnotationSelection() {
        let size = NSSize(width: 720, height: 480)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let image = demoImage()
        let canvas = InlineCanvasView(
            image: image,
            imageRect: CGRect(x: 40, y: 40, width: 640, height: 400)
        )
        canvas.frame = CGRect(origin: .zero, size: size)

        var rectangle = Annotation(
            tool: .rectangle,
            start: CGPoint(x: 70, y: 90),
            end: CGPoint(x: 260, y: 230)
        )
        rectangle.color = .systemRed
        rectangle.lineWidth = 4

        var text = Annotation(
            tool: .text,
            start: CGPoint(x: 300, y: 170),
            end: CGPoint(x: 300, y: 170)
        )
        text.text = "二次编辑"
        text.color = .systemBlue
        text.fontSize = 28

        var arrow = Annotation(
            tool: .arrow,
            start: CGPoint(x: 360, y: 90),
            end: CGPoint(x: 540, y: 190)
        )
        arrow.color = .systemPurple
        arrow.lineWidth = 4

        canvas.annotations = [rectangle, text, arrow]
        canvas.tool = .rectangle
        canvas.selectedIndex = 0
        window.contentView = canvas
        window.orderFrontRegardless()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            snapshot(window, to: "/tmp/snapkit-annotation-selection.png")
            canvas.tool = .arrow
            canvas.selectedIndex = 2
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                snapshot(window, to: "/tmp/snapkit-arrow-selection.png")
                NSApp.terminate(nil)
            }
        }
    }

    private static func snapshotPin() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString("SnapKit 剪贴板钉图\n支持中文与多行文字，\n自动换行并以图片显示。", forType: .string)
        guard let image = ClipboardPin.imageFromPasteboard() else {
            print("PIN RENDER: FAIL")
            NSApp.terminate(nil)
            return
        }
        let rep = NSBitmapImageRep(cgImage: image)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: "/tmp/snapkit-pin-render.png"))
        }
        print("PIN RENDER: OK \(image.width)x\(image.height)")
        NSApp.terminate(nil)
    }

    private static func snapshotInline() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            NSApp.terminate(nil)
            return
        }
        let image = demoImage()
        let rect = CGRect(
            x: screen.frame.midX - CGFloat(image.width) / 2,
            y: screen.frame.midY - CGFloat(image.height) / 2,
            width: CGFloat(image.width),
            height: CGFloat(image.height)
        )
        let controller = InlineEditorController(image: image, screen: screen, captureRect: rect)
        controller.showWindow(nil)

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if let window = controller.window {
                snapshot(window, to: "/tmp/snapkit-inline-ui.png")
            }
            NSApp.terminate(nil)
        }
    }

    private static func snapshotOCRHUD() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            NSApp.terminate(nil)
            return
        }
        let hud = OCRResultHUD()
        let rect = CGRect(
            x: screen.frame.midX - 160,
            y: screen.frame.midY - 100,
            width: 320,
            height: 200
        )
        hud.show("已识别 12 行，已复制", success: true, near: rect, on: screen)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            if let window = hud.windowForSnapshot {
                snapshot(window, to: "/tmp/snapkit-ocr-hud.png")
            }
            hud.dismiss()
            NSApp.terminate(nil)
        }
    }

    private static func snapshotSelection() {
        let size = NSSize(width: 720, height: 480)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let view = SelectionView(frame: NSRect(origin: .zero, size: size), mode: .region)
        view.backgroundImage = selectionDemoImage(size: size)
        window.contentView = view
        window.orderFrontRegardless()

        view.simulatePointer(at: CGPoint(x: size.width / 2, y: size.height / 2))
        view.simulateSelection(
            from: CGPoint(x: 90, y: 90),
            to: CGPoint(x: 620, y: 380)
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            snapshot(view.window ?? window, to: "/tmp/snapkit-selection-ui.png")
            view.simulateColorFormat(rgb: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                snapshot(view.window ?? window, to: "/tmp/snapkit-selection-rgb.png")
                NSApp.terminate(nil)
            }
        }
    }

    private static func selectionDemoImage(size: NSSize) -> CGImage {
        let image = NSImage(size: size)
        image.lockFocus()

        let halfW = size.width / 2
        let halfH = size.height / 2
        NSColor(calibratedRed: 1, green: 0, blue: 0, alpha: 1).setFill()
        NSRect(x: 0, y: halfH, width: halfW, height: halfH).fill()
        NSColor(calibratedRed: 0, green: 0.75, blue: 0.2, alpha: 1).setFill()
        NSRect(x: halfW, y: halfH, width: halfW, height: halfH).fill()
        NSColor(calibratedRed: 0.1, green: 0.25, blue: 1, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: halfW, height: halfH).fill()
        NSColor(calibratedWhite: 0.95, alpha: 1).setFill()
        NSRect(x: halfW, y: 0, width: halfW, height: halfH).fill()

        NSColor(calibratedRed: 1, green: 0, blue: 1, alpha: 1).setFill()
        NSRect(x: size.width / 2 - 3, y: size.height / 2 - 3, width: 6, height: 6).fill()

        let title = "SnapKit 取色"
        title.draw(
            at: NSPoint(x: 28, y: size.height - 60),
            withAttributes: [
                .font: NSFont.systemFont(ofSize: 28, weight: .bold),
                .foregroundColor: NSColor.white
            ]
        )

        image.unlockFocus()
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    }

    private static func snapshot(_ window: NSWindow, to path: String) {
        guard let view = window.contentView, view.bounds.width > 1 else { return }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: URL(fileURLWithPath: path))
        print("snapshot: \(path)")
    }

    private static func demoImage() -> CGImage {
        let size = NSSize(width: 640, height: 400)
        let image = NSImage(size: size)
        image.lockFocus()

        NSColor(calibratedWhite: 0.97, alpha: 1).setFill()
        NSRect(origin: .zero, size: size).fill()

        NSColor.systemBlue.withAlphaComponent(0.85).setFill()
        NSBezierPath(roundedRect: NSRect(x: 36, y: 240, width: 220, height: 110), xRadius: 12, yRadius: 12).fill()

        NSColor.systemOrange.withAlphaComponent(0.9).setFill()
        NSBezierPath(ovalIn: NSRect(x: 330, y: 210, width: 170, height: 120)).fill()

        NSColor.systemGreen.withAlphaComponent(0.8).setFill()
        NSBezierPath(roundedRect: NSRect(x: 390, y: 60, width: 200, height: 90), xRadius: 8, yRadius: 8).fill()

        let title = "SnapKit 截图预览"
        title.draw(
            at: NSPoint(x: 36, y: 150),
            withAttributes: [
                .font: NSFont.systemFont(ofSize: 28, weight: .semibold),
                .foregroundColor: NSColor(calibratedWhite: 0.15, alpha: 1)
            ]
        )

        image.unlockFocus()
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    }
}
