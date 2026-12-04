import AppKit
import Carbon.HIToolbox

/// 一个全局快捷键：Carbon 虚拟键码 + 修饰键 + 展示字符串。
struct KeyCombo: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32
    var display: String

    var isValid: Bool { modifiers != 0 && !display.isEmpty }

    /// 从录制到的按键事件生成。
    static func from(event: NSEvent) -> KeyCombo? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var carbon: UInt32 = 0
        if flags.contains(.control) { carbon |= UInt32(controlKey) }
        if flags.contains(.option) { carbon |= UInt32(optionKey) }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey) }
        if flags.contains(.command) { carbon |= UInt32(cmdKey) }
        // 全局热键必须带 ⌃ 或 ⌥，避免误占 ⌘C / ⌘V / ⌘Q 这类应用内快捷键。
        guard carbon & UInt32(controlKey | optionKey) != 0 else { return nil }

        let keyCode = UInt32(event.keyCode)
        guard let keyName = keyName(for: keyCode, event: event) else { return nil }

        var symbols = ""
        if flags.contains(.control) { symbols += "⌃" }
        if flags.contains(.option) { symbols += "⌥" }
        if flags.contains(.shift) { symbols += "⇧" }
        if flags.contains(.command) { symbols += "⌘" }

        return KeyCombo(keyCode: keyCode, modifiers: carbon, display: symbols + keyName)
    }

    private static func keyName(for keyCode: UInt32, event: NSEvent) -> String? {
        switch keyCode {
        case 36: return "↩"
        case 48: return "⇥"
        case 49: return "Space"
        case 51: return "⌫"
        case 53: return "⎋"
        case 117: return "⌦"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        case 115: return "Home"
        case 119: return "End"
        case 116: return "PgUp"
        case 121: return "PgDn"
        case 122: return "F1"
        case 120: return "F2"
        case 99: return "F3"
        case 118: return "F4"
        case 96: return "F5"
        case 97: return "F6"
        case 98: return "F7"
        case 100: return "F8"
        case 101: return "F9"
        case 109: return "F10"
        case 103: return "F11"
        case 111: return "F12"
        default: break
        }

        if keyCode == 53 { return "⎋" }
        let chars = (event.charactersIgnoringModifiers ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !chars.isEmpty else { return nil }
        return chars.uppercased()
    }
}
