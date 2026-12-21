import AppKit
import TimestampCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var tickTimer: Timer?
    private var flashResetTimer: Timer?
    private var isFlashingFeedback = false

    private var hotKeyConfig = HotKeyConfig.load()
    private var hotKey: GlobalHotKey?
    private let hotKeyRecorder = HotKeyRecorderPanel()
    private let hud = ConversionHUD()

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupHiddenEditMenu()
        setupStatusItem()
        startClockTimer()
        registerGlobalHotKey(config: hotKeyConfig)
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
    }

    func applicationWillTerminate(_ notification: Notification) {
        tickTimer?.invalidate()
        flashResetTimer?.invalidate()
        hotKey?.unregister()
    }

    /// Enables Cmd+C/V/X/A/Z in editable text fields for LSUIElement accessory apps.
    private func setupHiddenEditMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: "TimestampBar")
        appMenu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)
        NSApp.mainMenu = mainMenu
    }

    // MARK: - Status Item & Clock

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = "TimestampBarStatusItem"
        if let button = statusItem.button {
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            updateStatusTooltip()
        }
        updateStatusTitle()
    }

    private func updateStatusTooltip() {
        statusItem?.button?.toolTip = "TimestampBar · 左键菜单 / 右键拷贝当前秒级时间戳 / \(hotKeyConfig.displayString) 编辑弹窗"
    }

    private func startClockTimer() {
        tickTimer?.invalidate()
        let now = Date().timeIntervalSince1970
        let delay = 1.0 - (now - floor(now))
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self = self else { return }
            self.updateStatusTitle()
            let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in self?.updateStatusTitle() }
            RunLoop.main.add(timer, forMode: .common)
            self.tickTimer = timer
        }
    }

    private func updateStatusTitle() {
        guard !isFlashingFeedback else { return }
        statusItem?.button?.title = TimestampParser.currentSecondsString()
    }

    private func flashStatusFeedback(_ text: String) {
        flashResetTimer?.invalidate()
        isFlashingFeedback = true
        statusItem.button?.title = text
        let timer = Timer(timeInterval: 1.0, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.isFlashingFeedback = false
            self.updateStatusTitle()
        }
        RunLoop.main.add(timer, forMode: .common)
        flashResetTimer = timer
    }

    // MARK: - Click & Menu

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        if let event = NSApp.currentEvent,
           event.type == .rightMouseUp || event.modifierFlags.contains(.option) {
            copyToPasteboard(TimestampParser.currentSecondsString())
            return
        }
        showMenu()
    }

    private func showMenu() {
        // Capture selection & clipboard before opening the menu while the active app retains focus
        let selectedParsed = SelectionReader.readSelectedText().flatMap(TimestampParser.parse)
        let clipboardParsed = SelectionReader.readClipboardText().flatMap(TimestampParser.parse)

        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false

        var hasConversion = false
        if let parsed = selectedParsed {
            hasConversion = true
            addConversionSection(to: menu, title: "划选时间戳", parsed: parsed)
            menu.addItem(.separator())
        }
        if let parsed = clipboardParsed, parsed.rawToken != selectedParsed?.rawToken {
            hasConversion = true
            addConversionSection(to: menu, title: "剪贴板时间戳", parsed: parsed)
            menu.addItem(.separator())
        }
        if !hasConversion {
            addItem(to: menu, title: "划选或复制时间戳后可自动转换", action: nil)
            menu.addItem(.separator())
        }

        let now = Date()
        addItem(to: menu, title: "拷贝秒级时间戳  (\(TimestampParser.currentSecondsString(date: now)))", action: #selector(copyCurrentSeconds))
        addItem(to: menu, title: "拷贝毫秒时间戳  (\(TimestampParser.currentMillisecondsString(date: now)))", action: #selector(copyCurrentMilliseconds))
        addItem(to: menu, title: "拷贝当前时间  (\(TimestampParser.formatDate(now)))", action: #selector(copyCurrentFormattedDate))
        menu.addItem(.separator())

        addItem(to: menu, title: "打开时间戳编辑弹窗", action: #selector(openEditorFromMenu), key: hotKeyConfig.menuKeyEquivalent, mods: hotKeyConfig.menuModifierMask)
        addItem(to: menu, title: "修改弹窗快捷键（当前: \(hotKeyConfig.displayString)）…", action: #selector(openHotKeyRecorder))
        if !SelectionReader.hasAccessibilityPermission() {
            addItem(to: menu, title: "开启划选识别（授予辅助功能权限）…", action: #selector(requestAccessibility))
        }
        menu.addItem(.separator())
        addItem(to: menu, title: "退出 TimestampBar", action: #selector(quitApp), key: "q")

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
    }

    func menuDidClose(_ menu: NSMenu) {
        statusItem.menu = nil
    }

    private func addConversionSection(to menu: NSMenu, title: String, parsed: ParsedTimestamp) {
        addItem(to: menu, title: "\(title)（\(parsed.unit.rawValue)）: \(parsed.rawToken)", action: nil)
        let formatted = parsed.formattedLocal()
        addItem(to: menu, title: "  \(formatted)  (\(parsed.timeZoneLabel()))", action: #selector(copyRepresentedString(_:)), represented: formatted)
    }

    private func addItem(
        to menu: NSMenu,
        title: String,
        action: Selector?,
        key: String = "",
        mods: NSEvent.ModifierFlags? = nil,
        represented: Any? = nil
    ) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.isEnabled = action != nil
        if action != nil { item.target = self }
        if let mods = mods, !key.isEmpty { item.keyEquivalentModifierMask = mods }
        item.representedObject = represented
        menu.addItem(item)
    }

    // MARK: - Actions

    @objc private func copyCurrentSeconds() { copyToPasteboard(TimestampParser.currentSecondsString()) }
    @objc private func copyCurrentMilliseconds() { copyToPasteboard(TimestampParser.currentMillisecondsString()) }
    @objc private func copyCurrentFormattedDate() { copyToPasteboard(TimestampParser.formatDate(Date())) }
    @objc private func copyRepresentedString(_ sender: NSMenuItem) {
        if let value = sender.representedObject as? String { copyToPasteboard(value) }
    }
    @objc private func requestAccessibility() { SelectionReader.requestAccessibilityPermission() }
    @objc private func quitApp() { NSApp.terminate(nil) }

    private func copyToPasteboard(_ value: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(value, forType: .string)
        flashStatusFeedback("✓ 已复制")
    }

    // MARK: - Global Hotkey & Editor Popup

    @discardableResult
    private func registerGlobalHotKey(config: HotKeyConfig) -> Bool {
        hotKey?.unregister()
        hotKey = nil
        guard let registered = GlobalHotKey(config: config, handler: { [weak self] in
            self?.handleGlobalHotKeyTriggered()
        }) else { return false }
        hotKey = registered
        hotKeyConfig = config
        updateStatusTooltip()
        hud.updateHotKeyDisplay(config.displayString)
        return true
    }

    private func handleGlobalHotKeyTriggered() {
        if hud.isVisible && hud.isKeyWindow { hud.dismiss(); return }
        openEditorPopup()
    }

    @objc private func openEditorFromMenu() { openEditorPopup() }

    private func openEditorPopup() {
        let selected = SelectionReader.readSelectedText()
        let clipboard = SelectionReader.readClipboardText()

        if let selected = selected, let parsed = TimestampParser.parse(selected) {
            presentEditor(source: "划选", parsed: parsed, statusNote: "已识别划选时间戳（\(parsed.unit.rawValue)）")
        } else if let clipboard = clipboard, let parsed = TimestampParser.parse(clipboard) {
            presentEditor(source: "剪贴板", parsed: parsed, statusNote: "已识别剪贴板时间戳（\(parsed.unit.rawValue)）")
        } else {
            let note = SelectionReader.hasAccessibilityPermission() ? "未检测到时间戳，已载入当前时间" : "已载入当前时间（划选需辅助功能权限）"
            presentEditor(source: "临时编辑", parsed: TimestampParser.currentParsed(), statusNote: note)
        }
    }

    private func presentEditor(source: String, parsed: ParsedTimestamp, statusNote: String?) {
        hud.showEditor(
            source: source,
            parsed: parsed,
            hotKeyDisplay: hotKeyConfig.displayString,
            statusNote: statusNote,
            onCopy: { [weak self] in self?.copyToPasteboard($0) },
            onRequestHotKeyEdit: { [weak self] in self?.openHotKeyRecorder() }
        )
    }

    @objc private func openHotKeyRecorder() {
        let previous = hotKeyConfig
        hotKey?.unregister()
        hotKey = nil
        hotKeyRecorder.show(
            currentConfig: previous,
            onCommit: { [weak self] newConfig in
                guard let self = self, self.registerGlobalHotKey(config: newConfig) else { return false }
                newConfig.save()
                return true
            },
            onCancel: { [weak self] in _ = self?.registerGlobalHotKey(config: previous) }
        )
    }

    /// macOS System Service handler (right-click selected text -> Services -> 时间戳转时间).
    @objc func convertTimestampService(
        _ pboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        if let text = pboard.string(forType: .string), let parsed = TimestampParser.parse(text) {
            presentEditor(source: "划选", parsed: parsed, statusNote: "已通过系统服务识别（\(parsed.unit.rawValue)）")
        } else {
            presentEditor(source: "临时编辑", parsed: TimestampParser.currentParsed(), statusNote: "选中内容非时间戳，已载入当前时间")
        }
    }
}
