import AppKit

/// 开发期 UI 快照：不依赖屏幕录制权限，直接把窗口内容渲染成 PNG。
@MainActor
enum SnapshotTool {
    static var isEnabled: Bool {
        CommandLine.arguments.contains("--snapshot-ui") ||
        CommandLine.arguments.contains("--snapshot-ocr-hud") ||
        CommandLine.arguments.contains("--snapshot-pin") ||
        CommandLine.arguments.contains("--snapshot-annotation") ||
        CommandLine.arguments.contains("--snapshot-text-style") ||
        CommandLine.arguments.contains("--snapshot-text-input") ||
        CommandLine.arguments.contains("--editor-persistence-test") ||
        CommandLine.arguments.contains("--annotation-test") ||
        CommandLine.arguments.contains("--pin-window-test") ||
        CommandLine.arguments.contains("--fast-capture-test") ||
        CommandLine.arguments.contains("--selection-screen-test") ||
        CommandLine.arguments.contains("--pin-clipboard-test") ||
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
        if CommandLine.arguments.contains("--snapshot-text-style") {
            snapshotTextStyles()
            return
        }
        if CommandLine.arguments.contains("--snapshot-text-input") {
            snapshotTextInput()
            return
        }
        if CommandLine.arguments.contains("--editor-persistence-test") {
            editorPersistenceTest()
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
        if CommandLine.arguments.contains("--fast-capture-test") {
            fastCaptureTest()
            return
        }
        if CommandLine.arguments.contains("--selection-screen-test") {
            selectionScreenTest()
            return
        }
        if CommandLine.arguments.contains("--pin-clipboard-test") {
            clipboardPinTest()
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

    private static func findFontSizeField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField,
           field.accessibilityLabel() == "文字字号（像素）" {
            return field
        }
        for subview in view.subviews {
            if let found = findFontSizeField(in: subview) { return found }
        }
        return nil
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
            _ window: NSWindow,
            clickCount: Int = 1
        ) -> NSEvent? {
            NSEvent.mouseEvent(
                with: type,
                location: point,
                modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: clickCount,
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

        // 悬停出现边缘阴影；任意绘图工具单击既有标注都进入编辑态并能直接拖动。
        let (hoverWindow, hoverCanvas) = makeCanvas()
        hoverCanvas.annotations = [rectangle]
        hoverCanvas.tool = .ellipse
        let hoverCenter = hoverCanvas.viewPoint(forImagePoint: CGPoint(x: 150, y: 150))
        if let move = mouse(.mouseMoved, hoverCenter, [], hoverWindow) { hoverCanvas.mouseMoved(with: move) }
        print("step1c2 hovered=\(String(describing: hoverCanvas.hoveredAnnotationIndex))")
        ok = ok && hoverCanvas.hoveredAnnotationIndex == 0

        if let down = mouse(.leftMouseDown, hoverCenter, [], hoverWindow) { hoverCanvas.mouseDown(with: down) }
        if let up = mouse(.leftMouseUp, hoverCenter, [], hoverWindow) { hoverCanvas.mouseUp(with: up) }
        let selectedWithMouse = hoverCanvas.selectedIndex == 0
        let imageRectBeforeDrag = hoverCanvas.imageRect
        let startBeforeDrag = hoverCanvas.annotations[0].start
        if let down = mouse(.leftMouseDown, hoverCenter, [], hoverWindow) { hoverCanvas.mouseDown(with: down) }
        if let drag = mouse(.leftMouseDragged, CGPoint(x: hoverCenter.x + 30, y: hoverCenter.y + 20), [], hoverWindow) {
            hoverCanvas.mouseDragged(with: drag)
        }
        if let up = mouse(.leftMouseUp, CGPoint(x: hoverCenter.x + 30, y: hoverCenter.y + 20), [], hoverWindow) {
            hoverCanvas.mouseUp(with: up)
        }
        let movedWithMouse = hoverCanvas.annotations[0].start != startBeforeDrag
        let imageStayed = hoverCanvas.imageRect == imageRectBeforeDrag
        print("step1c3 selected=\(selectedWithMouse) moved=\(movedWithMouse) imageStayed=\(imageStayed)")
        ok = ok && selectedWithMouse && movedWithMouse && imageStayed
        hoverWindow.close()

        // 文字四角缩放字号，上方圆点旋转，Shift + 四角恢复水平。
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

        func textGeometry(_ annotation: Annotation) -> CGRect {
            AnnotationRenderer.textRect(for: annotation, scale: 1)
        }
        func rotate(_ point: CGPoint, around center: CGPoint, by angle: CGFloat) -> CGPoint {
            let c = cos(angle), s = sin(angle)
            let dx = point.x - center.x, dy = point.y - center.y
            return CGPoint(x: center.x + dx * c - dy * s, y: center.y + dx * s + dy * c)
        }

        var geometry = textGeometry(textCanvas.annotations[0])
        let topRight = textCanvas.viewPoint(forImagePoint: CGPoint(x: geometry.maxX, y: geometry.maxY))
        if let down = mouse(.leftMouseDown, topRight, [], textWindow) { textCanvas.mouseDown(with: down) }
        if let drag = mouse(.leftMouseDragged, CGPoint(x: topRight.x + 50, y: topRight.y + 10), [], textWindow) { textCanvas.mouseDragged(with: drag) }
        if let up = mouse(.leftMouseUp, CGPoint(x: topRight.x + 50, y: topRight.y + 10), [], textWindow) { textCanvas.mouseUp(with: up) }
        let scaled = textCanvas.annotations[0]
        print("step1d textSelected=\(String(describing: textCanvas.selectedIndex)) fontSize=\(scaled.fontSize) width=\(textGeometry(scaled).width)")
        ok = ok && scaled.fontSize > 28

        geometry = textGeometry(scaled)
        let textCenter = CGPoint(x: geometry.midX, y: geometry.midY)
        let scale = textCanvas.imageRect.width / CGFloat(textCanvas.sourceImage.width)
        let rotateAnchor = CGPoint(x: textCenter.x, y: geometry.maxY + 18 / max(scale, 0.001))
        let rotateView = textCanvas.viewPoint(forImagePoint: rotateAnchor)
        if let down = mouse(.leftMouseDown, rotateView, [], textWindow) { textCanvas.mouseDown(with: down) }
        let rotateTarget = textCanvas.viewPoint(forImagePoint: CGPoint(x: textCenter.x + geometry.width / 2, y: textCenter.y))
        if let drag = mouse(.leftMouseDragged, rotateTarget, [], textWindow) { textCanvas.mouseDragged(with: drag) }
        if let up = mouse(.leftMouseUp, rotateTarget, [], textWindow) { textCanvas.mouseUp(with: up) }
        let rotated = textCanvas.annotations[0]
        print("step1e rotation=\(rotated.rotation)")
        ok = ok && abs(rotated.rotation) > 0.2

        geometry = textGeometry(rotated)
        let rotatedCenter = CGPoint(x: geometry.midX, y: geometry.midY)
        let rotatedTopRight = rotate(
            CGPoint(x: geometry.maxX, y: geometry.maxY),
            around: rotatedCenter,
            by: rotated.rotation
        )
        let rotatedTopRightView = textCanvas.viewPoint(forImagePoint: rotatedTopRight)
        if let down = mouse(.leftMouseDown, rotatedTopRightView, [.shift], textWindow) { textCanvas.mouseDown(with: down) }
        let resetTarget = CGPoint(x: rotatedTopRightView.x + 20, y: rotatedTopRightView.y - 12)
        if let drag = mouse(.leftMouseDragged, resetTarget, [.shift], textWindow) { textCanvas.mouseDragged(with: drag) }
        if let up = mouse(.leftMouseUp, resetTarget, [.shift], textWindow) { textCanvas.mouseUp(with: up) }
        let reset = textCanvas.annotations[0]
        print("step1f rotation=\(reset.rotation) fontSize=\(reset.fontSize)")
        ok = ok && abs(reset.rotation) < 0.001
        ok = ok && abs(reset.fontSize - rotated.fontSize) < 0.001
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
                ok = ok && canvas.annotations.count == 1 && canvas.selectedIndex == 0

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

                // Tab 在箭头/直线之间切换，并同步选中图形与当前工具。
                canvas.tool = .arrow
                let a1 = canvas.viewPoint(forImagePoint: CGPoint(x: 80, y: 80))
                let a2 = canvas.viewPoint(forImagePoint: CGPoint(x: 220, y: 160))
                if let down = mouse(.leftMouseDown, a1, [], controller.window!) { canvas.mouseDown(with: down) }
                if let drag = mouse(.leftMouseDragged, a2, [], controller.window!) { canvas.mouseDragged(with: drag) }
                if let up = mouse(.leftMouseUp, a2, [], controller.window!) { canvas.mouseUp(with: up) }
                let arrowIndex = canvas.annotations.count - 1
                ok = ok && canvas.selectedIndex == arrowIndex
                if let tab = key(48, "\t", []) { canvas.keyDown(with: tab) }
                print("step7 tool=\(canvas.tool.rawValue) annotation=\(canvas.annotations[arrowIndex].tool.rawValue)")
                ok = ok && canvas.tool == .line && canvas.annotations[arrowIndex].tool == .line
                if let tab = key(48, "\t", []) { _ = editorWindow.keyHandler?(tab) }
                ok = ok && canvas.tool == .arrow && canvas.annotations[arrowIndex].tool == .arrow

                // 文字输入框必须透明，且宽度随输入内容增长。
                canvas.tool = .text
                let textStart = canvas.viewPoint(forImagePoint: CGPoint(x: 300, y: 220))
                if let down = mouse(.leftMouseDown, textStart, [], controller.window!) { canvas.mouseDown(with: down) }
                if let up = mouse(.leftMouseUp, textStart, [], controller.window!) { canvas.mouseUp(with: up) }
                if let field = canvas.subviews.compactMap({ $0 as? NSTextField }).first {
                    let transparent = !field.drawsBackground && !field.isBezeled && !field.isBordered
                    let initialWidth = field.frame.width
                    let scale = canvas.imageRect.width / CGFloat(canvas.sourceImage.width)
                    let expectedFieldFont = canvas.textFontSize * scale
                    let fontMatches = abs((field.font?.pointSize ?? 0) - expectedFieldFont) < 0.01
                    let editingHidden = canvas.editingAnnotationIndex == nil
                    if let editor = field.currentEditor() {
                        editor.string = "文字输入框宽度测试"
                    } else {
                        field.stringValue = "文字输入框宽度测试"
                    }
                    controller.controlTextDidChange(
                        Notification(name: NSControl.textDidChangeNotification, object: field)
                    )
                    print("step8 fieldTransparent=\(transparent) width=\(initialWidth)->\(field.frame.width) fontMatches=\(fontMatches) editingHidden=\(editingHidden)")
                    ok = ok && transparent
                    ok = ok && field.frame.width > initialWidth
                    ok = ok && fontMatches
                    ok = ok && editingHidden

                    // 回车提交后，双击这段文字应回填原内容并允许改写。
                    if let action = field.action {
                        NSApp.sendAction(action, to: field.target, from: field)
                    }
                    // 默认鼠标工具下也应能双击文字重新编辑。
                    canvas.tool = .select
                    let textIndex = canvas.annotations.indices.last {
                        canvas.annotations[$0].tool == .text
                    }
                    if let textIndex {
                        let before = canvas.annotations[textIndex]
                        let committedSize = abs(before.fontSize - canvas.textFontSize) < 0.001
                        let fontField = findFontSizeField(in: canvas)
                        var controlApplied = false
                        if let fontField {
                            let shown = fontField.integerValue
                            fontField.stringValue = "48"
                            if let action = fontField.action {
                                NSApp.sendAction(action, to: fontField.target, from: fontField)
                            }
                            controlApplied = abs(canvas.annotations[textIndex].fontSize - 48) < 0.001
                            print("step8b fontControlShouldShow=\(shown) fontControlApplied=\(controlApplied)")
                        } else {
                            print("step8b fontControl missing")
                        }
                        ok = ok && committedSize && controlApplied
                        let textBeforeEdit = canvas.annotations[textIndex]
                        let rect = AnnotationRenderer.textRect(for: textBeforeEdit, scale: 1)
                        let textPoint = canvas.viewPoint(forImagePoint: CGPoint(x: rect.midX, y: rect.midY))
                        if let down = mouse(.leftMouseDown, textPoint, [], controller.window!, clickCount: 2) {
                            canvas.mouseDown(with: down)
                        }
                        if let editField = canvas.subviews.compactMap({ $0 as? NSTextField }).first {
                            let prefilled = editField.stringValue == textBeforeEdit.text
                            let editFontMatches = abs((editField.font?.pointSize ?? 0) - textBeforeEdit.fontSize * scale) < 0.01
                            let editAnnotationHidden = canvas.editingAnnotationIndex == textIndex
                            if let editor = editField.currentEditor() {
                                editor.string = "重新编辑成功"
                            } else {
                                editField.stringValue = "重新编辑成功"
                            }
                            if let action = editField.action {
                                NSApp.sendAction(action, to: editField.target, from: editField)
                            }
                            let edited = canvas.annotations.indices.contains(textIndex)
                                && canvas.annotations[textIndex].text == "重新编辑成功"
                            let fontSizeKept = abs(canvas.annotations[textIndex].fontSize - textBeforeEdit.fontSize) < 0.001
                            print("step9 textPrefilled=\(prefilled) edited=\(edited) fontSizeKept=\(fontSizeKept) fontMatches=\(editFontMatches) hidden=\(editAnnotationHidden)")
                            ok = ok && prefilled && edited && fontSizeKept && editFontMatches && editAnnotationHidden
                        } else {
                            print("step9 edit field missing")
                            ok = false
                        }
                    } else {
                        print("step9 committed text missing")
                        ok = false
                    }
                } else {
                    print("step8 field missing")
                    ok = false
                }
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

    private static func clipboardPinTest() {
        let image = demoImage()
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        ImageExporter.copyToPasteboard(image)
        let decoded = ClipboardPin.imageFromPasteboard()
        let imageOK = decoded?.width == image.width && decoded?.height == image.height

        pasteboard.clearContents()
        pasteboard.setString("SnapKit 贴图文字\n第二行", forType: .string)
        let textImage = ClipboardPin.imageFromPasteboard()
        let textOK = textImage != nil && textImage!.width >= 160 && textImage!.height >= 48
        pasteboard.clearContents()

        let ok = imageOK && textOK
        print("CLIPBOARD PIN TEST: \(ok ? "OK" : "FAIL") image=\(imageOK) text=\(textOK) textSize=\(textImage.map { "\($0.width)x\($0.height)" } ?? "nil")")
        exit(ok ? 0 : 1)
    }

    private static func selectionScreenTest() {
        let screens = NSScreen.screens
        guard screens.count >= 2 else {
            print("SELECTION SCREEN TEST: SKIP screens=\(screens.count)")
            exit(0)
        }
        let mouse = NSEvent.mouseLocation
        let expected = screens.first(where: { $0.frame.contains(mouse) }) ?? screens[0]
        let session = SelectionSession(mode: .region)
        session.begin()

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            let overlays = NSApp.windows.compactMap { $0 as? SelectionOverlayWindow }
            let active = overlays.filter { $0.selectionView.isActiveScreen }
            let acceptsFirstClick = overlays.allSatisfy {
                $0.selectionView.acceptsFirstMouse(for: nil)
            }
            let ok = overlays.count == screens.count
                && active.count == 1
                && session.activeScreen === expected
                && acceptsFirstClick
            let activeFrame = active.first.map { "\($0.hostScreen.frame)" } ?? "nil"
            for (index, overlay) in overlays.enumerated() {
                snapshot(overlay, to: "/tmp/snapkit-dual-\(index).png")
            }
            print("SELECTION SCREEN TEST: \(ok ? "OK" : "FAIL") overlays=\(overlays.count) active=\(active.count) activeFrame=\(activeFrame) expected=\(expected.frame) firstClick=\(acceptsFirstClick)")
            session.close()
            exit(ok ? 0 : 1)
        }
    }

    private static func fastCaptureTest() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            print("FAST CAPTURE TEST: FAIL no screen")
            exit(1)
        }
        let image = demoImage()
        let rect = CGRect(
            x: screen.frame.midX - CGFloat(image.width) / 2,
            y: screen.frame.midY - CGFloat(image.height) / 2,
            width: CGFloat(image.width),
            height: CGFloat(image.height)
        )
        let old = Prefs.fastCapture

        let coordinator = CaptureCoordinator()
        NSPasteboard.general.clearContents()
        Prefs.fastCapture = true
        coordinator.deliverCapture(image, screen: screen, captureRect: rect)

        let png = NSPasteboard.general.data(forType: .png)
        let ok = png != nil && coordinator.editorCount == 0
        Prefs.fastCapture = old
        print("FAST CAPTURE TEST: \(ok ? "OK" : "FAIL") clipboard=\(png?.count ?? 0) editors=\(coordinator.editorCount) restored=\(old)")
        exit(ok ? 0 : 1)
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


    private static func snapshotTextStyles() {
        let size = NSSize(width: 720, height: 360)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let background = NSImage(size: NSSize(width: 640, height: 300))
        background.lockFocus()
        NSColor(calibratedWhite: 0.93, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: 640, height: 300).fill()
        background.unlockFocus()
        let backgroundImage = background.cgImage(forProposedRect: nil, context: nil, hints: nil)!

        let canvas = InlineCanvasView(
            image: backgroundImage,
            imageRect: CGRect(x: 40, y: 40, width: 640, height: 300)
        )
        canvas.frame = CGRect(origin: .zero, size: size)

        func sample(_ text: String, y: CGFloat, outline: CGFloat, background: Bool) -> Annotation {
            var annotation = Annotation(
                tool: .text,
                start: CGPoint(x: 80, y: y),
                end: CGPoint(x: 80, y: y)
            )
            annotation.text = text
            annotation.color = .systemRed
            annotation.fontSize = 48
            annotation.textOutlineRatio = outline
            annotation.textBackgroundFill = background
            return annotation
        }

        canvas.annotations = [
            sample("常规：阴影", y: 210, outline: 0, background: false),
            sample("描边：细描边", y: 130, outline: 0.05, background: false),
            sample("填充：底色", y: 50, outline: 0, background: true)
        ]
        canvas.tool = .select
        window.contentView = canvas
        window.orderFrontRegardless()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            snapshot(window, to: "/tmp/snapkit-text-styles.png")
            NSApp.terminate(nil)
        }
    }


    private static func snapshotTextInput() {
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
        // 让指针落在截图内，快照里能看到工具条。
        CGWarpMouseCursorPosition(CGPoint(x: rect.midX, y: rect.midY))
        let controller = InlineEditorController(image: image, screen: screen, captureRect: rect)
        controller.showWindow(nil)
        guard let canvas = controller.window?.contentView as? InlineCanvasView else {
            NSApp.terminate(nil)
            return
        }

        let fillMode = CommandLine.arguments.contains("--fill-text")
        if fillMode {
            canvas.textBackgroundFill = true
        }
        canvas.tool = .text
        let point = canvas.viewPoint(forImagePoint: CGPoint(x: 260, y: 260))
        if let down = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: point,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: controller.window?.windowNumber ?? 0,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 0.5
        ) {
            canvas.mouseDown(with: down)
        }
        if let field = canvas.subviews.compactMap({ $0 as? NSTextField }).first,
           let editor = field.currentEditor() {
            editor.string = "透明输入框会随文字变宽"
            controller.controlTextDidChange(
                Notification(name: NSControl.textDidChangeNotification, object: field)
            )
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let suffix = fillMode ? "-fill" : ""
            if let window = controller.window {
                snapshot(window, to: "/tmp/snapkit-text-input\(suffix).png")
            }
            if let field = canvas.subviews.compactMap({ $0 as? NSTextField }).first,
               let action = field.action {
                NSApp.sendAction(action, to: field.target, from: field)
            }
            canvas.selectedIndex = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                if let window = controller.window {
                    snapshot(window, to: "/tmp/snapkit-text-committed\(suffix).png")
                }
                NSApp.terminate(nil)
            }
        }
    }


    private static func editorPersistenceTest() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            print("EDITOR PASSTHROUGH: FAIL no screen")
            exit(1)
        }
        let image = demoImage()
        let rect = CGRect(
            x: screen.frame.midX - CGFloat(image.width) / 2,
            y: screen.frame.midY - CGFloat(image.height) / 2,
            width: CGFloat(image.width),
            height: CGFloat(image.height)
        )
        let originalMouse = NSEvent.mouseLocation

        let controller = InlineEditorController(image: image, screen: screen, captureRect: rect)
        controller.showWindow(nil)
        guard let window = controller.window,
              let canvas = window.contentView as? InlineCanvasView else {
            print("EDITOR PASSTHROUGH: FAIL no window")
            exit(1)
        }
        let visibleAfterShow = window.isVisible

        // 指针在截图外：应保留窗口但鼠标穿透。
        CGWarpMouseCursorPosition(CGPoint(x: screen.frame.minX + 8, y: screen.frame.minY + 8))
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        let outsideIgnored = window.ignoresMouseEvents
        let survivedOutside = window.isVisible

        // 指针回到截图内：恢复接收鼠标，可继续拖拽/编辑。
        CGWarpMouseCursorPosition(CGPoint(x: rect.midX, y: rect.midY))
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        let insideInteractive = !window.ignoresMouseEvents
        let firstClickAccepted = canvas.acceptsFirstMouse(for: nil)
        let stillVisible = window.isVisible

        // 再移出：重新穿透，证明不是一次性状态。
        CGWarpMouseCursorPosition(CGPoint(x: screen.frame.minX + 8, y: screen.frame.minY + 8))
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        let outsideIgnoredAgain = window.ignoresMouseEvents

        let ok = visibleAfterShow && survivedOutside && outsideIgnored
            && insideInteractive && firstClickAccepted && stillVisible && outsideIgnoredAgain
        print("EDITOR PASSTHROUGH: \(ok ? "OK" : "FAIL") visible=\(visibleAfterShow) outsideIgnored=\(outsideIgnored) insideInteractive=\(insideInteractive) firstClick=\(firstClickAccepted) visible=\(stillVisible) outsideAgain=\(outsideIgnoredAgain)")
        controller.close()
        CGWarpMouseCursorPosition(originalMouse)
        exit(ok ? 0 : 1)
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
                var rotated = canvas.annotations
                rotated[1].rotation = -.pi / 7
                canvas.annotations = rotated
                canvas.tool = .text
                canvas.selectedIndex = 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    snapshot(window, to: "/tmp/snapkit-text-selection.png")
                    canvas.selectedIndex = nil
                    let hoverPoint = canvas.viewPoint(forImagePoint: CGPoint(x: 150, y: 150))
                    if let move = NSEvent.mouseEvent(
                        with: .mouseMoved,
                        location: hoverPoint,
                        modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber,
                        context: nil,
                        eventNumber: 0,
                        clickCount: 1,
                        pressure: 0
                    ) {
                        canvas.mouseMoved(with: move)
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        snapshot(window, to: "/tmp/snapkit-hover.png")
                        NSApp.terminate(nil)
                    }
                }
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
        view.isActiveScreen = true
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
