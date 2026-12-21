import AppKit
import Carbon
import Foundation

struct HotKeyConfig: Equatable {
    var keyCode: UInt32
    var modifiers: UInt32

    static let defaultConfig = HotKeyConfig(keyCode: UInt32(kVK_ANSI_T), modifiers: UInt32(optionKey))

    private static let keyCodeKey = "TimestampBar.HotKey.KeyCode"
    private static let modifiersKey = "TimestampBar.HotKey.Modifiers"

    static func load() -> HotKeyConfig {
        let d = UserDefaults.standard
        guard d.object(forKey: keyCodeKey) != nil, d.object(forKey: modifiersKey) != nil else { return .defaultConfig }
        let code = UInt32(d.integer(forKey: keyCodeKey))
        let mods = UInt32(d.integer(forKey: modifiersKey))
        return isValid(keyCode: code, modifiers: mods) ? HotKeyConfig(keyCode: code, modifiers: mods) : .defaultConfig
    }

    func save() {
        UserDefaults.standard.set(Int(keyCode), forKey: Self.keyCodeKey)
        UserDefaults.standard.set(Int(modifiers), forKey: Self.modifiersKey)
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.command) { result |= UInt32(cmdKey) }
        if flags.contains(.option) { result |= UInt32(optionKey) }
        if flags.contains(.control) { result |= UInt32(controlKey) }
        if flags.contains(.shift) { result |= UInt32(shiftKey) }
        return result
    }

    static func isValid(keyCode: UInt32, modifiers: UInt32) -> Bool {
        guard (modifiers & UInt32(cmdKey | optionKey | controlKey)) != 0 else { return false }
        let disallowed: Set<UInt32> = [
            UInt32(kVK_Command), UInt32(kVK_RightCommand), UInt32(kVK_Shift), UInt32(kVK_RightShift),
            UInt32(kVK_Option), UInt32(kVK_RightOption), UInt32(kVK_Control), UInt32(kVK_RightControl),
            UInt32(kVK_CapsLock), UInt32(kVK_Function), UInt32(kVK_Escape)
        ]
        return !disallowed.contains(keyCode)
    }

    var displayString: String {
        var s = ""
        if (modifiers & UInt32(controlKey)) != 0 { s += "⌃" }
        if (modifiers & UInt32(optionKey)) != 0 { s += "⌥" }
        if (modifiers & UInt32(shiftKey)) != 0 { s += "⇧" }
        if (modifiers & UInt32(cmdKey)) != 0 { s += "⌘" }
        return s + (Self.keyNames[keyCode] ?? "Key(\(keyCode))")
    }

    var menuKeyEquivalent: String {
        if let special = Self.specialMenuKeys[keyCode] { return special }
        guard let name = Self.keyNames[keyCode], name.count == 1 else { return "" }
        return name.lowercased()
    }

    var menuModifierMask: NSEvent.ModifierFlags {
        var f: NSEvent.ModifierFlags = []
        if (modifiers & UInt32(controlKey)) != 0 { f.insert(.control) }
        if (modifiers & UInt32(optionKey)) != 0 { f.insert(.option) }
        if (modifiers & UInt32(shiftKey)) != 0 { f.insert(.shift) }
        if (modifiers & UInt32(cmdKey)) != 0 { f.insert(.command) }
        return f
    }

    private static let keyNames: [UInt32: String] = [
        UInt32(kVK_ANSI_A): "A", UInt32(kVK_ANSI_B): "B", UInt32(kVK_ANSI_C): "C", UInt32(kVK_ANSI_D): "D",
        UInt32(kVK_ANSI_E): "E", UInt32(kVK_ANSI_F): "F", UInt32(kVK_ANSI_G): "G", UInt32(kVK_ANSI_H): "H",
        UInt32(kVK_ANSI_I): "I", UInt32(kVK_ANSI_J): "J", UInt32(kVK_ANSI_K): "K", UInt32(kVK_ANSI_L): "L",
        UInt32(kVK_ANSI_M): "M", UInt32(kVK_ANSI_N): "N", UInt32(kVK_ANSI_O): "O", UInt32(kVK_ANSI_P): "P",
        UInt32(kVK_ANSI_Q): "Q", UInt32(kVK_ANSI_R): "R", UInt32(kVK_ANSI_S): "S", UInt32(kVK_ANSI_T): "T",
        UInt32(kVK_ANSI_U): "U", UInt32(kVK_ANSI_V): "V", UInt32(kVK_ANSI_W): "W", UInt32(kVK_ANSI_X): "X",
        UInt32(kVK_ANSI_Y): "Y", UInt32(kVK_ANSI_Z): "Z",
        UInt32(kVK_ANSI_0): "0", UInt32(kVK_ANSI_1): "1", UInt32(kVK_ANSI_2): "2", UInt32(kVK_ANSI_3): "3",
        UInt32(kVK_ANSI_4): "4", UInt32(kVK_ANSI_5): "5", UInt32(kVK_ANSI_6): "6", UInt32(kVK_ANSI_7): "7",
        UInt32(kVK_ANSI_8): "8", UInt32(kVK_ANSI_9): "9",
        UInt32(kVK_ANSI_Minus): "-", UInt32(kVK_ANSI_Equal): "=", UInt32(kVK_ANSI_LeftBracket): "[",
        UInt32(kVK_ANSI_RightBracket): "]", UInt32(kVK_ANSI_Backslash): "\\", UInt32(kVK_ANSI_Semicolon): ";",
        UInt32(kVK_ANSI_Quote): "'", UInt32(kVK_ANSI_Comma): ",", UInt32(kVK_ANSI_Period): ".",
        UInt32(kVK_ANSI_Slash): "/", UInt32(kVK_ANSI_Grave): "`",
        UInt32(kVK_Space): "Space", UInt32(kVK_Return): "↩", UInt32(kVK_Tab): "⇥", UInt32(kVK_Delete): "⌫",
        UInt32(kVK_F1): "F1", UInt32(kVK_F2): "F2", UInt32(kVK_F3): "F3", UInt32(kVK_F4): "F4",
        UInt32(kVK_F5): "F5", UInt32(kVK_F6): "F6", UInt32(kVK_F7): "F7", UInt32(kVK_F8): "F8",
        UInt32(kVK_F9): "F9", UInt32(kVK_F10): "F10", UInt32(kVK_F11): "F11", UInt32(kVK_F12): "F12"
    ]

    private static let specialMenuKeys: [UInt32: String] = [
        UInt32(kVK_Space): " ", UInt32(kVK_Return): "\r", UInt32(kVK_Tab): "\t", UInt32(kVK_Delete): "\u{08}"
    ]
}

