import AppKit
import ApplicationServices
import SwiftUI

/// A captured field is rechecked after returning from the palette. We never send
/// Delete/Select-All blindly to whatever application happens to have focus later.
struct AssistTextTarget {
    let application: NSRunningApplication
    let element: AXUIElement
    let originalValue: String?
    let originalSelection: NSRange
    let replacementRange: NSRange
    let source: String
    let caretBounds: CGRect?

    static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
    }
    static func range(_ element: AXUIElement) -> NSRange? {
        guard let value = attribute(element, kAXSelectedTextRangeAttribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range), range.location >= 0, range.length >= 0 else { return nil }
        return NSRange(location: range.location, length: range.length)
    }
    static func capture(reconvert: Bool) -> AssistTextTarget? {
        guard !VKTypingTools.secureInputEnabled(), AXIsProcessTrusted() else { return nil }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.15)
        guard let value = attribute(system, kAXFocusedUIElementAttribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let element = value as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.15)
        let subrole = attribute(element, kAXSubroleAttribute) as? String
        guard subrole != kAXSecureTextFieldSubrole, let selected = range(element) else { return nil }
        var pid: pid_t = 0; AXUIElementGetPid(element, &pid)
        guard let app = NSRunningApplication(processIdentifier: pid), app.bundleIdentifier != "com.hkvn.vikey" else { return nil }
        let whole = attribute(element, kAXValueAttribute) as? String
        //Bounds and exact snapshot comparisons keep replacements safe if the document changes.
        guard whole.map({ $0.utf16.count <= 200_000 }) ?? true else { return nil }
        var replacement = selected, source = attribute(element, kAXSelectedTextAttribute) as? String ?? ""
        if let whole = whole {
            let ns = whole as NSString
            guard selected.location <= ns.length, selected.length <= ns.length-selected.location else { return nil }
            if selected.length > 0 { source = ns.substring(with: selected) }
            else if reconvert {
                //The previous word can be followed by spaces; the spaces stay in place.
                let before = ns.substring(to: selected.location)
                let regex = try! NSRegularExpression(pattern: "[\\p{L}\\p{N}_]+(?=[ \\t]*$)")
                if let match = regex.firstMatch(in: before, range: NSRange(location: 0, length: (before as NSString).length)) {
                    replacement = match.range; source = ns.substring(with: replacement)
                }
            }
        } else if selected.length == 0 || source.isEmpty { return nil }
        guard source.utf16.count <= 2000 else { return nil }
        var cfRange = CFRange(location: selected.location, length: selected.length)
        var bounds: CGRect?
        if let parameter = AXValueCreate(.cfRange, &cfRange) {
            var result: CFTypeRef?
            if AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, parameter, &result) == .success,
               let value = result, CFGetTypeID(value) == AXValueGetTypeID() {
                var rect = CGRect.zero
                if AXValueGetValue(value as! AXValue, .cgRect, &rect) { bounds = rect }
            }
        }
        return AssistTextTarget(application: app, element: element, originalValue: whole,
            originalSelection: selected, replacementRange: reconvert ? replacement : selected,
            source: source, caretBounds: bounds)
    }
    static func snapshotMatches(originalValue: String?, currentValue: String?, originalRange: NSRange, currentRange: NSRange?) -> Bool {
        guard currentRange == originalRange else { return false }
        if let originalValue = originalValue { return originalValue == currentValue }
        return true
    }
    func replace(with text: String, completion: @escaping (Bool) -> Void) {
        guard !VKTypingTools.secureInputEnabled(), !application.isTerminated, text.utf16.count <= 8192 else { completion(false); return }
        application.activate(options: .activateIgnoringOtherApps)
        attempt(text, remaining: 12, completion: completion)
    }
    private func attempt(_ text: String, remaining: Int, completion: @escaping (Bool) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            guard !VKTypingTools.secureInputEnabled(), !self.application.isTerminated else { completion(false); return }
            let system = AXUIElementCreateSystemWide(); AXUIElementSetMessagingTimeout(system, 0.15)
            guard let focused = Self.attribute(system, kAXFocusedUIElementAttribute), CFGetTypeID(focused) == AXUIElementGetTypeID(),
                  CFEqual(focused, self.element) else {
                if remaining > 0 { self.attempt(text, remaining: remaining-1, completion: completion) } else { completion(false) }
                return
            }
            guard Self.snapshotMatches(originalValue: self.originalValue, currentValue: Self.attribute(self.element, kAXValueAttribute) as? String,
                originalRange: self.originalSelection, currentRange: Self.range(self.element)),
                Self.attribute(self.element, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole else { completion(false); return }
            //If the app exposes only selected text, compare that instead of trusting the range alone.
            if self.originalValue == nil, self.originalSelection.length > 0,
               Self.attribute(self.element, kAXSelectedTextAttribute) as? String != self.source { completion(false); return }
            var range = CFRange(location: self.replacementRange.location, length: self.replacementRange.length)
            guard let value = AXValueCreate(.cfRange, &range),
                  AXUIElementSetAttributeValue(self.element, kAXSelectedTextRangeAttribute as CFString, value) == .success,
                  Self.range(self.element) == self.replacementRange else { completion(false); return }
            var settable = DarwinBoolean(false)
            let canSetText = AXUIElementIsAttributeSettable(self.element, kAXSelectedTextAttribute as CFString, &settable) == .success && settable.boolValue
            //A timed-out setter may already have applied the edit. Never follow it with a second insertion.
            let inserted = canSetText
                ? AXUIElementSetAttributeValue(self.element, kAXSelectedTextAttribute as CFString, text as CFString) == .success
                : VKTypingTools.insertText(text, processIdentifier: self.application.processIdentifier)
            if inserted { VKTypingTools.resetSession() }
            else {
                var saved = CFRange(location: self.originalSelection.location, length: self.originalSelection.length)
                if let restore = AXValueCreate(.cfRange, &saved) { AXUIElementSetAttributeValue(self.element, kAXSelectedTextRangeAttribute as CFString, restore) }
            }
            completion(inserted)
        }
    }
}

