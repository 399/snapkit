import Carbon.HIToolbox
import Foundation

/// 查询 macOS 自带的符号快捷键（调度中心、聚焦、输入法等）。
/// 第三方应用的全局热键没有公开查询接口，只能由用户按一下确认。
enum SystemHotKeys {
    static func isTaken(_ combo: KeyCombo) -> Bool {
        var ref: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&ref) == noErr,
              let array = ref?.takeRetainedValue() as? [[String: Any]] else {
            return false
        }

        return array.contains { entry in
            guard let code = entry["kHISymbolicHotKeyCode"] as? Int,
                  let modifiers = entry["kHISymbolicHotKeyModifiers"] as? Int,
                  (entry["kHISymbolicHotKeyEnabled"] as? Int ?? 0) != 0 else {
                return false
            }
            return UInt32(code) == combo.keyCode && UInt32(modifiers) == combo.modifiers
        }
    }
}
