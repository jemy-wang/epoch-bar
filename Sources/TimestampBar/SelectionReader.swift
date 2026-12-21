import AppKit
import ApplicationServices

enum SelectionReader {
    static func hasAccessibilityPermission() -> Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibilityPermission() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    static func readClipboardText() -> String? {
        nonEmpty(NSPasteboard.general.string(forType: .string))
    }

    /// Reads the currently highlighted text in the frontmost app via macOS Accessibility API.
    static func readSelectedText() -> String? {
        guard AXIsProcessTrusted() else { return nil }

        if let text = selectedText(in: AXUIElementCreateSystemWide()) {
            return text
        }

        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            return nil
        }
        let appEl = AXUIElementCreateApplication(frontApp.processIdentifier)
        if let text = selectedText(in: appEl) {
            return text
        }

        // Enable accessibility tree on demand for Chromium/Electron apps
        AXUIElementSetAttributeValue(appEl, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        return selectedText(in: appEl)
    }

    private static func selectedText(in container: AXUIElement) -> String? {
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(container, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let ref = focusedRef,
              CFGetTypeID(ref) == AXUIElementGetTypeID() else { return nil }
        let element = ref as! AXUIElement

        var selectedRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &selectedRef) == .success,
           let text = nonEmpty(selectedRef as? String) {
            return text
        }

        var rangeRef: CFTypeRef?
        var rangedTextRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeRef) == .success,
           let rangeVal = rangeRef,
           AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString, rangeVal, &rangedTextRef) == .success {
            return nonEmpty(rangedTextRef as? String)
        }
        return nil
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