final class TypingToolsModel: ObservableObject {
    @Published var query = "" { didSet { refresh() } }
    @Published var results: [AssistCandidate] = []
    @Published var selection = 0
    @Published var message = ""
    var target: AssistTextTarget?
    var originalSource = ""
    var terms: [UserTerm] = []
    var selected: AssistCandidate? { results.indices.contains(selection) ? results[selection] : nil }

    func refresh() {
        selection = 0
        var candidates: [AssistCandidate] = []
        let currentType = (0...3).contains(Int(vInputType)) ? Int(vInputType) : 0
        for type in [currentType, currentType == 1 ? 0 : 1] {
            let text = VKTypingTools.reconvert(query, inputType: type)
            if text != query && !candidates.contains(where: { $0.text == text }) {
                candidates.append(AssistCandidate(text: text, detail: "Gõ lại bằng \(SettingsModel.inputTypes[type])"))
            }
        }
        candidates += VietnameseSuggestions.candidates(for: query, terms: terms, app: target?.application.bundleIdentifier ?? "")
        let plain = query.folding(options: .diacriticInsensitive, locale: Locale(identifier: "vi_VN"))
            .replacingOccurrences(of: "đ", with: "d").replacingOccurrences(of: "Đ", with: "D")
        if plain != query { candidates.append(AssistCandidate(text: plain, detail: "Bỏ dấu")) }
        var seen = Set<String>()
        results = candidates.filter { seen.insert($0.text).inserted }
    }
}

