import AppKit
import Carbon.HIToolbox

/// 快捷键自检：真实注册一遍五个全局热键，确认 Carbon 注册没有被占用。
@MainActor
enum HotKeyTest {
    static var isEnabled: Bool { CommandLine.arguments.contains("--hotkey-test") }

    private static let logURL = URL(fileURLWithPath: "/tmp/snapkit-hotkey-test.txt")

    static func run() {
        try? FileManager.default.removeItem(at: logURL)

        let region = HotKeyCenter.shared.register(Prefs.regionHotKey) { }
        let window = HotKeyCenter.shared.register(Prefs.windowHotKey) { }
        let fullscreen = HotKeyCenter.shared.register(Prefs.fullscreenHotKey) { }
        let ocr = HotKeyCenter.shared.register(Prefs.ocrHotKey) { }
        let pin = HotKeyCenter.shared.register(Prefs.pinHotKey) { }

        log("region \(Prefs.regionHotKey.display) -> \(region != nil ? "OK" : "FAIL") systemTaken=\(SystemHotKeys.isTaken(Prefs.regionHotKey))")
        log("window \(Prefs.windowHotKey.display) -> \(window != nil ? "OK" : "FAIL") systemTaken=\(SystemHotKeys.isTaken(Prefs.windowHotKey))")
        log("fullscreen \(Prefs.fullscreenHotKey.display) -> \(fullscreen != nil ? "OK" : "FAIL") systemTaken=\(SystemHotKeys.isTaken(Prefs.fullscreenHotKey))")
        log("ocr \(Prefs.ocrHotKey.display) -> \(ocr != nil ? "OK" : "FAIL") systemTaken=\(SystemHotKeys.isTaken(Prefs.ocrHotKey))")
        log("pin \(Prefs.pinHotKey.display) -> \(pin != nil ? "OK" : "FAIL") systemTaken=\(SystemHotKeys.isTaken(Prefs.pinHotKey))")

        let bareF9 = syntheticKey(101, flags: [])
        let shiftF9 = syntheticKey(101, flags: [.shift])
        let policyOK = bareF9?.isValid == true && bareF9?.modifiers == 0
            && shiftF9?.isValid == true && shiftF9?.modifiers == UInt32(shiftKey)
        log("policy bare F9=\(bareF9?.display ?? "nil") valid=\(bareF9?.isValid == true) " +
            "shift F9=\(shiftF9?.display ?? "nil") valid=\(shiftF9?.isValid == true)")

        let allOK = region != nil && window != nil && fullscreen != nil && ocr != nil && pin != nil && policyOK
        log("RESULT: \(allOK ? "OK" : "FAIL")")
        exit(allOK ? 0 : 1)
    }

    private static func syntheticKey(_ keyCode: UInt16, flags: NSEvent.ModifierFlags) -> KeyCombo? {
        guard let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: flags,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "",
            charactersIgnoringModifiers: "",
            isARepeat: false,
            keyCode: keyCode
        ) else { return nil }
        return KeyCombo.from(event: event)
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
