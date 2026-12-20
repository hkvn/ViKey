//
//  SettingsWindowController.swift
//  OpenKey
//
//  Settings window with toolbar tabs, like the settings of other Mac apps.
//

import AppKit
import SwiftUI

extension NSWindowController {
    /// ViKey is a menu bar app: bring it to the front so the window is not behind other apps.
    /// On macOS 14+ the system may ignore NSApp.activate() when it is called from the menu bar menu
    /// (cooperative activation, FB13212424): the window then opens behind the frontmost app.
    /// The old call still activates the app, and orderFrontRegardless shows the window even if it does not
    func showInFront() {
        window?.collectionBehavior.insert(.moveToActiveSpace)
        showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }
}

/// Return after the external settings window closes, without overriding a user's app switch.
struct KeyboardSettingsReturnState {
    enum Action { case wait, restore, cancel }
    private var sawWindow = false
    private var sawActive = false
    private var inactiveSince: TimeInterval?
    private var started: TimeInterval?

    mutating func update(originVisible: Bool, terminated: Bool, active: Bool,
                         hasWindows: Bool?, now: TimeInterval) -> Action {
        guard originVisible else { return .cancel }
        if terminated { return .restore }
        if started == nil { started = now }
        if hasWindows == true { sawWindow = true }
        if hasWindows == false && sawWindow { return .restore }
        if active {
            sawActive = true
            inactiveSince = nil
        } else if sawActive {
            if inactiveSince == nil { inactiveSince = now }
            //A closing animation can briefly leave an inactive window in AXWindows.
            if now - (inactiveSince ?? now) >= 0.75 { return .cancel }
        }
        if !sawWindow && now - (started ?? now) >= 5 { return .cancel }
        return .wait
    }
}

@MainActor final class KeyboardSettingsHandoff {
    static let shared = KeyboardSettingsHandoff()
    private weak var origin: NSWindow?
    private var destination: NSRunningApplication?
    private var timer: Timer?
    private var state = KeyboardSettingsReturnState()
    private var generation = 0

    func open(from window: NSWindow?) {
        cancel()
        origin = window
        let request = generation
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!
        NSWorkspace.shared.open(url, configuration: configuration) { [weak self] application, error in
            DispatchQueue.main.async {
                guard let self = self, self.generation == request else { return }
                guard error == nil, let application = application, self.origin?.isVisible == true else {
                    self.cancel(); return
                }
                self.destination = application
                VKLogger.log("opened Keyboard settings; tracking return to ViKey", category: "settings")
                let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
                    DispatchQueue.main.async { self?.poll() }
                }
                self.timer = timer
                RunLoop.main.add(timer, forMode: .common)
                self.poll()
            }
        }
    }

    private func poll() {
        guard let window = origin, let application = destination else { cancel(); return }
        let hasWindows: Bool?
        if application.isTerminated {
            hasWindows = false
        } else {
            let element = AXUIElementCreateApplication(application.processIdentifier)
            AXUIElementSetMessagingTimeout(element, 0.05)
            var value: CFTypeRef?
            let result = AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &value)
            hasWindows = result == .success ? (value as? [AXUIElement]).map { !$0.isEmpty } : nil
        }
        switch state.update(originVisible: window.isVisible && !window.isMiniaturized,
                            terminated: application.isTerminated, active: application.isActive,
                            hasWindows: hasWindows, now: Date.timeIntervalSinceReferenceDate) {
        case .wait: break
        case .cancel:
            VKLogger.log("cancelled Keyboard settings return", category: "settings")
            cancel()
        case .restore:
            cancel()
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
            VKLogger.log("Keyboard settings closed; restored ViKey settings window", category: "settings")
        }
    }

    private func cancel() {
        generation += 1
        timer?.invalidate(); timer = nil
        origin = nil; destination = nil
        state = KeyboardSettingsReturnState()
    }
}

@objc final class SettingsWindowController: NSWindowController {
    /// posted when settings change outside the settings window (menu bar, smart switch,...)
    @objc static let settingsDidChangeNotification = Notification.Name("OpenKeySettingsDidChange")

    @objc static let aboutTab = 6

    private let model = SettingsModel()
    private let apps = AppsModel()
    private let tabs = NSTabViewController()

    @objc convenience init() {
        self.init(window: nil)

        tabs.tabStyle = .toolbar
        addTab(TypingSettingsView(model: model), title: "Bộ gõ", symbol: "keyboard")
        addTab(SpellingSettingsView(model: model), title: "Chính tả", symbol: "textformat.abc")
        addTab(MacroSettingsView(model: model), title: "Gõ tắt", symbol: "text.badge.plus")
        addTab(AppsSettingsView(apps: apps, model: model), title: "Ứng dụng", symbol: "square.grid.2x2")
        addTab(TypingToolsSettingsView(preferences: .shared), title: "Trợ lý gõ", symbol: "wand.and.stars")
        addTab(SystemSettingsView(model: model), title: "Hệ thống", symbol: "gearshape")
        addTab(AboutSettingsView(), title: "Giới thiệu", symbol: "info.circle")

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        window.center()
        self.window = window
    }

    private func addTab<Content: View>(_ view: Content, title: String, symbol: String) {
        let controller = NSHostingController(rootView: view)
        controller.title = title
        //the window takes the height of the selected tab
        controller.sizingOptions = .preferredContentSize
        let item = NSTabViewItem(viewController: controller)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        tabs.addTabViewItem(item)
    }

    @objc func show(tab: Int) {
        tabs.selectedTabViewItemIndex = tab
        show()
    }

    @objc func show() {
        model.reload()
        apps.reload(recheckUninstalled: true)
        showInFront()
    }
}