struct TypingToolsView: View {
    @ObservedObject var model: TypingToolsModel
    var insert: () -> Void
    var cancel: () -> Void
    var undo: (() -> Void)?
    @FocusState private var focused: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "text.badge.checkmark")
                Text("Sửa chữ đã gõ").font(.headline)
                Spacer()
                if let undo = undo { Button("Hoàn tác lần chèn trước", action: undo).font(.caption) }
            }
            TextField("Nội dung cần sửa", text: $model.query)
                .textFieldStyle(.roundedBorder).focused($focused).onSubmit(insert)
            if !model.originalSource.isEmpty {
                Text("Đang thay: \(model.originalSource)").font(.caption).foregroundColor(.secondary).lineLimit(2)
            }
            if model.results.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Chưa có gợi ý phù hợp. Bạn có thể sửa nội dung bên trên và chèn bản sửa.")
                        .foregroundColor(.secondary)

                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(model.results.enumerated()), id: \.element.id) { index, item in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.text).lineLimit(3).frame(maxWidth: .infinity, alignment: .leading)
                                    Text(item.detail).font(.caption).foregroundColor(.secondary)
                                }.padding(8).background(model.selection == index ? Color.accentColor.opacity(0.15) : .clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 6)).contentShape(Rectangle())
                                    .onTapGesture(count: 2) { model.selection = index; insert() }
                                    .onTapGesture { model.selection = index }.id(index)
                            }
                        }
                    }.onChange(of: model.selection) { proxy.scrollTo($0) }
                }
            }
            if !model.message.isEmpty { Text(model.message).font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Button("Đóng", action: cancel).keyboardShortcut(.cancelAction)
                if model.selected != nil {
                    Button("Ghi nhớ gợi ý") {
                        if let selected = model.selected {
                            TypingToolsPreferences.shared.save(text: model.query, replacement: selected.text, bundleID: model.target?.application.bundleIdentifier ?? "")
                            model.message = "Đã lưu vào từ điển của ứng dụng này."
                        }
                    }
                }
                Spacer()
                Button("Sao chép") {
                    let text = TypingToolsController.output(model)
                    guard !text.isEmpty else { model.message = "Nhập nội dung hoặc chọn gợi ý để sao chép."; return }
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                }.disabled(model.selected == nil && model.query.isEmpty)
                Button("Chèn", action: insert).keyboardShortcut(.defaultAction)
                    .disabled(model.target == nil || (model.selected == nil && model.query.isEmpty))
            }
            Text("↑ ↓ chọn · Enter chèn · Esc đóng · Hãy đọc lại gợi ý trước khi chèn")
                .font(.caption).foregroundColor(.secondary)
        }.padding(16).frame(width: 590, height: 480)
            .background(Color(nsColor: .windowBackgroundColor)).onAppear { focused = true }
    }
}

