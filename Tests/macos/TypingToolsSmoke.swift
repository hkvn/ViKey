import AppKit
import Carbon
import SwiftUI
@testable import ViKey

@main struct TypingToolsSmoke {
    static func main() {
        let root = CommandLine.arguments.count > 1 ? CommandLine.arguments[1]
            : Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().path
        precondition(FileManager.default.changeCurrentDirectoryPath(root))
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.finishLaunching()
        let previous = NSWorkspace.shared.frontmostApplication
        func pump(_ seconds: TimeInterval) {
            let deadline = Date().addingTimeInterval(seconds)
            while Date() < deadline {
                if let event = app.nextEvent(matching: .any, until: Date().addingTimeInterval(0.02), inMode: .default, dequeue: true) { app.sendEvent(event) }
                app.updateWindows()
            }
        }
        let defaults = UserDefaults.standard
        defaults.set(1, forKey: "Spelling")
        defaults.set(1, forKey: "InputMethod")
        let inputWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 140), styleMask: [.titled], backing: .buffered, defer: false)
        inputWindow.title = "ViKey · Kiểm tra nội bộ"
        inputWindow.center(); inputWindow.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
        pump(0.5)
        let failures = RunTypingIntegration()
        inputWindow.orderOut(nil)
        let preferences = TypingToolsPreferences.shared
        preferences.save(text: "Notion", replacement: "", bundleID: "")
        preferences.save(text: "nguyn", replacement: "Nguyễn", bundleID: "com.apple.TextEdit")
        let settings = SettingsWindowController()
        settings.show(tab: 4)
        guard let window = settings.window else { fatalError("Settings missing") }
        func capture(_ window: NSWindow, _ name: String) {
            let view = window.contentView!
            view.layoutSubtreeIfNeeded()
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { fatalError("No bitmap") }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("build/typing-tools-\(name).png"))
            print("CAPTURE \(name): \(window.frame.size)")
            precondition(window.frame.height <= (window.screen?.visibleFrame.height ?? 0), "Window exceeds screen")
        }
        for (name, appearance) in [("settings-light", NSAppearance.Name.aqua), ("settings-dark", .darkAqua)] {
            window.appearance = NSAppearance(named: appearance)
            pump(0.6)
            capture(window, name)
        }
        func descendants(_ view: NSView) -> [NSView] {
            [view] + view.subviews.flatMap { descendants($0) }
        }
        preferences.remove(Set(preferences.terms.map(\.id)))
        pump(0.2)
        let rootView = window.contentView!
        let scrolls = descendants(rootView).compactMap { $0 as? NSScrollView }.filter { !$0.isHiddenOrHasHiddenAncestor }
        if let scroll = scrolls.max(by: {
            ($0.documentView?.frame.height ?? 0)-$0.contentView.bounds.height < ($1.documentView?.frame.height ?? 0)-$1.contentView.bounds.height
        }), let document = scroll.documentView {
            scroll.contentView.scroll(to: NSPoint(x: 0, y: document.isFlipped ? max(0, document.bounds.height-scroll.contentView.bounds.height) : 0))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        window.appearance = NSAppearance(named: .aqua)
        pump(0.3)
        capture(window, "dictionary-light")
        for field in descendants(rootView).compactMap({ $0 as? NSTextField }).filter({ $0.isEditable && !$0.isHiddenOrHasHiddenAncestor }) {
            print("DICTIONARY INPUT: placeholder=\(field.placeholderString ?? ""), frame=\(field.frame), bezeled=\(field.isBezeled)")
        }
        let dictionaryFields = descendants(rootView).compactMap { $0 as? NSTextField }.filter { $0.isEditable && !$0.isHiddenOrHasHiddenAncestor }
        precondition(dictionaryFields.count == 3, "Dictionary must expose all three input fields")
        precondition(dictionaryFields.allSatisfy { $0.isBezeled && $0.frame.width >= 120 && $0.frame.height >= 20 }, "Dictionary inputs must have visible borders and usable dimensions")
        guard let word = dictionaryFields.first(where: { $0.placeholderString == "Ví dụ: pass" }) else { fatalError("Word input missing") }
        word.stringValue = "pass"
        word.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: word))
        pump(0.2)
        let pressed = PressDictionarySave(window)
        print("DICTIONARY SAVE ACTION: \(pressed)")
        fflush(stdout)
        precondition(pressed == 1, "Word input must enable Save")
        pump(0.2)
        precondition(preferences.terms.contains { $0.text == "pass" && $0.replacement.isEmpty }, "Saving from the form must add the term")
        let reloaded = TypingToolsPreferences()
        precondition(reloaded.terms.contains { $0.text == "pass" && $0.replacement.isEmpty }, "Term must survive reloading preferences")
        print("Dictionary form: visible inputs, typing, saving and reloading passed")
        capture(window, "dictionary-saved-light")
        window.appearance = NSAppearance(named: .darkAqua)
        pump(0.2)
        capture(window, "dictionary-saved-dark")
        settings.close()
        var systemFnAction = FnSystemAction.inputSource
        let fnModel = SettingsModel(defaults: defaults, readFnSystemAction: { systemFnAction })
        let fnController = NSHostingController(rootView: TypingSettingsView(model: fnModel))
        fnController.sizingOptions = .preferredContentSize
        let fnWindow = NSWindow(contentViewController: fnController)
        fnWindow.isReleasedWhenClosed = false
        fnWindow.center(); fnWindow.makeKeyAndOrderFront(nil)
        fnWindow.appearance = NSAppearance(named: .aqua)
        pump(0.3)
        precondition(PressSettingsSwitch(fnWindow, "auto-switch-secure-input") == 1, "Auto switch must be accessible")
        pump(0.2)
        precondition(defaults.bool(forKey: "AutoSwitchSecureInput") && fnModel[.autoSwitchSecureInput])
        capture(fnWindow, "auto-switch-enabled")
        precondition(PressSettingsSwitch(fnWindow, "auto-switch-secure-input") == 1, "Auto switch must be reversible")
        pump(0.2)
        precondition(!defaults.bool(forKey: "AutoSwitchSecureInput") && !fnModel[.autoSwitchSecureInput])
        print("Automatic switching setting: enable, save and disable passed")
        capture(fnWindow, "fn-before-toggle")
        precondition(PressSettingsSwitch(fnWindow, "switch-with-fn") == 1, "Fn switch control must be available")
        pump(0.2)
        precondition(defaults.bool(forKey: "SwitchWithFn"), "Fn switch must save its enabled state")
        guard let alert = fnWindow.attachedSheet, let alertView = alert.contentView else { fatalError("Fn conflict alert must open immediately") }
        capture(alert, "fn-conflict-alert")
        let alertText = descendants(alertView).compactMap { ($0 as? NSTextField)?.stringValue }.joined(separator: " ")
        precondition(alertText.contains("Change Input Source") && alertText.contains("Do Nothing"), "Fn alert must explain the conflict and remedy")
        guard let later = descendants(alertView).compactMap({ $0 as? NSButton }).first(where: { $0.title == "Để sau" }) else { fatalError("Fn alert dismiss action missing") }
        later.performClick(nil)
        pump(0.2)
        precondition(fnModel.fnConflictAlert == nil && fnModel.fnWarning == .inputSource, "Fn warning must remain after dismissing its alert")
        capture(fnWindow, "fn-light")
        fnWindow.appearance = NSAppearance(named: .darkAqua)
        pump(0.2)
        capture(fnWindow, "fn-dark")
        systemFnAction = .modifierDisabled
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        pump(0.2)
        guard let disabledAlert = fnWindow.attachedSheet, let disabledView = disabledAlert.contentView else { fatalError("Disabled Fn must show an alert") }
        let disabledText = descendants(disabledView).compactMap { ($0 as? NSTextField)?.stringValue }.joined(separator: " ")
        precondition(disabledText.contains("Modifier Keys") && disabledText.contains("No Action") && disabledText.contains("Do Nothing"), "Disabled Fn alert must distinguish the two settings")
        guard let disabledLater = descendants(disabledView).compactMap({ $0 as? NSButton }).first(where: { $0.title == "Để sau" }) else { fatalError("Disabled Fn alert dismiss action missing") }
        disabledLater.performClick(nil)
        pump(0.2)
        capture(fnWindow, "fn-modifier-disabled")
        systemFnAction = .doNothing
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        pump(0.2)
        precondition(fnModel.fnWarning == nil, "Fn warning must clear after fixing the system action")
        capture(fnWindow, "fn-resolved")
        precondition(PressSettingsSwitch(fnWindow, "switch-with-fn") == 1, "Fn switch must be reversible")
        precondition(!defaults.bool(forKey: "SwitchWithFn"), "Fn switch must save its disabled state")
        print("Fn settings: conflict alert, persistent warning, live resolution, enabling and disabling passed")
        fflush(stdout)
        fnWindow.close()
        let macros = MacroWindowController()
        macros.show()
        pump(0.3)
        func table(in view: NSView) -> NSTableView? {
            if let table = view as? NSTableView { return table }
            return view.subviews.lazy.compactMap { table(in: $0) }.first
        }
        table(in: macros.window!.contentView!)?.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        pump(0.2)
        capture(macros.window!, "macros-light")
        macros.window!.appearance = NSAppearance(named: .darkAqua)
        pump(0.3)
        capture(macros.window!, "macros-dark")
        macros.close()
        TypingToolsController.showReconversion()
        pump(0.5)
        print("UI state: active=\(app.isActive), secure=\(IsSecureEventInputEnabled()), windows=\(app.windows.map { "\(type(of: $0)):\($0.isVisible):\($0.frame.size)" })")
        fflush(stdout)
        if let panel = app.windows.first(where: { $0 is NSPanel && $0.isVisible && $0.frame.height > 200 }) { capture(panel, "correction"); panel.orderOut(nil) } else { fatalError("Correction panel did not open") }
        let model = TypingToolsModel()
        model.query = "toi dang go tieng viet"
        precondition(model.results.contains { $0.text == "tôi đang gõ tiếng việt" })
        print("Native UI smoke and reconversion model passed")
        fflush(stdout)
        previous?.activate(options: [])
        exit(failures == 0 ? 0 : 1)
    }
}