final class GlobalHotKey {
    private static var activeHandlers: [UInt32: () -> Void] = [:]
    private static var eventHandlerRef: EventHandlerRef?
    private static var nextID: UInt32 = 1
    private static let signature: OSType = 0x54534252 // 'TSBR'

    private var hotKeyRef: EventHotKeyRef?
    private let id: UInt32

    init?(config: HotKeyConfig = .defaultConfig, handler: @escaping () -> Void) {
        let assignedID = Self.nextID
        Self.nextID += 1
        self.id = assignedID

        Self.installDispatcherIfNeeded()
        Self.activeHandlers[assignedID] = handler

        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            config.keyCode, config.modifiers,
            EventHotKeyID(signature: Self.signature, id: assignedID),
            GetApplicationEventTarget(), 0, &ref
        )
        guard status == noErr, let validRef = ref else {
            Self.activeHandlers.removeValue(forKey: assignedID)
            return nil
        }
        self.hotKeyRef = validRef
    }

    deinit { unregister() }

    func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        Self.activeHandlers.removeValue(forKey: id)
    }

    private static func installDispatcherIfNeeded() {
        guard eventHandlerRef == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ -> OSStatus in
                guard let event = event else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let err = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID
                )
                guard err == noErr, hotKeyID.signature == GlobalHotKey.signature,
                      let handler = GlobalHotKey.activeHandlers[hotKeyID.id] else {
                    return OSStatus(eventNotHandledErr)
                }
                DispatchQueue.main.async { handler() }
                return noErr
            },
            1, &spec, nil, &eventHandlerRef
        )
    }
}

final class HotKeyRecorderPanel: NSObject, NSWindowDelegate {
    private var panel: NSPanel?
    private var keyMonitor: Any?
    private var previewLabel: NSTextField?
    private var hintLabel: NSTextField?

    private var pendingConfig: HotKeyConfig = .defaultConfig
    private var onCommit: ((HotKeyConfig) -> Bool)?
    private var onCancel: (() -> Void)?