@objc final class TypingToolsController: NSObject {
    private static let shared = TypingToolsController()
    private var panel: NSPanel?
    private var monitor: Any?
    private var model = TypingToolsModel()
    private var undoTarget: AssistTextTarget?
    private var undoText = ""
    private var hud: NSPanel?
    private var hudVersion = 0
    private var sourceApplication: NSRunningApplication?
    @objc static func showReconversion() { shared.show() }
    @objc static func showMode(_ text: String) { shared.mode(text) }
    @objc static func restoreDefaults() {
        let defaults = UserDefaults.standard
        AssistShortcut.allCases.forEach { defaults.removeObject(forKey: $0.key) }
        defaults.removeObject(forKey: "AssistRecognizeIdentifiers")
        defaults.removeObject(forKey: "AssistPreserveTerms")
        TypingToolsPreferences.shared.reload(); VKTypingTools.reloadSettings()
    }
    static func output(_ model: TypingToolsModel) -> String {
        model.selected?.text ?? model.query
    }
    private func show() {
        guard !VKTypingTools.secureInputEnabled() else { NSSound.beep(); return }
        sourceApplication = NSWorkspace.shared.frontmostApplication
        let target = AssistTextTarget.capture(reconvert: true)
        model = TypingToolsModel(); model.target = target
        model.terms = TypingToolsPreferences.shared.terms
        model.originalSource = target?.source ?? ""
        model.query = model.originalSource
        if target == nil { model.message = "Ứng dụng chưa cung cấp vị trí nhập qua Accessibility. Bạn vẫn có thể nhập nội dung và sao chép kết quả." }
        else { model.message = "Chèn vào \(target?.application.localizedName ?? "ứng dụng") · Chỉ thay khi ô nhập và vị trí con trỏ còn khớp." }
        let panel = self.panel ?? NSPanel(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        panel.title = "ViKey"; panel.titleVisibility = .hidden; panel.titlebarAppearsTransparent = true
        panel.level = .floating; panel.isReleasedWhenClosed = false; panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = true
        panel.contentView = NSHostingView(rootView: TypingToolsView(model: model, insert: { [weak self] in self?.insert() },
            cancel: { [weak self] in self?.close() }, undo: undoTarget == nil ? nil : { [weak self] in self?.undo() }))
        panel.setContentSize(NSSize(width: 590, height: 480)); self.panel = panel
        position(panel, bounds: target?.caretBounds)
        installMonitor()
        NSApp.activate(ignoringOtherApps: true); panel.makeKeyAndOrderFront(nil); panel.orderFrontRegardless()
    }
    private func position(_ panel: NSPanel, bounds: CGRect?) {
        var point = NSEvent.mouseLocation
        if let bounds = bounds, !bounds.isEmpty { point = NSPoint(x: bounds.minX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - bounds.maxY) }
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { panel.center(); return }
        let size = panel.frame.size
        let below = point.y-size.height-8
        let y = below >= frame.minY ? below : point.y+24
        panel.setFrameOrigin(NSPoint(x: max(frame.minX, min(point.x, frame.maxX-size.width)), y: max(frame.minY, min(y, frame.maxY-size.height))))
    }
    private func installMonitor() {
        if let monitor = monitor { NSEvent.removeMonitor(monitor) }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, self.panel?.isKeyWindow == true else { return event }
            if event.keyCode == 53 { self.close(); return nil }
            if (event.keyCode == 125 || event.keyCode == 126) && !self.model.results.isEmpty {
                self.model.selection = (self.model.selection + (event.keyCode == 125 ? 1 : -1) + self.model.results.count) % self.model.results.count
                return nil
            }
            return event
        }
    }
    private func close(restoreFocus: Bool = true) {
        panel?.orderOut(nil)
        if let monitor = monitor { NSEvent.removeMonitor(monitor) }; monitor = nil
        if restoreFocus, let source = sourceApplication, !source.isTerminated, source.bundleIdentifier != Bundle.main.bundleIdentifier {
            source.activate(options: .activateIgnoringOtherApps)
        }
    }
    private func insert() {
        guard let target = model.target else { NSSound.beep(); return }
        let output = Self.output(model)
        guard !output.isEmpty else { model.message = "Nhập nội dung hoặc chọn gợi ý để chèn."; return }
        guard output.utf16.count <= 8192 else { model.message = "Nội dung dài hơn 8.192 ký tự. Hãy dùng Sao chép rồi dán vào ứng dụng."; return }
        close(restoreFocus: false)
        target.replace(with: output) { [weak self] success in
            guard let self = self else { return }
            if !success { self.failed("Chưa chèn: ô nhập, nội dung hoặc con trỏ đã thay đổi. Hãy đặt con trỏ lại rồi mở bảng, hoặc sao chép kết quả."); return }
            self.undoTarget = nil
            //Capture the committed value after apps have processed synthetic Unicode events.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                guard let after = AssistTextTarget.capture(reconvert: false), CFEqual(after.element, target.element),
                      let whole = after.originalValue else { return }
                let range = NSRange(location: target.replacementRange.location, length: output.utf16.count)
                let ns = whole as NSString
                guard range.location <= ns.length, range.length <= ns.length-range.location, ns.substring(with: range) == output else { return }
                self.undoTarget = AssistTextTarget(application: after.application, element: after.element, originalValue: after.originalValue,
                    originalSelection: after.originalSelection, replacementRange: range, source: output, caretBounds: after.caretBounds)
                if let original = target.originalValue { self.undoText = (original as NSString).substring(with: target.replacementRange) }
                else { self.undoText = target.source }
            }
        }
    }
    private func undo() {
        guard let target = undoTarget else { return }
        close(restoreFocus: false); undoTarget = nil
        target.replace(with: undoText) { [weak self] success in
            if !success { self?.failed("Không thể hoàn tác vì nội dung hoặc con trỏ đã thay đổi.") }
        }
    }
    private func failed(_ message: String) {
        model.message = message; panel?.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); installMonitor()
    }
    private func mode(_ text: String) {
        hudVersion += 1; let version = hudVersion
        let panel = hud ?? NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        panel.level = .statusBar; panel.isOpaque = false; panel.backgroundColor = .clear; panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: Text(text).font(.headline).padding(14).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)))
        panel.setContentSize(NSSize(width: text.count > 20 ? 380 : 150, height: 50))
        if let screen = NSScreen.main { panel.setFrameOrigin(NSPoint(x: screen.visibleFrame.midX-panel.frame.width/2, y: screen.visibleFrame.minY+80)) }
        hud = panel; panel.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in if self?.hudVersion == version { panel.orderOut(nil) } }
    }
}
