import AppKit

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    var onHotKeysChanged: (() -> Void)?
    var onRecordingChanged: ((Bool) -> Void)?
    var onInputPermissionAvailable: (() -> Void)?
    var onFastCaptureChanged: (() -> Void)?
    var onClose: (() -> Void)?

    private let regionRecorder = HotKeyRecorderView(combo: Prefs.regionHotKey)
    private let windowRecorder = HotKeyRecorderView(combo: Prefs.windowHotKey)
    private let fullscreenRecorder = HotKeyRecorderView(combo: Prefs.fullscreenHotKey)
    private let ocrRecorder = HotKeyRecorderView(combo: Prefs.ocrHotKey)
    private let pinRecorder = HotKeyRecorderView(combo: Prefs.pinHotKey)
    private let pathLabel = NSTextField(labelWithString: "")
    private let permissionLabel = NSTextField(labelWithString: "")
    private let permissionButton = NSButton(title: "打开系统设置", target: nil, action: nil)
    private let dockCheckbox = NSButton(checkboxWithTitle: "在 Dock 中显示图标", target: nil, action: nil)
    private let fastCaptureCheckbox = NSButton(checkboxWithTitle: "快速截图：直接复制到剪贴板", target: nil, action: nil)
    private let cancelOnSwitchCheckbox = NSButton(checkboxWithTitle: "切换到其他应用时取消当前选区", target: nil, action: nil)
    private let regionStatus = NSTextField(labelWithString: "")
    private let windowStatus = NSTextField(labelWithString: "")
    private let fullscreenStatus = NSTextField(labelWithString: "")
    private let ocrStatus = NSTextField(labelWithString: "")
    private let pinStatus = NSTextField(labelWithString: "")
    private let conflictHint = NSTextField(labelWithString: "")
    private let inputPermissionLabel = NSTextField(labelWithString: "")
    private let inputPermissionButton = NSButton(title: "授权…", target: nil, action: nil)
    private var states: [HotKeySlot: HotKeyState] = [:]

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 800),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        super.init(window: window)
        window.title = "SnapKit 设置"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        buildUI(in: window)
        wireActions()
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        refresh()
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - 界面

    private func buildUI(in window: NSWindow) {
        guard let content = window.contentView else { return }

        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 10
        root.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 20, right: 24)
        root.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(root)

        root.addArrangedSubview(sectionTitle("全局快捷键"))
        root.addArrangedSubview(row("区域截图", recorderRow(regionRecorder, regionStatus)))
        root.addArrangedSubview(row("窗口截图", recorderRow(windowRecorder, windowStatus)))
        root.addArrangedSubview(row("全屏截图", recorderRow(fullscreenRecorder, fullscreenStatus)))
        root.addArrangedSubview(row("文字识别", recorderRow(ocrRecorder, ocrStatus)))
        root.addArrangedSubview(row("钉图", recorderRow(pinRecorder, pinStatus)))

        conflictHint.font = .systemFont(ofSize: 11, weight: .medium)
        conflictHint.textColor = .systemOrange
        conflictHint.isHidden = true
        root.addArrangedSubview(conflictHint)

        let hint = NSTextField(labelWithString: "点击按键框重录，可自由组合修饰键，也可用单键；按下无 SnapKit 遮罩说明被其他软件占用。")
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        root.addArrangedSubview(hint)

        root.addArrangedSubview(separator())

        root.addArrangedSubview(sectionTitle("快捷键冲突检测"))

        inputPermissionLabel.font = .systemFont(ofSize: 12)
        inputPermissionButton.bezelStyle = .rounded
        inputPermissionButton.controlSize = .small
        inputPermissionButton.target = self
        inputPermissionButton.action = #selector(requestInputPermission)

        let inputRow = NSStackView(views: [inputPermissionLabel, inputPermissionButton])
        inputRow.orientation = .horizontal
        inputRow.alignment = .centerY
        inputRow.spacing = 10
        root.addArrangedSubview(row("输入监控", inputRow))

        let inputHint = NSTextField(labelWithString: "授权后按下快捷键，若本应用没收到会标记“按下无响应”；授权后可能需要重启应用。")
        inputHint.font = .systemFont(ofSize: 11)
        inputHint.textColor = .secondaryLabelColor
        root.addArrangedSubview(inputHint)

        root.addArrangedSubview(separator())

        root.addArrangedSubview(sectionTitle("输出"))

        pathLabel.font = .systemFont(ofSize: 12)
        pathLabel.textColor = .secondaryLabelColor
        pathLabel.lineBreakMode = .byTruncatingMiddle
        pathLabel.widthAnchor.constraint(equalToConstant: 250).isActive = true

        let chooseButton = NSButton(title: "选择…", target: self, action: #selector(chooseDirectory))
        chooseButton.bezelStyle = .rounded
        chooseButton.controlSize = .small

        let pathRow = NSStackView(views: [pathLabel, chooseButton])
        pathRow.orientation = .horizontal
        pathRow.alignment = .centerY
        pathRow.spacing = 8
        root.addArrangedSubview(row("保存位置", pathRow))

        let copyHint = NSTextField(labelWithString: "编辑器里按回车或 ⌘C 复制到剪贴板，⌘S 另存为 PNG。")
        copyHint.font = .systemFont(ofSize: 11)
        copyHint.textColor = .secondaryLabelColor
        root.addArrangedSubview(copyHint)

        root.addArrangedSubview(separator())

        root.addArrangedSubview(sectionTitle("行为"))
        fastCaptureCheckbox.font = .systemFont(ofSize: 12)
        fastCaptureCheckbox.target = self
        fastCaptureCheckbox.action = #selector(toggleFastCapture)
        root.addArrangedSubview(fastCaptureCheckbox)

        let fastCaptureHint = NSTextField(labelWithString: "开启后截图不再停在桌面浮层，选区/窗口/全屏完成后直接复制到剪贴板。")
        fastCaptureHint.font = .systemFont(ofSize: 11)
        fastCaptureHint.textColor = .secondaryLabelColor
        root.addArrangedSubview(fastCaptureHint)

        cancelOnSwitchCheckbox.font = .systemFont(ofSize: 12)
        cancelOnSwitchCheckbox.target = self
        cancelOnSwitchCheckbox.action = #selector(toggleCancelOnSwitch)
        root.addArrangedSubview(cancelOnSwitchCheckbox)

        let cancelHint = NSTextField(labelWithString: "切换应用只取消未完成的选区；已完成的浮层/贴图会保留，按 Esc 关闭。")
        cancelHint.font = .systemFont(ofSize: 11)
        cancelHint.textColor = .secondaryLabelColor
        root.addArrangedSubview(cancelHint)

        root.addArrangedSubview(separator())

        root.addArrangedSubview(sectionTitle("权限"))

        permissionLabel.font = .systemFont(ofSize: 12)
        permissionButton.bezelStyle = .rounded
        permissionButton.controlSize = .small
        permissionButton.target = self
        permissionButton.action = #selector(openPermissionSettings)

        let permissionRow = NSStackView(views: [permissionLabel, permissionButton])
        permissionRow.orientation = .horizontal
        permissionRow.alignment = .centerY
        permissionRow.spacing = 10
        root.addArrangedSubview(row("屏幕录制", permissionRow))

        root.addArrangedSubview(separator())

        root.addArrangedSubview(sectionTitle("开发"))
        dockCheckbox.font = .systemFont(ofSize: 12)
        dockCheckbox.target = self
        dockCheckbox.action = #selector(toggleDockIcon)
        root.addArrangedSubview(dockCheckbox)

        let dockHint = NSTextField(labelWithString: "关闭后只在菜单栏显示。")
        dockHint.font = .systemFont(ofSize: 11)
        dockHint.textColor = .secondaryLabelColor
        root.addArrangedSubview(dockHint)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .vertical)
        root.addArrangedSubview(spacer)

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2.0"
        let footer = NSTextField(labelWithString: "SnapKit \(version) · 原生 Swift + ScreenCaptureKit · 无遥测")
        footer.font = .systemFont(ofSize: 11)
        footer.textColor = .tertiaryLabelColor
        root.addArrangedSubview(footer)

        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: content.topAnchor),
            root.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            root.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
    }

    private func wireActions() {
        regionRecorder.onChange = { [weak self] combo in
            Prefs.regionHotKey = combo
            self?.onHotKeysChanged?()
        }
        windowRecorder.onChange = { [weak self] combo in
            Prefs.windowHotKey = combo
            self?.onHotKeysChanged?()
        }
        fullscreenRecorder.onChange = { [weak self] combo in
            Prefs.fullscreenHotKey = combo
            self?.onHotKeysChanged?()
        }
        ocrRecorder.onChange = { [weak self] combo in
            Prefs.ocrHotKey = combo
            self?.onHotKeysChanged?()
        }
        pinRecorder.onChange = { [weak self] combo in
            Prefs.pinHotKey = combo
            self?.onHotKeysChanged?()
        }

        for recorder in [regionRecorder, windowRecorder, fullscreenRecorder, ocrRecorder, pinRecorder] {
            recorder.onRecordingChanged = { [weak self] recording in
                self?.onRecordingChanged?(recording)
            }
        }

        regionRecorder.validate = { [weak self] combo in
            self?.validate(combo, for: .region)
        }
        windowRecorder.validate = { [weak self] combo in
            self?.validate(combo, for: .window)
        }
        fullscreenRecorder.validate = { [weak self] combo in
            self?.validate(combo, for: .fullscreen)
        }
        ocrRecorder.validate = { [weak self] combo in
            self?.validate(combo, for: .ocr)
        }
        pinRecorder.validate = { [weak self] combo in
            self?.validate(combo, for: .pin)
        }
    }

    func updateHotKeyStates(_ map: [HotKeySlot: HotKeyState]) {
        states = map
        refreshHotKeyStatus()
    }

    private func validate(_ combo: KeyCombo, for slot: HotKeySlot) -> String? {
        let others: [KeyCombo]
        switch slot {
        case .region:
            others = [Prefs.windowHotKey, Prefs.fullscreenHotKey, Prefs.ocrHotKey, Prefs.pinHotKey]
        case .window:
            others = [Prefs.regionHotKey, Prefs.fullscreenHotKey, Prefs.ocrHotKey, Prefs.pinHotKey]
        case .fullscreen:
            others = [Prefs.regionHotKey, Prefs.windowHotKey, Prefs.ocrHotKey, Prefs.pinHotKey]
        case .ocr:
            others = [Prefs.regionHotKey, Prefs.windowHotKey, Prefs.fullscreenHotKey, Prefs.pinHotKey]
        case .pin:
            others = [Prefs.regionHotKey, Prefs.windowHotKey, Prefs.fullscreenHotKey, Prefs.ocrHotKey]
        }
        if others.contains(combo) { return "与另一项重复" }
        if SystemHotKeys.isTaken(combo) { return "系统快捷键占用" }
        return HotKeyCenter.shared.canRegister(combo) ? nil : "无法注册"
    }

    private func recorderRow(_ recorder: NSView, _ status: NSTextField) -> NSStackView {
        status.font = .systemFont(ofSize: 11, weight: .medium)
        status.setContentHuggingPriority(.required, for: .horizontal)
        status.toolTip = "macOS 不提供第三方热键查询；按下没有 SnapKit 遮罩即为被占用"
        let stack = NSStackView(views: [recorder, status])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 10
        return stack
    }

    private func refresh() {
        regionRecorder.combo = Prefs.regionHotKey
        windowRecorder.combo = Prefs.windowHotKey
        fullscreenRecorder.combo = Prefs.fullscreenHotKey
        ocrRecorder.combo = Prefs.ocrHotKey
        pinRecorder.combo = Prefs.pinHotKey

        pathLabel.stringValue = Prefs.saveDirectory?.path ?? "每次询问"
        permissionLabel.stringValue = ScreenPermission.isGranted ? "已授权" : "未授权"
        permissionLabel.textColor = ScreenPermission.isGranted ? .systemGreen : .systemOrange
        dockCheckbox.state = Prefs.showDockIcon ? .on : .off
        fastCaptureCheckbox.state = Prefs.fastCapture ? .on : .off
        cancelOnSwitchCheckbox.state = Prefs.cancelOnAppSwitch ? .on : .off

        let inputGranted = InputPermission.isGranted
        inputPermissionLabel.stringValue = inputGranted ? "已授权" : "未授权"
        inputPermissionLabel.textColor = inputGranted ? .systemGreen : .systemOrange
        inputPermissionButton.title = inputGranted ? "打开设置" : "授权…"
        if inputGranted {
            onInputPermissionAvailable?()
        }

        refreshHotKeyStatus()
    }

    private func refreshHotKeyStatus() {
        applyStatus(regionStatus, states[.region])
        applyStatus(windowStatus, states[.window])
        applyStatus(fullscreenStatus, states[.fullscreen])
        applyStatus(ocrStatus, states[.ocr])
        applyStatus(pinStatus, states[.pin])

        let hasConflict = states.values.contains { $0 != .registered }
        conflictHint.stringValue = hasConflict ? "有快捷键注册失败、与系统冲突，或按下无响应，请检查。" : ""
        conflictHint.isHidden = !hasConflict
    }

    private func applyStatus(_ label: NSTextField, _ state: HotKeyState?) {
        switch state {
        case .some(.registered):
            label.stringValue = "已注册"
            label.textColor = .systemGreen
        case .some(.systemConflict):
            label.stringValue = "系统占用"
            label.textColor = .systemOrange
        case .some(.failed):
            label.stringValue = "注册失败"
            label.textColor = .systemOrange
        case .some(.noResponse):
            label.stringValue = "按下无响应"
            label.textColor = .systemOrange
        case .none:
            label.stringValue = "未检查"
            label.textColor = .tertiaryLabelColor
        }
    }

    private func sectionTitle(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 12, weight: .semibold)
        label.textColor = .labelColor
        return label
    }

    private func row(_ title: String, _ content: NSView) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 12)
        label.textColor = .secondaryLabelColor
        label.alignment = .right
        label.translatesAutoresizingMaskIntoConstraints = false
        label.widthAnchor.constraint(equalToConstant: 76).isActive = true

        let stack = NSStackView(views: [label, content])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 12
        return stack
    }

    private func separator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        box.translatesAutoresizingMaskIntoConstraints = false
        box.widthAnchor.constraint(equalToConstant: 460).isActive = true
        return box
    }

    // MARK: - 动作

    @objc private func chooseDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "选择"
        if let current = Prefs.saveDirectory {
            panel.directoryURL = current
        }
        if panel.runModal() == .OK, let url = panel.url {
            Prefs.saveDirectory = url
            refresh()
        }
    }

    @objc private func requestInputPermission() {
        if InputPermission.isGranted {
            InputPermission.openSystemSettings()
            return
        }

        _ = InputPermission.request()
        refresh()

        if !InputPermission.isGranted {
            let alert = NSAlert()
            alert.messageText = "需要“输入监控”权限"
            alert.informativeText = "在“系统设置 → 隐私与安全性 → 输入监控”中勾选 SnapKit，然后重启应用。授权后，按下快捷键时就能判断本应用是否真的收到。"
            alert.addButton(withTitle: "打开系统设置")
            alert.addButton(withTitle: "取消")
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn {
                InputPermission.openSystemSettings()
            }
        }
    }

    @objc private func toggleDockIcon(_ sender: NSButton) {
        let show = sender.state == .on
        Prefs.showDockIcon = show
        NSApp.setActivationPolicy(show ? .regular : .accessory)
    }

    @objc private func toggleFastCapture() {
        Prefs.fastCapture = fastCaptureCheckbox.state == .on
        onFastCaptureChanged?()
    }

    @objc private func toggleCancelOnSwitch() {
        Prefs.cancelOnAppSwitch = cancelOnSwitchCheckbox.state == .on
    }

    /// 菜单栏切换后同步设置窗口里的勾选状态。
    func updateFastCapture(_ enabled: Bool) {
        fastCaptureCheckbox.state = enabled ? .on : .off
    }

    @objc private func openPermissionSettings() {
        if ScreenPermission.isGranted {
            refresh()
        } else {
            ScreenPermission.openSystemSettings()
        }
    }

    func windowWillClose(_ notification: Notification) {
        regionRecorder.cancelRecording()
        windowRecorder.cancelRecording()
        fullscreenRecorder.cancelRecording()
        ocrRecorder.cancelRecording()
        pinRecorder.cancelRecording()
        onClose?()
        onClose = nil
    }
}
