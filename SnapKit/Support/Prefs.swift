import AppKit
import Carbon.HIToolbox

/// 轻量偏好设置。全部落在 UserDefaults，不引入第三方依赖。
enum Prefs {
    private static let defaults = UserDefaults.standard

    private enum Key {
        static let region = "hotkey.region"
        static let window = "hotkey.window"
        static let fullscreen = "hotkey.fullscreen"
        static let ocr = "hotkey.ocr"
        static let pin = "hotkey.pin"
        static let copyAfterCapture = "behavior.copyAfterCapture"
        static let fastCapture = "behavior.fastCapture"
        static let saveDirectory = "behavior.saveDirectory"
        static let didOnboard = "app.didOnboard"
        static let showDockIcon = "app.showDockIcon"
        static let cancelOnAppSwitch = "behavior.cancelOnAppSwitch"
    }

    static let defaultRegion = KeyCombo(
        keyCode: 0, // A
        modifiers: UInt32(controlKey | optionKey),
        display: "⌃⌥A"
    )

    static let defaultWindow = KeyCombo(
        keyCode: 13, // W
        modifiers: UInt32(controlKey | optionKey),
        display: "⌃⌥W"
    )

    static let defaultFullscreen = KeyCombo(
        keyCode: 3, // F
        modifiers: UInt32(controlKey | optionKey),
        display: "⌃⌥F"
    )

    static let defaultOCR = KeyCombo(
        keyCode: 31, // O
        modifiers: UInt32(controlKey | optionKey),
        display: "⌃⌥O"
    )

    static let defaultPin = KeyCombo(
        keyCode: 35, // P
        modifiers: UInt32(controlKey | optionKey),
        display: "⌃⌥P"
    )

    static var regionHotKey: KeyCombo {
        get { decode(Key.region) ?? defaultRegion }
        set { encode(newValue, Key.region) }
    }

    static var windowHotKey: KeyCombo {
        get { decode(Key.window) ?? defaultWindow }
        set { encode(newValue, Key.window) }
    }

    static var fullscreenHotKey: KeyCombo {
        get { decode(Key.fullscreen) ?? defaultFullscreen }
        set { encode(newValue, Key.fullscreen) }
    }

    static var ocrHotKey: KeyCombo {
        get { decode(Key.ocr) ?? defaultOCR }
        set { encode(newValue, Key.ocr) }
    }

    static var pinHotKey: KeyCombo {
        get { decode(Key.pin) ?? defaultPin }
        set { encode(newValue, Key.pin) }
    }

    static var copyAfterCapture: Bool {
        get { defaults.object(forKey: Key.copyAfterCapture) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.copyAfterCapture) }
    }

    /// 快速截图：跳过桌面编辑浮层，截图完成后直接写入剪贴板。
    static var fastCapture: Bool {
        get { defaults.object(forKey: Key.fastCapture) as? Bool ?? false }
        set { defaults.set(newValue, forKey: Key.fastCapture) }
    }

    static var saveDirectory: URL? {
        get {
            guard let path = defaults.string(forKey: Key.saveDirectory), !path.isEmpty else { return nil }
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        set { defaults.set(newValue?.path, forKey: Key.saveDirectory) }
    }

    /// 其他应用被激活时，自动取消尚未完成的选区；不影响已完成的编辑浮层/贴图。
    static var cancelOnAppSwitch: Bool {
        get { defaults.object(forKey: Key.cancelOnAppSwitch) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.cancelOnAppSwitch) }
    }

    /// 开发期默认在 Dock 显示图标；日常可关掉，只留菜单栏。
    static var showDockIcon: Bool {
        get { defaults.object(forKey: Key.showDockIcon) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.showDockIcon) }
    }

    static var didOnboard: Bool {
        get { defaults.bool(forKey: Key.didOnboard) }
        set { defaults.set(newValue, forKey: Key.didOnboard) }
    }

    private static func decode(_ key: String) -> KeyCombo? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(KeyCombo.self, from: data)
    }

    private static func encode(_ combo: KeyCombo, _ key: String) {
        guard let data = try? JSONEncoder().encode(combo) else { return }
        defaults.set(data, forKey: key)
    }
}
