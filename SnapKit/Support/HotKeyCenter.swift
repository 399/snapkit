import AppKit
import Carbon.HIToolbox

/// 五个可配置的全局热键槽位。
enum HotKeySlot: CaseIterable {
    case region
    case window
    case fullscreen
    case ocr
    case pin
}

/// 某个快捷键槽位的真实状态。
enum HotKeyState {
    /// 本应用注册成功，且没有命中 macOS 自带快捷键。
    case registered
    /// 本应用注册成功，但与系统符号快捷键相同，按下时系统可能优先。
    case systemConflict
    /// Carbon 注册失败。
    case failed
    /// 全局监听看到按键，但本应用没有收到 Carbon 事件：多半被其他软件占用。
    case noResponse
}

/// Carbon 全局热键。优点：不需要“辅助功能”权限，系统级注册，冲突时能立刻知道。
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    private struct Registration {
        let ref: EventHotKeyRef
        let handler: () -> Void
    }

    private var registrations: [UInt32: Registration] = [:]
    private var combos: [UInt32: KeyCombo] = [:]
    private var eventHandler: EventHandlerRef?
    private var nextID: UInt32 = 1
    private let signature: OSType = 0x534E4150 // 'SNAP'

    private init() {
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr else { return status }
                let center = Unmanaged<HotKeyCenter>.fromOpaque(userData).takeUnretainedValue()
                center.dispatch(id: hotKeyID.id)
                return noErr
            },
            1,
            &spec,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandler
        )
    }

    /// 注册成功返回 token，失败（多为快捷键被占用）返回 nil。
    @discardableResult
    func register(_ combo: KeyCombo, handler: @escaping () -> Void) -> UInt32? {
        guard combo.isValid else { return nil }
        // 同一个组合只注册一次，避免自己和自己冲突。
        guard !isRegistered(combo) else { return nil }
        let id = nextID
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: signature, id: id)
        let status = RegisterEventHotKey(
            combo.keyCode,
            combo.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        guard status == noErr, let ref else { return nil }
        nextID += 1
        registrations[id] = Registration(ref: ref, handler: handler)
        combos[id] = combo
        return id
    }

    func unregister(_ token: UInt32) {
        guard let reg = registrations.removeValue(forKey: token) else { return }
        combos.removeValue(forKey: token)
        UnregisterEventHotKey(reg.ref)
    }

    func unregisterAll() {
        for (_, reg) in registrations { UnregisterEventHotKey(reg.ref) }
        registrations.removeAll()
        combos.removeAll()
    }

    /// 这个组合当前是否由本应用注册。
    func isRegistered(_ combo: KeyCombo) -> Bool {
        combos.values.contains(combo)
    }

    /// 试探组合是否可用：被其他应用占用时 RegisterEventHotKey 会失败。
    /// 先注册再立刻注销，不会长期占用。
    func canRegister(_ combo: KeyCombo) -> Bool {
        guard combo.isValid else { return false }
        if isRegistered(combo) { return true }
        guard let token = register(combo, handler: {}) else { return false }
        unregister(token)
        return true
    }

    private func dispatch(id: UInt32) {
        guard let handler = registrations[id]?.handler else { return }
        DispatchQueue.main.async { handler() }
    }
}
