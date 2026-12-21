import AppKit
import Carbon
import TimestampCore

private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class ConversionHUD: NSObject, NSTextFieldDelegate, NSComboBoxDelegate {
    private var panel: KeyablePanel?
    private var localKeyMonitor: Any?

    private var sourceBadgeLabel: NSTextField!
    private var statusHintLabel: NSTextField!
    private var hotKeyButton: NSButton!
    private var timestampField: NSTextField!
    private var unitPopUp: NSPopUpButton!
    private var timeZoneComboBox: NSComboBox!
    private var dateFields: [NSTextField] = [] // year, month, day, hour, minute, second
    private var copyTimestampLabel: NSTextField!
    private var copyDateTimeLabel: NSTextField!

    private var isSyncing = false
    private var currentUnit: TimestampUnit = .seconds
    private var currentTimeZone: TimeZone = TimestampParser.defaultUTCPlus8
    private var currentDate: Date = Date()
    private var currentHasFractional = false
    private var onCopyCallback: ((String) -> Void)?
    private var onRequestHotKeyEdit: (() -> Void)?

    private static let presetTimeZones: [String] = {
        var list = (-12...14).map { $0 >= 0 ? "UTC+\($0)" : "UTC\($0)" }
        if let idx5 = list.firstIndex(of: "UTC+5") { list.insert("UTC+5:30", at: idx5 + 1) }
        if let idx9 = list.firstIndex(of: "UTC+9") { list.insert("UTC+9:30", at: idx9 + 1) }
        return list
    }()

    var isVisible: Bool { panel?.isVisible ?? false }
    var isKeyWindow: Bool { panel?.isKeyWindow ?? false }

    func showEditor(
        source: String,
        parsed: ParsedTimestamp,
        hotKeyDisplay: String,
        statusNote: String? = nil,
        onCopy: @escaping (String) -> Void,
        onRequestHotKeyEdit: @escaping () -> Void
    ) {
        self.onCopyCallback = onCopy
        self.onRequestHotKeyEdit = onRequestHotKeyEdit

        let wasVisible = isVisible
        ensurePanelCreated()

        sourceBadgeLabel.stringValue = source
        hotKeyButton.title = hotKeyDisplay
        applyParsed(parsed, updateTimestampField: true)
        setStatusHint(statusNote ?? "上下输入实时同步", isError: false)

        if !wasVisible, let panel = panel { positionNearMouse(panel: panel) }

        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
        panel?.makeFirstResponder(timestampField)
        timestampField.selectText(nil)
        installEscapeMonitorIfNeeded()
    }

    func updateHotKeyDisplay(_ display: String) {
        hotKeyButton?.title = display
    }

    func dismiss() {
        if let monitor = localKeyMonitor { NSEvent.removeMonitor(monitor); localKeyMonitor = nil }
        panel?.orderOut(nil)
    }

    // MARK: - Panel Construction

    private func ensurePanelCreated() {
        guard panel == nil else { return }
        let w: CGFloat = 396, h: CGFloat = 248

        let panel = KeyablePanel(contentRect: NSRect(x: 0, y: 0, width: w, height: h), styleMask: [.borderless], backing: .buffered, defer: false)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovableByWindowBackground = true

        let bg = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: w, height: h))
        bg.material = .hudWindow
        bg.blendingMode = .behindWindow
        bg.state = .active
        bg.wantsLayer = true
        bg.layer?.cornerRadius = 12
        bg.layer?.masksToBounds = true
        bg.layer?.borderWidth = 0.5
        bg.layer?.borderColor = NSColor.separatorColor.cgColor

        // Row 1: Header
        sourceBadgeLabel = addLabel(to: bg, "临时编辑", frame: NSRect(x: 16, y: h - 30, width: 58, height: 18), font: .systemFont(ofSize: 11.5, weight: .semibold), color: .controlAccentColor)
        statusHintLabel = addLabel(to: bg, "上下输入实时同步", frame: NSRect(x: 74, y: h - 30, width: 170, height: 18), font: .systemFont(ofSize: 11), color: .secondaryLabelColor)
        statusHintLabel.lineBreakMode = .byTruncatingTail

        hotKeyButton = addSmallButton(to: bg, "⌥T", frame: NSRect(x: w - 134, y: h - 33, width: 48, height: 22), action: #selector(editHotKeyClicked))
        hotKeyButton.toolTip = "点击修改弹窗快捷键"
        _ = addSmallButton(to: bg, "此刻", frame: NSRect(x: w - 82, y: h - 33, width: 46, height: 22), action: #selector(setNowClicked))

        let closeBtn = NSButton(title: "×", target: self, action: #selector(closeClicked))
        closeBtn.isBordered = false
        closeBtn.font = .systemFont(ofSize: 16)
        closeBtn.contentTintColor = .secondaryLabelColor
        closeBtn.frame = NSRect(x: w - 30, y: h - 32, width: 20, height: 20)
        bg.addSubview(closeBtn)

        // Row 2: Source Timestamp + Unit
        _ = addLabel(to: bg, "源时间戳", frame: NSRect(x: 16, y: h - 56, width: 80, height: 16), font: .systemFont(ofSize: 11.5, weight: .medium), color: .secondaryLabelColor)
        timestampField = addEditableField(to: bg, frame: NSRect(x: 16, y: h - 84, width: 270, height: 26), font: .monospacedDigitSystemFont(ofSize: 14.5, weight: .medium), alignment: .left, placeholder: "输入秒/毫秒/微秒/纳秒时间戳", tag: 100)

        unitPopUp = NSPopUpButton(frame: NSRect(x: 294, y: h - 84, width: 86, height: 26), pullsDown: false)
        unitPopUp.addItems(withTitles: TimestampUnit.allCases.map(\.rawValue))
        unitPopUp.target = self
        unitPopUp.action = #selector(unitChanged)
        bg.addSubview(unitPopUp)

        // Row 3: Date Time Header + Editable TimeZone
        _ = addLabel(to: bg, "日期时间（支持 ↑↓ 微调）", frame: NSRect(x: 16, y: h - 114, width: 170, height: 16), font: .systemFont(ofSize: 11.5, weight: .medium), color: .secondaryLabelColor)
        let tzTitle = addLabel(to: bg, "时区", frame: NSRect(x: w - 144, y: h - 114, width: 32, height: 16), font: .systemFont(ofSize: 11.5), color: .secondaryLabelColor)
        tzTitle.alignment = .right

        timeZoneComboBox = NSComboBox(frame: NSRect(x: w - 108, y: h - 118, width: 92, height: 24))
        timeZoneComboBox.controlSize = .small
        timeZoneComboBox.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        timeZoneComboBox.completes = true
        timeZoneComboBox.numberOfVisibleItems = 10
        timeZoneComboBox.addItems(withObjectValues: Self.presetTimeZones)
        timeZoneComboBox.stringValue = TimestampParser.formatTimeZoneOffset(currentTimeZone)
        timeZoneComboBox.delegate = self
        bg.addSubview(timeZoneComboBox)

        // Row 4: Editable 年/月/日 时:分:秒
        let dateSpecs: [(placeholder: String, width: CGFloat, sep: String, sepWidth: CGFloat, gap: CGFloat)] = [
            ("YYYY", 56, "年", 14, 2), ("MM", 38, "月", 14, 2), ("DD", 38, "日", 14, 8),
            ("HH", 38, ":", 8, 2), ("mm", 38, ":", 8, 2), ("ss", 38, "", 0, 0)
        ]
        let dateRowY = h - 150
        let digitFont = NSFont.monospacedDigitSystemFont(ofSize: 13.5, weight: .medium)
        var x: CGFloat = 16
        dateFields = []
        for (idx, spec) in dateSpecs.enumerated() {
            let f = addEditableField(to: bg, frame: NSRect(x: x, y: dateRowY, width: spec.width, height: 26), font: digitFont, alignment: .center, placeholder: spec.placeholder, tag: idx + 1)
            dateFields.append(f)
            x += spec.width + 2
            if !spec.sep.isEmpty {
                let sep = addLabel(to: bg, spec.sep, frame: NSRect(x: x, y: dateRowY + 4, width: spec.sepWidth, height: 18), font: .systemFont(ofSize: 12), color: .secondaryLabelColor)
                sep.alignment = .center
                x += spec.sepWidth + spec.gap
            }
        }

        // Tab loop order
        let chain: [NSView] = [timestampField] + dateFields + [timeZoneComboBox]
        for i in chain.indices { chain[i].nextKeyView = chain[(i + 1) % chain.count] }

        // Divider + Two-Row Copy Area
        let divider = NSBox(frame: NSRect(x: 16, y: 80, width: w - 32, height: 1))
        divider.boxType = .separator
        bg.addSubview(divider)

        copyTimestampLabel = addCopyRow(to: bg, prefix: "Timestamp:", y: 49, width: w, action: #selector(copyTimestampClicked), truncateMiddle: true)
        copyDateTimeLabel = addCopyRow(to: bg, prefix: "Date Time:", y: 18, width: w, action: #selector(copyDateTimeClicked), truncateMiddle: false)

        panel.contentView = bg
        self.panel = panel
    }

    // MARK: - Bidirectional Synchronization

    private func applyParsed(_ parsed: ParsedTimestamp, updateTimestampField: Bool) {
        currentUnit = parsed.unit
        currentDate = parsed.date
        currentHasFractional = parsed.hasFractionalSeconds
        if let idx = TimestampUnit.allCases.firstIndex(of: parsed.unit) {
            unitPopUp.selectItem(at: idx)
        }
        refreshUI(token: parsed.rawToken, updateTimestampField: updateTimestampField, updateDateFields: true)
    }

    private func refreshUI(token: String, updateTimestampField: Bool, updateDateFields: Bool) {
        isSyncing = true
        defer { isSyncing = false }

        if updateTimestampField { timestampField.stringValue = token }

        let parsed = ParsedTimestamp(rawToken: token, date: currentDate, unit: currentUnit, hasFractionalSeconds: currentHasFractional)
        if updateDateFields {
            let p = parsed.dateParts(timeZone: currentTimeZone)
            let values = [
                String(format: "%04d", p.year), String(format: "%02d", p.month), String(format: "%02d", p.day),
                String(format: "%02d", p.hour), String(format: "%02d", p.minute), String(format: "%02d", p.second)
            ]
            for (field, val) in zip(dateFields, values) { field.stringValue = val }
        }
        copyTimestampLabel.stringValue = token
        copyDateTimeLabel.stringValue = parsed.formattedLocal(timeZone: currentTimeZone)
    }

    private func setStatusHint(_ text: String, isError: Bool) {
        statusHintLabel.stringValue = text
        statusHintLabel.textColor = isError ? .systemOrange : .secondaryLabelColor
    }

    func controlTextDidChange(_ obj: Notification) {
        guard !isSyncing, let control = obj.object as? NSControl else { return }
        if control == timestampField {
            syncFromTimestampField()
        } else if control == timeZoneComboBox {
            syncFromTimeZoneInput(timeZoneComboBox.stringValue)
        } else {
            syncFromDateFields()
        }
    }

    func comboBoxSelectionDidChange(_ notification: Notification) {
        guard !isSyncing else { return }
        let idx = timeZoneComboBox.indexOfSelectedItem
        guard idx >= 0, let selected = timeZoneComboBox.itemObjectValue(at: idx) as? String else { return }
        syncFromTimeZoneInput(selected)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard let field = control as? NSTextField, (1...6).contains(field.tag) else { return false }
        let delta: Int
        if commandSelector == #selector(NSResponder.moveUp(_:)) { delta = 1 }
        else if commandSelector == #selector(NSResponder.moveDown(_:)) { delta = -1 }
        else { return false }

        let components: [Calendar.Component] = [.year, .month, .day, .hour, .minute, .second]
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = currentTimeZone
        guard let nextDate = cal.date(byAdding: components[field.tag - 1], value: delta, to: currentDate),
              (0...9_999_999_999).contains(nextDate.timeIntervalSince1970) else { return true }

        currentDate = nextDate
        currentHasFractional = false
        refreshUI(token: TimestampParser.formatTimestamp(date: nextDate, unit: currentUnit), updateTimestampField: true, updateDateFields: true)
        setStatusHint("已同步", isError: false)
        return true
    }

    private func syncFromTimeZoneInput(_ input: String) {
        guard let tz = TimestampParser.parseTimeZone(input) else {
            setStatusHint("时区格式无效（如 UTC+8 / -5）", isError: true)
            return
        }
        currentTimeZone = tz
        let raw = timestampField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = raw.isEmpty ? TimestampParser.formatTimestamp(date: currentDate, unit: currentUnit) : raw
        refreshUI(token: token, updateTimestampField: false, updateDateFields: true)
        setStatusHint("时区已切换为 \(TimestampParser.formatTimeZoneOffset(tz))", isError: false)
    }

    private func syncFromTimestampField() {
        let text = timestampField.stringValue
        guard let parsed = TimestampParser.parseEditable(text, fallbackUnit: currentUnit) else {
            setStatusHint(text.trimmingCharacters(in: .whitespaces).isEmpty ? "请输入时间戳" : "时间戳格式无效", isError: true)
            return
        }
        applyParsed(parsed, updateTimestampField: false)
        setStatusHint("已同步（\(parsed.unit.rawValue)）", isError: false)
    }

    private func syncFromDateFields() {
        let nums = dateFields.compactMap { Int($0.stringValue.trimmingCharacters(in: .whitespaces)) }
        guard nums.count == 6 else {
            setStatusHint("请输入完整数字日期时间", isError: true)
            return
        }
        let parts = DateParts(year: nums[0], month: nums[1], day: nums[2], hour: nums[3], minute: nums[4], second: nums[5])
        guard let newDate = TimestampParser.date(from: parts, timeZone: currentTimeZone) else {
            setStatusHint("日期时间无效（请检查月/日/时分秒）", isError: true)
            return
        }
        currentDate = newDate
        currentHasFractional = false
        refreshUI(token: TimestampParser.formatTimestamp(date: newDate, unit: currentUnit), updateTimestampField: true, updateDateFields: false)
        setStatusHint("已同步", isError: false)
    }

    // MARK: - Actions

    @objc private func unitChanged() {
        let idx = unitPopUp.indexOfSelectedItem
        guard (0..<TimestampUnit.allCases.count).contains(idx) else { return }
        currentUnit = TimestampUnit.allCases[idx]
        currentHasFractional = false
        refreshUI(token: TimestampParser.formatTimestamp(date: currentDate, unit: currentUnit), updateTimestampField: true, updateDateFields: false)
        setStatusHint("单位已切换为\(currentUnit.rawValue)", isError: false)
    }

    @objc private func setNowClicked() {
        sourceBadgeLabel.stringValue = "当前时间"
        applyParsed(TimestampParser.currentParsed(unit: currentUnit), updateTimestampField: true)
        setStatusHint("已重置为当前时间", isError: false)
    }

    @objc private func copyTimestampClicked() { copyLabelValue(copyTimestampLabel, name: "Timestamp") }
    @objc private func copyDateTimeClicked() { copyLabelValue(copyDateTimeLabel, name: "Date Time") }
    @objc private func editHotKeyClicked() { onRequestHotKeyEdit?() }
    @objc private func closeClicked() { dismiss() }

    private func copyLabelValue(_ label: NSTextField, name: String) {
        let value = label.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        onCopyCallback?(value)
        setStatusHint("✓ 已拷贝 \(name)", isError: false)
    }

    // MARK: - UI Helpers

    @discardableResult
    private func addLabel(to parent: NSView, _ text: String, frame: NSRect, font: NSFont, color: NSColor) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = font
        label.textColor = color
        label.isSelectable = false
        label.frame = frame
        parent.addSubview(label)
        return label
    }

    @discardableResult
    private func addSmallButton(to parent: NSView, _ title: String, frame: NSRect, action: Selector) -> NSButton {
        let btn = NSButton(title: title, target: self, action: action)
        btn.bezelStyle = .rounded
        btn.controlSize = .small
        btn.frame = frame
        parent.addSubview(btn)
        return btn
    }

    private func addEditableField(to parent: NSView, frame: NSRect, font: NSFont, alignment: NSTextAlignment, placeholder: String, tag: Int) -> NSTextField {
        let f = NSTextField(frame: frame)
        f.font = font
        f.alignment = alignment
        f.placeholderString = placeholder
        f.bezelStyle = .roundedBezel
        f.usesSingleLineMode = true
        f.tag = tag
        f.delegate = self
        parent.addSubview(f)
        return f
    }

    private func addCopyRow(to parent: NSView, prefix: String, y: CGFloat, width: CGFloat, action: Selector, truncateMiddle: Bool) -> NSTextField {
        _ = addLabel(to: parent, prefix, frame: NSRect(x: 16, y: y, width: 82, height: 18), font: .monospacedSystemFont(ofSize: 12, weight: .medium), color: .secondaryLabelColor)
        let val = addLabel(to: parent, "", frame: NSRect(x: 100, y: y, width: width - 178, height: 18), font: .monospacedDigitSystemFont(ofSize: 13, weight: .semibold), color: .labelColor)
        val.isSelectable = true
        val.lineBreakMode = truncateMiddle ? .byTruncatingMiddle : .byTruncatingTail
        _ = addSmallButton(to: parent, "拷贝", frame: NSRect(x: width - 70, y: y - 3, width: 54, height: 22), action: action)
        return val
    }

    private func positionNearMouse(panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = (NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = panel.frame.size
        let x = min(max(mouse.x - size.width / 2, screen.minX + 12), screen.maxX - size.width - 12)
        var y = mouse.y - size.height - 16
        if y < screen.minY + 12 { y = mouse.y + 16 }
        y = min(max(y, screen.minY + 12), screen.maxY - size.height - 12)
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func installEscapeMonitorIfNeeded() {
        guard localKeyMonitor == nil else { return }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, self.isKeyWindow else { return event }
            if event.keyCode == UInt16(kVK_Escape) ||
               (event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers?.lowercased() == "w") {
                self.dismiss()
                return nil
            }
            return event
        }
    }
}
