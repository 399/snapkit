import AppKit
import UniformTypeIdentifiers

@MainActor
final class EditorWindowController: NSWindowController, NSWindowDelegate, NSTextFieldDelegate {
    var onClose: (() -> Void)?

    private let image: CGImage
    private let canvas: AnnotationCanvasView

    private var annotations: [Annotation] = []
    private var undoStack: [[Annotation]] = []
    private var redoStack: [[Annotation]] = []

    private var toolButtons: [NSButton] = []
    private var colorButtons: [NSButton] = []
    private let palette: [NSColor] = [
        .systemRed, .systemOrange, .systemYellow, .systemGreen, .systemBlue, .white, .black
    ]
    private var selectedColorIndex = 0

    private var textField: NSTextField?
    private var textFieldPoint: CGPoint?
    private var isCommittingText = false

    init(image: CGImage) {
        self.image = image
        self.canvas = AnnotationCanvasView(image: image)

        let display = Self.displaySize(for: image)
        let contentSize = NSSize(
            width: max(820, display.width + 32),
            height: max(440, display.height + 32 + 52)
        )
        let window = EditorWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init(window: window)

        window.title = "SnapKit — 标注"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.minSize = NSSize(width: 780, height: 440)
        window.center()
        window.keyHandler = { [weak self] event in
            self?.handleKey(event) ?? false
        }

        buildUI(in: window)
        canvas.onAdd = { [weak self] annotation in self?.add(annotation) }
        canvas.onTextRequest = { [weak self] point in self?.beginText(at: point) }
        window.makeFirstResponder(canvas)
        updateToolButtons()
        updateColorButtons()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 界面

    private func buildUI(in window: NSWindow) {
        guard let content = window.contentView else { return }
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor(calibratedWhite: 0.14, alpha: 1).cgColor

        let toolbar = NSVisualEffectView()
        toolbar.material = .headerView
        toolbar.blendingMode = .withinWindow
        toolbar.state = .active
        toolbar.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 5
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false

        for (index, tool) in AnnotationTool.allCases.enumerated() {
            let button = iconButton(symbol: tool.symbolName, tooltip: tool.title, tag: index,
                                    action: #selector(selectTool(_:)))
            toolButtons.append(button)
            stack.addArrangedSubview(button)
        }

        stack.addArrangedSubview(separator())

        for (index, color) in palette.enumerated() {
            let button = colorButton(color: color, tag: index)
            colorButtons.append(button)
            stack.addArrangedSubview(button)
        }

        let slider = NSSlider(value: 4, minValue: 1, maxValue: 16, target: self, action: #selector(changeWidth(_:)))
        slider.controlSize = .small
        slider.toolTip = "线条粗细"
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.widthAnchor.constraint(equalToConstant: 84).isActive = true
        stack.addArrangedSubview(slider)

        stack.addArrangedSubview(separator())

        stack.addArrangedSubview(iconButton(symbol: "arrow.uturn.backward", tooltip: "撤销 ⌘Z",
                                           tag: 0, action: #selector(undoAction)))
        stack.addArrangedSubview(iconButton(symbol: "arrow.uturn.forward", tooltip: "重做 ⇧⌘Z",
                                           tag: 0, action: #selector(redoAction)))

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        stack.addArrangedSubview(spacer)

        let copyButton = NSButton(title: "复制", target: self, action: #selector(copyAndClose))
        copyButton.bezelStyle = .rounded
        copyButton.toolTip = "复制到剪贴板并关闭（回车）"
        stack.addArrangedSubview(copyButton)

        let saveButton = NSButton(title: "保存", target: self, action: #selector(saveAction))
        saveButton.bezelStyle = .rounded
        saveButton.toolTip = "保存为 PNG（⌘S）"
        stack.addArrangedSubview(saveButton)

        toolbar.addSubview(stack)
        content.addSubview(toolbar)
        content.addSubview(canvas)
        canvas.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: content.topAnchor),
            toolbar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            toolbar.heightAnchor.constraint(equalToConstant: 52),

            stack.leadingAnchor.constraint(equalTo: toolbar.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: toolbar.trailingAnchor),
            stack.topAnchor.constraint(equalTo: toolbar.topAnchor),
            stack.bottomAnchor.constraint(equalTo: toolbar.bottomAnchor),

            canvas.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
            canvas.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            canvas.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            canvas.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
    }

    private func iconButton(symbol: String, tooltip: String, tag: Int, action: Selector) -> NSButton {
        let button = NSButton()
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip)
        if button.image == nil { button.title = tooltip }
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.bezelStyle = .regularSquare
        button.target = self
        button.action = action
        button.tag = tag
        button.toolTip = tooltip
        button.wantsLayer = true
        button.layer?.cornerRadius = 6
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 30).isActive = true
        button.heightAnchor.constraint(equalToConstant: 30).isActive = true
        return button
    }

    private func colorButton(color: NSColor, tag: Int) -> NSButton {
        let button = NSButton()
        button.title = ""
        button.isBordered = false
        button.target = self
        button.action = #selector(selectColor(_:))
        button.tag = tag
        button.toolTip = "颜色"
        button.wantsLayer = true
        button.layer?.backgroundColor = color.cgColor
        button.layer?.cornerRadius = 9
        button.layer?.borderWidth = 2
        button.layer?.borderColor = NSColor.clear.cgColor
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 18).isActive = true
        button.heightAnchor.constraint(equalToConstant: 18).isActive = true
        return button
    }

    private func separator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        box.translatesAutoresizingMaskIntoConstraints = false
        box.widthAnchor.constraint(equalToConstant: 1).isActive = true
        box.heightAnchor.constraint(equalToConstant: 24).isActive = true
        return box
    }

    private static func displaySize(for image: CGImage) -> CGSize {
        let pixel = CGSize(width: image.width, height: image.height)
        var size = CGSize(width: pixel.width / 2, height: pixel.height / 2)
        let maxSize = CGSize(width: 1040, height: 700)
        let factor = min(1, maxSize.width / max(1, size.width), maxSize.height / max(1, size.height))
        size = CGSize(width: size.width * factor, height: size.height * factor)
        return CGSize(width: max(320, size.width), height: max(200, size.height))
    }

    // MARK: - 工具栏动作

    @objc private func selectTool(_ sender: NSButton) {
        let tools = AnnotationTool.allCases
        guard sender.tag >= 0, sender.tag < tools.count else { return }
        canvas.tool = tools[sender.tag]
        updateToolButtons()
        window?.makeFirstResponder(canvas)
    }

    @objc private func selectColor(_ sender: NSButton) {
        guard sender.tag >= 0, sender.tag < palette.count else { return }
        selectedColorIndex = sender.tag
        canvas.color = palette[sender.tag]
        updateColorButtons()
        window?.makeFirstResponder(canvas)
    }

    @objc private func changeWidth(_ sender: NSSlider) {
        canvas.lineWidth = CGFloat(sender.doubleValue)
    }

    private func updateToolButtons() {
        for (index, button) in toolButtons.enumerated() {
            let tool = AnnotationTool.allCases[index]
            let active = tool == canvas.tool
            button.contentTintColor = active ? .controlAccentColor : .labelColor
            button.layer?.backgroundColor = active
                ? NSColor.controlAccentColor.withAlphaComponent(0.16).cgColor
                : NSColor.clear.cgColor
        }
    }

    private func updateColorButtons() {
        for (index, button) in colorButtons.enumerated() {
            button.layer?.borderColor = index == selectedColorIndex
                ? NSColor.controlAccentColor.cgColor
                : NSColor.clear.cgColor
        }
    }

    // MARK: - 标注

    private func add(_ annotation: Annotation) {
        undoStack.append(annotations)
        if undoStack.count > 100 { undoStack.removeFirst() }
        redoStack.removeAll()
        annotations.append(annotation)
        canvas.annotations = annotations
    }

    @objc private func undoAction() {
        guard let previous = undoStack.popLast() else {
            NSSound.beep()
            return
        }
        redoStack.append(annotations)
        annotations = previous
        canvas.annotations = annotations
    }

    @objc private func redoAction() {
        guard let next = redoStack.popLast() else {
            NSSound.beep()
            return
        }
        let current = annotations
        annotations = next
        canvas.annotations = annotations
        undoStack.append(current)
    }

    private func beginText(at point: CGPoint) {
        finishTextEditing()

        let field = NSTextField()
        field.delegate = self
        field.font = .systemFont(ofSize: 15)
        field.placeholderString = "输入文字，回车确认"
        field.focusRingType = .none
        field.bezelStyle = .roundedBezel
        field.target = self
        field.action = #selector(textFieldSubmitted)

        let anchor = canvas.viewPoint(forImagePoint: point)
        var frame = CGRect(x: anchor.x, y: anchor.y - 13, width: 240, height: 26)
        frame.origin.x = min(max(8, frame.minX), canvas.bounds.width - frame.width - 8)
        frame.origin.y = min(max(8, frame.minY), canvas.bounds.height - frame.height - 8)
        field.frame = frame

        canvas.addSubview(field)
        textField = field
        textFieldPoint = point
        window?.makeFirstResponder(field)
    }

    @objc private func textFieldSubmitted() {
        finishTextEditing()
    }

    private func finishTextEditing() {
        guard !isCommittingText, let field = textField else { return }
        isCommittingText = true
        defer { isCommittingText = false }

        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let point = textFieldPoint
        field.removeFromSuperview()
        textField = nil
        textFieldPoint = nil

        if !text.isEmpty, let point {
            var annotation = Annotation(tool: .text, start: point, end: point)
            annotation.text = text
            annotation.color = canvas.color
            annotation.fontSize = max(20, canvas.imageSize.height * 0.024)
            add(annotation)
        }
        window?.makeFirstResponder(canvas)
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        finishTextEditing()
    }

    // MARK: - 输出

    private func renderedImage() -> CGImage? {
        ImageExporter.render(image: image, annotations: annotations)
    }

    @objc private func copyAndClose() {
        finishTextEditing()
        guard let final = renderedImage() else {
            NSSound.beep()
            return
        }
        ImageExporter.copyToPasteboard(final)
        close()
    }

    @objc private func saveAction() {
        finishTextEditing()
        guard let final = renderedImage() else {
            NSSound.beep()
            return
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = ImageExporter.defaultFileName()
        panel.canCreateDirectories = true
        if let directory = Prefs.saveDirectory {
            panel.directoryURL = directory
        }

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            try ImageExporter.savePNG(final, to: url)
            Prefs.saveDirectory = url.deletingLastPathComponent()
            close()
        } catch {
            let alert = NSAlert()
            alert.messageText = "保存失败"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    // MARK: - 键盘

    private func handleKey(_ event: NSEvent) -> Bool {
        if event.keyCode == 53 {
            close()
            return true
        }

        // 正在输入文字时，把按键留给文本编辑器。
        if let responder = window?.firstResponder, responder is NSTextView {
            return false
        }

        if event.keyCode == 36 || event.keyCode == 76 {
            copyAndClose()
            return true
        }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags.contains(.command) else { return false }

        switch event.charactersIgnoringModifiers?.lowercased() {
        case "c":
            copyAndClose()
            return true
        case "s":
            saveAction()
            return true
        case "z":
            if flags.contains(.shift) { redoAction() } else { undoAction() }
            return true
        default:
            return false
        }
    }

    override func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
        onClose = nil
    }
}