    func show(currentConfig: HotKeyConfig, onCommit: @escaping (HotKeyConfig) -> Bool, onCancel: @escaping () -> Void) {
        close(notifyCancel: false)
        self.pendingConfig = currentConfig
        self.onCommit = onCommit
        self.onCancel = onCancel

        let w: CGFloat = 330, h: CGFloat = 158
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: w, height: h), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = "设置弹窗快捷键"
        panel.delegate = self
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.center()

        let content = NSView(frame: NSRect(x: 0, y: 0, width: w, height: h))

        let prompt = NSTextField(labelWithString: "请直接按下新的快捷键组合（需含 ⌥ / ⌘ / ⌃）：")
        prompt.font = .systemFont(ofSize: 12)
        prompt.textColor = .secondaryLabelColor
        prompt.frame = NSRect(x: 18, y: h - 34, width: w - 36, height: 18)
        content.addSubview(prompt)

        let preview = NSTextField(labelWithString: currentConfig.displayString)
        preview.alignment = .center
        preview.font = .monospacedSystemFont(ofSize: 22, weight: .semibold)
        preview.wantsLayer = true
        preview.layer?.cornerRadius = 8
        preview.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        preview.layer?.borderWidth = 1
        preview.layer?.borderColor = NSColor.controlAccentColor.cgColor
        preview.frame = NSRect(x: 18, y: h - 84, width: w - 36, height: 40)
        content.addSubview(preview)
        previewLabel = preview

        let hint = NSTextField(labelWithString: "按 Esc 取消，或点击“保存”生效")
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        hint.frame = NSRect(x: 18, y: 50, width: w - 36, height: 16)
        content.addSubview(hint)
        hintLabel = hint

        for (title, rect, action, keyEq) in [
            ("恢复默认 (⌥T)", NSRect(x: 16, y: 14, width: 118, height: 28), #selector(resetClicked), ""),
            ("取消", NSRect(x: w - 146, y: 14, width: 62, height: 28), #selector(cancelClicked), ""),
            ("保存", NSRect(x: w - 78, y: 14, width: 62, height: 28), #selector(saveClicked), "\r")
        ] {
            let btn = NSButton(title: title, target: self, action: action)
            btn.bezelStyle = .rounded
            btn.keyEquivalent = keyEq
            btn.frame = rect
            content.addSubview(btn)
        }

        panel.contentView = content
        self.panel = panel
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return event }
            let code = UInt32(event.keyCode)
            let mods = HotKeyConfig.carbonModifiers(from: event.modifierFlags)
            if code == UInt32(kVK_Escape) { self.cancelClicked(); return nil }
            if mods == 0 && (code == UInt32(kVK_Return) || code == UInt32(kVK_ANSI_KeypadEnter)) { self.saveClicked(); return nil }

            if HotKeyConfig.isValid(keyCode: code, modifiers: mods) {
                let captured = HotKeyConfig(keyCode: code, modifiers: mods)
                self.pendingConfig = captured
                self.previewLabel?.stringValue = captured.displayString
                self.setHint("已捕获 \(captured.displayString)，点击“保存”生效", color: .secondaryLabelColor)
            } else {
                self.setHint("请包含至少一个修饰键（⌥ Option / ⌘ Command / ⌃ Control）", color: .systemOrange)
            }
            return nil
        }
    }

    private func setHint(_ text: String, color: NSColor) {
        hintLabel?.stringValue = text
        hintLabel?.textColor = color
    }

    @objc private func resetClicked() {
        pendingConfig = .defaultConfig
        previewLabel?.stringValue = pendingConfig.displayString
        setHint("已恢复默认 \(pendingConfig.displayString)，点击“保存”生效", color: .secondaryLabelColor)
    }

    @objc private func saveClicked() {
        guard let onCommit = onCommit else { close(notifyCancel: false); return }
        if onCommit(pendingConfig) {
            close(notifyCancel: false)
        } else {
            setHint("该快捷键可能已被系统或其他应用占用，请更换", color: .systemRed)
        }
    }

    @objc private func cancelClicked() { close(notifyCancel: true) }

    func windowWillClose(_ notification: Notification) {
        if panel != nil { close(notifyCancel: true) }
    }

    func close(notifyCancel: Bool) {
        if let monitor = keyMonitor { NSEvent.removeMonitor(monitor); keyMonitor = nil }
        panel?.delegate = nil
        panel?.orderOut(nil)
        panel = nil
        if notifyCancel { onCancel?() }
        onCommit = nil
        onCancel = nil
    }
}
