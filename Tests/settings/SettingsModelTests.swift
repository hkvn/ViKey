//
//  SettingsModelTests.swift
//  ViKey
//
//  The settings model must save the same values as the old settings window did.
//  Run with scripts/run-tests.sh
//

import Foundation
import AppKit

var checks = 0
var failures = 0

func check(_ name: String, _ ok: Bool) {
    checks += 1
    if !ok {
        failures += 1
        print("FAIL  \(name)")
    }
}

@main
struct SettingsModelTests {
    static func main() {
        let suiteName = "vikey.settings.tests"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        MacroFunctions.installResolver()
        testStatusIcons()

        //same start state as the engine
        defaults.set(1, forKey: "Spelling")
        vCheckSpelling = 1
        vSwitchKeyStatus = 0
        let model = SettingsModel(defaults: defaults)

        check("automatic switching is opt-in", !model[.autoSwitchSecureInput])
        let initialLanguage = model.language
        let initialShortcut = model.mechanismKey
        model.binding(.autoSwitchSecureInput).wrappedValue = true
        let reloaded = SettingsModel(defaults: defaults)
        check("automatic switching survives reload", reloaded[.autoSwitchSecureInput])
        check("does not change language or shortcut", reloaded.language == initialLanguage && reloaded.mechanismKey == initialShortcut)
        model.binding(.autoSwitchSecureInput).wrappedValue = false
        check("automatic switching can be disabled", !defaults.bool(forKey: "AutoSwitchSecureInput"))
        testAutomaticInputSwitch()

        let mechanism = MechanismShortcut(defaults: defaults)
        check("default mechanism shortcut is Control Option I", mechanism.registration == 0x69000322 && mechanism.title == "⌃⌥I")
        model.mechanismKeyBinding.wrappedValue = 0x76000309
        check("conflict with Vietnamese shortcut is rejected", MechanismShortcut(defaults: defaults).registration == 0 && model.mechanismWarning != nil)
        model.mechanismKeyBinding.wrappedValue = 0x7a000206
        check("conflict with default language switch", MechanismShortcut(defaults: defaults).warning != nil)
        model.mechanismKeyBinding.wrappedValue = 0x69000822
        check("shift and letters alone cannot hijack typing", MechanismShortcut(defaults: defaults).registration == 0)
        model.mechanismKeyBinding.wrappedValue = Int32(bitPattern: 0xFE0003FE)
        check("Delete disables the mechanism shortcut", MechanismShortcut(defaults: defaults).registration == 0 && model.mechanismWarning == nil)
        model.mechanismKeyBinding.wrappedValue = 0x69000522
        model.reload()
        check("custom mechanism shortcut persists independently", model.mechanismKey == 0x69000522 && vSwitchKeyStatus == 0)
        defaults.set(0x69000522, forKey: "convertToolHotKey")
        check("conflict with conversion shortcut is rejected", MechanismShortcut(defaults: defaults).registration == 0)
        defaults.removeObject(forKey: "convertToolHotKey")
        defaults.removeObject(forKey: MechanismShortcut.key)

        //hotkey, see Engine.h: low byte key code, 0x100 control, 0x200 option, 0x400 command, 0x800 shift, 0x8000 beep, high byte character
        model.switchKeyBinding(.option).wrappedValue = true
        model.setSwitchKey(keyCode: 6, character: 0x7A)
        check("option + z is 0x7A000206 (the default hotkey)", vSwitchKeyStatus == 0x7A000206)
        check("hotkey is saved", defaults.integer(forKey: "SwitchKeyStatus") == 0x7A000206)
        check("title of z is Z", model.switchKeyTitle == "Z")

        model.switchKeyBinding(.beep).wrappedValue = true
        check("beep sets 0x8000 and keeps the key", vSwitchKeyStatus & 0x8000 != 0 && vSwitchKeyStatus & 0xFF == 6)
        model.switchKeyBinding(.beep).wrappedValue = false
        check("beep off clears 0x8000", vSwitchKeyStatus & 0x8000 == 0)

        model.switchKeyBinding(.control).wrappedValue = true
        model.switchKeyBinding(.shift).wrappedValue = true
        model.setSwitchKey(keyCode: HotKey.noKey, character: HotKey.noKey)
        check("control + option + shift, no key is 0xFE000BFE", UInt32(bitPattern: vSwitchKeyStatus) == 0xFE000BFE)
        check("title of no key", model.switchKeyTitle == "Không")
        model.setSwitchKey(keyCode: 49, character: 49)
        check("space key", model.switchKeyTitle == "Space" && vSwitchKeyStatus & 0xFF == 49)

        let savedShortcut = vSwitchKeyStatus
        check("Fn switching is opt-in", !model[.switchWithFn])
        model.binding(.switchWithFn).wrappedValue = true
        check("Fn switching is saved", defaults.bool(forKey: "SwitchWithFn") && model[.switchWithFn])
        check("Fn switching keeps the existing shortcut", vSwitchKeyStatus == savedShortcut)
        check("Fn switching survives settings reload", SettingsModel(defaults: defaults)[.switchWithFn])
        model.binding(.switchWithFn).wrappedValue = false
        check("Fn switching can be disabled", !defaults.bool(forKey: "SwitchWithFn") && !model[.switchWithFn])
        testFnConflicts(defaults: defaults)
        testKeyboardSettingsReturn()

        //"check update on startup" is saved inverted as DontCheckUpdate
        model.binding(.checkUpdateOnStartup).wrappedValue = false
        check("check update off saves DontCheckUpdate = 1", defaults.integer(forKey: "DontCheckUpdate") == 1)
        model.binding(.checkUpdateOnStartup).wrappedValue = true
        check("check update on saves DontCheckUpdate = 0", defaults.integer(forKey: "DontCheckUpdate") == 0)

        //a normal option is saved and applied to the engine
        model.binding(.checkSpelling).wrappedValue = false
        check("spelling off", defaults.integer(forKey: "Spelling") == 0 && vCheckSpelling == 0)
        model.binding(.checkSpelling).wrappedValue = true
        check("spelling on", defaults.integer(forKey: "Spelling") == 1 && vCheckSpelling == 1)
        model.binding(.quickTelex).wrappedValue = true
        check("quick telex on", defaults.integer(forKey: "QuickTelex") == 1 && vQuickTelex == 1)

        //reload reads saved values but does not apply them
        defaults.set(0, forKey: "Spelling")
        model.reload()
        check("reload reads the saved value", model[.checkSpelling] == false)
        check("reload does not change the engine", vCheckSpelling == 1)

        //per-app memory, status bit 0: Vietnamese, other bits: code table
        VKAppMemory.removeAllApps()
        VKAppMemory.setStatus(1, forApp: "com.apple.TextEdit")
        let apps = AppsModel()
        check("remembered app is listed", apps.rememberedApps.map(\.bundleId) == ["com.apple.TextEdit"])
        func waitForLookup() {
            let timeout = Date().addingTimeInterval(5)
            while apps.isLoading && Date() < timeout {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
        }
        waitForLookup()
        check("app name is looked up in the background", !apps.isLoading && apps.rememberedApps.first?.name != "com.apple.TextEdit"
              && apps.rememberedApps.first?.isInstalled == true)
        VKAppMemory.setStatus(1, forApp: "com.example.removed")
        apps.reload()
        waitForLookup()
        check("app which is not installed", apps.uninstalledApps.map(\.bundleId) == ["com.example.removed"])
        apps.forgetUninstalledApps()
        check("forget apps which are not installed", apps.rememberedApps.map(\.bundleId) == ["com.apple.TextEdit"])
        check("app mode is Vietnamese", apps.languageBinding(for: "com.apple.TextEdit").wrappedValue == 1)
        apps.codeTableBinding(for: "com.apple.TextEdit").wrappedValue = 2
        check("code table keeps the mode", VKAppMemory.allApps()["com.apple.TextEdit"]?.intValue == 1 | 2 << 1)
        apps.languageBinding(for: "com.apple.TextEdit").wrappedValue = 0
        check("mode keeps the code table", VKAppMemory.allApps()["com.apple.TextEdit"]?.intValue == 2 << 1)
        VKAppMemory.setStatus(0 | 2 << 1, forApp: "com.apple.TextEdit") //smart switch changes it while the list is shown
        apps.codeTableBinding(for: "com.apple.TextEdit").wrappedValue = 1
        check("a change starts from the status in the engine", VKAppMemory.status(forApp: "com.apple.TextEdit") == 1 << 1)
        apps.forget("com.apple.TextEdit")
        check("forgotten app", apps.rememberedApps.isEmpty && VKAppMemory.allApps().isEmpty)

        //hotkey helper shared with the convert tool
        check("hotkey with no key and no modifier", HotKey.title(of: Int32(bitPattern: 0xFE0000FE)) == "Không")
        check("hotkey never set", HotKey.title(of: 0) == "Không")
        check("the key 1 is not Space", HotKey.title(of: Int32(0x31 << 24 | 0x0B00 | 18)) == "1")
        check("hotkey option flag", HotKey.with(.option, on: true, in: 0) == 0x200 && HotKey.with(.option, on: false, in: 0x200) == 0)

        testMacroFile()
        testMacroSync(defaults: defaults)
        testMergeRules()
        testSecureInputObservation()
        testTypingTools(defaults: defaults)
        testUnifiedMacros()

        defaults.removePersistentDomain(forName: suiteName)
        print("settings: \(checks) checks, \(failures) failures")
        exit(failures == 0 ? 0 : 1)
    }

    static func testKeyboardSettingsReturn() {
        var state = KeyboardSettingsReturnState()
        check("Keyboard settings waits while its first window opens", state.update(originVisible: true, terminated: false, active: true, hasWindows: false, now: 0) == .wait)
        check("Keyboard settings remains in front while open", state.update(originVisible: true, terminated: false, active: true, hasWindows: true, now: 1) == .wait)
        check("Closing the external settings window restores ViKey", state.update(originVisible: true, terminated: false, active: false, hasWindows: false, now: 2) == .restore)
        state = KeyboardSettingsReturnState()
        check("Terminating System Settings restores ViKey", state.update(originVisible: true, terminated: true, active: false, hasWindows: false, now: 0) == .restore)
        state = KeyboardSettingsReturnState()
        _ = state.update(originVisible: true, terminated: false, active: true, hasWindows: true, now: 0)
        check("Keyboard settings allows its closing animation to finish", state.update(originVisible: true, terminated: false, active: false, hasWindows: true, now: 1) == .wait)
        check("A window disappearing after the animation restores ViKey", state.update(originVisible: true, terminated: false, active: false, hasWindows: false, now: 1.5) == .restore)
        state = KeyboardSettingsReturnState()
        _ = state.update(originVisible: true, terminated: false, active: true, hasWindows: true, now: 0)
        _ = state.update(originVisible: true, terminated: false, active: false, hasWindows: true, now: 1)
        check("Switching to another app cancels the return", state.update(originVisible: true, terminated: false, active: false, hasWindows: true, now: 2) == .cancel)
        state = KeyboardSettingsReturnState()
        _ = state.update(originVisible: true, terminated: false, active: true, hasWindows: true, now: 0)
        check("Closing ViKey itself cancels the return", state.update(originVisible: false, terminated: true, active: false, hasWindows: false, now: 1) == .cancel)
        state = KeyboardSettingsReturnState()
        _ = state.update(originVisible: true, terminated: false, active: true, hasWindows: true, now: 0)
        check("An AX error is not treated as a closed window", state.update(originVisible: true, terminated: false, active: true, hasWindows: nil, now: 1) == .wait)
        state = KeyboardSettingsReturnState()
        _ = state.update(originVisible: true, terminated: false, active: false, hasWindows: false, now: 0)
        check("A handoff that never opens a window times out", state.update(originVisible: true, terminated: false, active: false, hasWindows: false, now: 6) == .cancel)
    }

    static func testFnConflicts(defaults: UserDefaults) {
        let disabledFn: [[String: NSNumber]] = [["HIDKeyboardModifierMappingSrc": 0xFF00000003,
                                               "HIDKeyboardModifierMappingDst": 0x700000000]]
        check("Fn mapped to No Action must not be reported as available", FnSystemAction(savedValue: 0, modifierMappings: disabledFn).needsAttention)
        check("Fn No Action is identified precisely", FnSystemAction(savedValue: 0, modifierMappings: disabledFn) == .modifierDisabled)
        check("Fn No Action is detected without a saved Fn action", FnSystemAction(savedValue: nil, modifierMappings: disabledFn) == .modifierDisabled)
        let globeToFn: [[String: NSNumber]] = [["HIDKeyboardModifierMappingSrc": 0xFF0100000003, "HIDKeyboardModifierMappingDst": 0xFF00000003]]
        check("Globe mapped to legacy Fn remains available", FnSystemAction(savedValue: 0, modifierMappings: globeToFn) == .doNothing)
        let globeDisabled: [[String: NSNumber]] = [["HIDKeyboardModifierMappingSrc": 0xFF0100000003, "HIDKeyboardModifierMappingDst": 0x700000000]]
        check("Globe No Action is detected", FnSystemAction(savedValue: 0, modifierMappings: globeDisabled) == .modifierDisabled)
        let fnToControl: [[String: NSNumber]] = [["HIDKeyboardModifierMappingSrc": 0xFF00000003, "HIDKeyboardModifierMappingDst": 0x7000000E0]]
        check("Fn remapped to another modifier is detected", FnSystemAction(savedValue: 0, modifierMappings: fnToControl) == .modifierRemapped)
        let otherKey: [[String: NSNumber]] = [["HIDKeyboardModifierMappingSrc": 0x7000000E3, "HIDKeyboardModifierMappingDst": 0x7000000E2]]
        check("Other modifier remaps do not warn about Fn", FnSystemAction(savedValue: 0, modifierMappings: otherKey) == .doNothing)
        check("Disabled Fn warning distinguishes Modifier Keys", FnSystemAction.modifierDisabled.warningMessage.contains("Modifier Keys") && FnSystemAction.modifierDisabled.warningMessage.contains("Do Nothing"))
        check("Fn missing system preference is unknown", FnSystemAction(savedValue: nil) == .unknown)
        check("Fn unsupported system action is unknown", FnSystemAction(savedValue: 99) == .unknown)
        check("Fn invalid negative system action is unknown", FnSystemAction(savedValue: -2) == .unknown)
        for (raw, action) in [(0, FnSystemAction.doNothing), (1, .inputSource), (2, .emoji), (3, .dictation)] {
            check("Fn system action \(raw) is recognized", FnSystemAction(savedValue: raw) == action)
        }
        var action = FnSystemAction.doNothing
        let model = SettingsModel(defaults: defaults, readFnSystemAction: { action })
        model.binding(.switchWithFn).wrappedValue = true
        check("Fn Do Nothing has no warning or alert", model.fnWarning == nil && model.fnConflictAlert == nil)
        model.binding(.switchWithFn).wrappedValue = false
        for conflict in [FnSystemAction.inputSource, .emoji, .dictation, .unknown, .modifierDisabled, .modifierRemapped] {
            action = conflict
            model.refreshFnSystemAction()
            check("Fn disabled does not warn for \(conflict)", model.fnWarning == nil && model.fnConflictAlert == nil)
            model.binding(.switchWithFn).wrappedValue = true
            check("Fn enabling presents \(conflict) immediately", model.fnWarning == conflict && model.fnConflictAlert == conflict)
            check("Fn warning explains how to fix \(conflict)", conflict.warningMessage.contains("Do Nothing"))
            model.fnConflictAlert = nil
            model.refreshFnSystemAction()
            check("Fn dismissed alert is not repeated for unchanged \(conflict)", model.fnConflictAlert == nil && model.fnWarning == conflict)
            model.binding(.switchWithFn).wrappedValue = false
            check("Fn disabling clears \(conflict) warning", model.fnWarning == nil && model.fnConflictAlert == nil)
        }
        action = .inputSource
        model.binding(.switchWithFn).wrappedValue = true
        model.fnConflictAlert = nil
        action = .doNothing
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        check("Fn warning clears when returning after a system fix", model.fnWarning == nil && model.fnConflictAlert == nil)
        action = .emoji
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        check("Fn newly conflicting system action alerts on return", model.fnWarning == .emoji && model.fnConflictAlert == .emoji)
        model.binding(.switchWithFn).wrappedValue = false
        check("Fn disabling also dismisses a pending alert", model.fnConflictAlert == nil)
        check("Fn unknown message does not claim a confirmed conflict", FnSystemAction.unknown.warningTitle.contains("Chưa xác định"))
    }

    static func testTypingTools(defaults: UserDefaults) {
        defaults.set(0x31000331, forKey: "AssistHotKey.tools")
        let preferences = TypingToolsPreferences(defaults: defaults)
        check("assistant has four remaining shortcuts", preferences.shortcuts.count == 4)
        check("removed shortcut is ignored even when saved", !preferences.shortcuts.keys.contains { $0.rawValue == "tools" })
        check("English and Vietnamese have different fixed shortcuts", preferences.shortcuts[.english] != preferences.shortcuts[.vietnamese])
        preferences.save(text: "Notion", replacement: "", bundleID: "")
        preferences.save(text: "nguyn", replacement: "Nguyễn", bundleID: "com.example.editor")
        preferences.save(text: "nguyn", replacement: "Nguyên", bundleID: "com.example.editor")
        check("term edits replace matching scope", preferences.terms.count == 2)
        check("literal terms sent to keyboard omit correction entries", (defaults.array(forKey: "AssistLiteralTerms") as? [[String: String]])?.count == 1)
        let reloaded = TypingToolsPreferences(defaults: defaults)
        check("personal dictionary survives reload", reloaded.terms == preferences.terms)
        check("custom corrections respect application", VietnameseSuggestions.candidates(for: "nguyn", terms: reloaded.terms, app: "com.example.editor").first?.text == "Nguyên")
        check("custom corrections do not leak to other app", !VietnameseSuggestions.candidates(for: "nguyn", terms: reloaded.terms, app: "other").contains { $0.text == "Nguyên" })
        check("Vietnamese accent folding includes d stroke", VietnameseSuggestions.folded("ĐƯỜNG") == "duong")
        check("accent suggestions include sentence", VietnameseSuggestions.candidates(for: "toi dang go tieng viet", terms: [], app: "").contains { $0.text == "tôi đang gõ tiếng việt" })
        check("accent suggestions keep all caps", VietnameseSuggestions.candidates(for: "TIENG VIET", terms: [], app: "").contains { $0.text == "TIẾNG VIỆT" })
        check("on-demand word completion", VietnameseSuggestions.candidates(for: "ngu", terms: [], app: "").contains { $0.text == "người" && $0.detail == "Hoàn thành từ" })
        check("accent suggestions keep technical English", VietnameseSuggestions.candidates(for: "Notion tieng viet", terms: preferences.terms, app: "").contains { $0.text == "Notion tiếng việt" })
        check("fuzzy suggestions can fix missing letter", VietnameseSuggestions.candidates(for: "nguoii", terms: [], app: "").contains { $0.text == "người" })
        preferences.shortcut(.temporaryEnglish).wrappedValue = preferences.shortcuts[.reconvert]!
        check("shortcut conflict is visible", !preferences.conflicts.isEmpty)
        preferences.remove(Set(preferences.terms.map(\.id)))
        check("deleting user terms clears keyboard snapshot", preferences.terms.isEmpty && defaults.array(forKey: "AssistLiteralTerms")?.isEmpty == true)

        let tracker = VKLiteralTracker()
        for char in "Notion" { tracker.record(String(char), removed: 0, inserted: 1) }
        check("explicit terms match regardless of case", tracker.matchesTerms([["text": "notion", "app": ""]], app: "editor", recognizeIdentifiers: false))
        check("scoped literal terms respect app", !tracker.matchesTerms([["text": "Notion", "app": "other"]], app: "editor", recognizeIdentifiers: false))
        check("plain word is not assumed English", !tracker.matchesTerms([], app: "", recognizeIdentifiers: true))
        for token in ["user@example.com", "https://example.vn", "www.example.com", "SKU-123", "camelCase", "file_name", "abc/def", "main.swift"] {
            tracker.reset()
            for char in token { tracker.record(String(char), removed: 0, inserted: 1) }
            check("identifier recognized: \(token)", tracker.matchesTerms([], app: "", recognizeIdentifiers: true))
            check("identifier recognition is optional: \(token)", !tracker.matchesTerms([], app: "", recognizeIdentifiers: false))
        }
        tracker.reset(); tracker.record("s", removed: 1, inserted: 0)
        check("untracked replacement invalidates token", tracker.rawText.isEmpty && !tracker.matchesTerms([["text": "s", "app": ""]], app: "", recognizeIdentifiers: true))
        tracker.reset(); tracker.record(String(repeating: "a", count: 129), removed: 0, inserted: 129)
        tracker.record("Notion", removed: 0, inserted: 6)
        check("overflow cannot restart in middle of word", tracker.rawText.isEmpty)
        tracker.reset(); tracker.record("pas", removed: 0, inserted: 3); tracker.record("s", removed: 1, inserted: 0)
        check("tracker retains original keys and rendered length", tracker.rawText == "pass" && tracker.renderedCount == 2)
        tracker.reset(); check("tracker clears transient input", tracker.rawText.isEmpty && tracker.renderedCount == 0)

        let calculations: [(String, Double)] = [("1+2*3", 7), ("(1+2)*3", 9), ("2^3^2", 512), ("-2^2", -4), ("2^-3", 0.125), ("1250000*1.08", 1350000), ("10%*200", 20), ("12÷3", 4)]
        for (text, expected) in calculations { check("calculator \(text)", Arithmetic.evaluate(text).map { abs($0-expected) < 0.000001 } ?? false) }
        for text in ["", "1/0", "1+", "()", "2**3", "1..2", "1 2", "sqrt(4)", "1e309", String(repeating: "(", count: 100), "2^99999"] {
            check("calculator rejects \(text.prefix(20))", Arithmetic.evaluate(text) == nil)
        }
        let amounts: [(Int64, String)] = [(0,"không"), (5,"năm"), (15,"mười lăm"), (21,"hai mươi mốt"), (101,"một trăm lẻ một"), (1001,"một nghìn không trăm lẻ một"), (1250000,"một triệu hai trăm năm mươi nghìn"), (-5,"âm năm")]
        for (value, expected) in amounts { check("Vietnamese number \(value)", VietnameseNumber.words(value) == expected) }
        check("money command handles Int64 min safely", QuickTools.results("/tien -9223372036854775808").isEmpty)
        check("unicode supports emoji", QuickTools.results("/unicode U+1F600").first?.text == "😀")
        check("unicode refuses surrogate", QuickTools.results("/unicode D800").isEmpty)
        check("symbol lookup supports unaccented Vietnamese", QuickTools.results("/symbol trai tim").first?.text == "❤️")
        check("UUID command returns valid UUID", QuickTools.results("/uuid").first.map { UUID(uuidString: $0.text) != nil } ?? false)
        check("equals calculator shortcut", QuickTools.results("=2+2").first?.text == "4")
        let zone = TimeZone(secondsFromGMT: 7*3600)!
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 9, hour: 23, minute: 30))!
        check("date offset uses calendar days", QuickTools.results("/date +7", now: now, timeZone: zone).first?.text == "16/11/2026")
        check("date rejects impossible date", QuickTools.results("/date 2026-02-30", now: now, timeZone: zone).isEmpty)
        check("date rejects enormous offset", QuickTools.results("/date -9223372036854775808", now: now, timeZone: zone).isEmpty)
        check("time follows configured zone", QuickTools.results("/time", now: now, timeZone: zone).first?.text == "23:30")
        let dates: [(Int,Int,Int,Int,Int,Int,Bool)] = [(10,2,2024,1,1,2024,false), (29,1,2025,1,1,2025,false), (17,2,2026,1,1,2026,false), (22,3,2023,1,2,2023,true), (29,1,1968,1,1,1968,false), (21,3,2023,30,2,2023,false)]
        for (d,m,y,ld,lm,ly,leap) in dates {
            check("Vietnamese lunar \(d)/\(m)/\(y)", VietnameseLunarCalendar.convert(day:d, month:m, year:y) == .init(day:ld, month:lm, year:ly, leap:leap))
        }
        check("lunar range and invalid date rejected", VietnameseLunarCalendar.convert(day:30, month:2, year:2026) == nil && VietnameseLunarCalendar.convert(day:1, month:1, year:1800) == nil)
        check("explicit lunar dates use Vietnam zone even on other Macs", QuickTools.results("/amlich 2026-02-17", now: now, timeZone: TimeZone(secondsFromGMT: 14*3600)!).first?.text.hasPrefix("1/1/2026") == true)
        let expanded = MacroTemplates.expand("{date} {year} {clipboard}", clipboard: "literal {date}") ?? ""
        check("macro preview uses the engine's expansion", expanded == VKMacroStore.expand("{date} {year} {clipboard}", argument: nil, clipboard: "literal {date}"))
        check("clipboard is never recursively interpreted", expanded.hasSuffix("literal {date}"))
        check("stale caret invalidates insertion", !AssistTextTarget.snapshotMatches(originalValue: "abc", currentValue: "abc", originalRange: NSRange(location: 3, length: 0), currentRange: NSRange(location: 2, length: 0)))
        check("same caret with changed document invalidates insertion", !AssistTextTarget.snapshotMatches(originalValue: "abc", currentValue: "xyz", originalRange: NSRange(location: 3, length: 0), currentRange: NSRange(location: 3, length: 0)))
        check("unchanged selection accepts insertion", AssistTextTarget.snapshotMatches(originalValue: "abc", currentValue: "abc", originalRange: NSRange(location: 1, length: 1), currentRange: NSRange(location: 1, length: 1)))
    }

    static func testUnifiedMacros() {
        let cases: [(String, String?, String)] = [
            ("{calc:2+3}", nil, "5"), ("{calc:{arg}}", "2+3", "5"),
            ("{tien:{arg}}", "1250000", "một triệu hai trăm năm mươi nghìn đồng"),
            ("{number:{arg}}", "1250000.5", "1.250.000,5"),
            ("{unicode:{arg}}", "1F600", "😀"), ("{emoji:heart}", nil, "❤️"),
            ("{symbol:right}", nil, "→"), ("A {arg} B", "{uuid}", "A {uuid} B"),
            ("{date:2026-02-17|iso}", nil, "2026-02-17"),
            ("{lunar:2026-02-17}", nil, "1/1/2026 (Bính Ngọ)"),
            ("{amlich:2026-02-17}", nil, "1/1/2026 (Bính Ngọ)"),
            ("{calc:{clipboard}}", nil, "7"),
        ]
        for (content, arg, expected) in cases {
            check("unified macro \(content)", MacroTemplates.expand(content, argument: arg, clipboard: "1+2*3") == expected)
        }
        for content in ["{calc:1/0}", "{calc:{arg}}", "{tien:nope}", "{lunar:1800-01-01}", "{unicode:D800}", "{uuid:nope}"] {
            check("invalid macro leaves input unexpanded: \(content)", MacroTemplates.expand(content) == nil)
        }
        check("nested clipboard cannot inject a function", MacroTemplates.expand("{calc:{clipboard}}", clipboard: "{uuid}") == nil)
        check("UUID is generated when expanded", MacroTemplates.expand("{uuid}").flatMap(UUID.init(uuidString:)) != nil)
        check("two expansions produce different UUIDs", MacroTemplates.expand("{uuid}") != MacroTemplates.expand("{uuid}"))
        check("old unknown placeholders remain literal", MacroTemplates.expand("hello {unknown}") == "hello {unknown}")
        let correction = TypingToolsModel()
        correction.query = "chaof"
        check("correction works without a mode flag", correction.results.contains { $0.text == "chào" })
        check("correction output selects the current suggestion", TypingToolsController.output(correction) == correction.selected?.text)
        let zone = TimeZone(secondsFromGMT: 7*3600)!
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let date = calendar.date(from: DateComponents(year:2026, month:11, day:9, hour:23, minute:30))!
        check("date macro supports day offsets", MacroFunctions.resolve("date", argument: "+1", now: date, timeZone: zone) == "10/11/2026")
        check("time macro supports seconds", MacroFunctions.resolve("time", argument: "seconds", now: date, timeZone: zone) == "23:30:00")
        for sample in MacroTemplates.samples {
            check("starter macro can expand: \(sample.alias)", MacroTemplates.expand(sample.content, argument: sample.argument.isEmpty ? nil : sample.argument) != nil)
        }
        var background: String?
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global().async { background = MacroTemplates.expand("{calc:2+3}"); done.signal() }
        done.wait()
        check("macro functions run on keyboard thread", background == "5")
        VKMacroStore.addMacros([VKMacro(text: ";al", content: "My existing macro")], keepCurrent: false)
        MacroFunctions.installSamples()
        check("sample install preserves existing definitions", VKMacroStore.allMacros().first { $0.text == ";al" }?.content == "My existing macro")
        let count = VKMacroStore.count()
        MacroFunctions.installSamples()
        check("sample install is idempotent", VKMacroStore.count() == count)
        check("unified macros work in both language modes", vUseMacro == 1 && vUseMacroInEnglishMode == 1)
        let oldVersion = UserDefaults.standard.object(forKey: "UnifiedMacroTemplatesVersion")
        UserDefaults.standard.set(1, forKey: "UnifiedMacroTemplatesVersion")
        VKMacroStore.deleteMacro(";al")
        MacroFunctions.prepare()
        check("deleted samples are not reinstalled on next launch", !VKMacroStore.hasMacro(";al"))
        if let oldVersion = oldVersion { UserDefaults.standard.set(oldVersion, forKey: "UnifiedMacroTemplatesVersion") }
        else { UserDefaults.standard.removeObject(forKey: "UnifiedMacroTemplatesVersion") }
    }

    static func testAutomaticInputSwitch() {
        let policy = AutomaticInputSwitch()
        func needs(_ secure: Bool, imk: Bool, at now: Double) -> Bool {
            policy.shouldSwitch(secure: secure, usingIMK: imk, at: now)
        }
        check("ignore a short secure pulse", !needs(true, imk: false, at: 0) && !needs(false, imk: false, at: 0.1))
        check("do nothing on the correct layout", !needs(false, imk: false, at: 3))
        check("wait for sustained Secure Input", !needs(true, imk: false, at: 4) && needs(true, imk: false, at: 4.3))
        policy.didSelect(secure: true, manually: false)
        check("do not repeat a handled switch", !needs(true, imk: true, at: 5))
        check("bridge brief gaps between commands", !needs(false, imk: true, at: 6)
              && !needs(false, imk: true, at: 7.9) && !needs(true, imk: true, at: 7.95))
        check("restore Event Tap on a stable off transition", !needs(false, imk: true, at: 10)
              && needs(false, imk: true, at: 12.1))
        policy.didSelect(secure: false, manually: true)
        check("manual IMK selection while off is respected", !needs(false, imk: true, at: 16))
        check("already in IMK when the next command starts", !needs(true, imk: true, at: 17) && !needs(true, imk: true, at: 18))
        policy.didSelect(secure: true, manually: true)
        policy.frontApplicationChanged()
        check("manual Event Tap survives a change of app", !needs(true, imk: false, at: 20))
        check("manual override survives a short gap", !needs(false, imk: false, at: 20.1)
              && !needs(true, imk: false, at: 20.5) && !needs(true, imk: false, at: 21))
        check("resume after a stable transition", !needs(false, imk: false, at: 22) && !needs(false, imk: false, at: 25)
              && !needs(true, imk: false, at: 26) && needs(true, imk: false, at: 26.3))
        check("protected fields defer another probe", !needs(true, imk: false, at: 26.5) && needs(true, imk: false, at: 27.5))
        policy.selectionFailed(at: 27.5)
        check("retry after a temporary refusal", !needs(true, imk: false, at: 28) && needs(true, imk: false, at: 29))
        policy.selectionFailed(at: 29)
        check("back off after another refusal", !needs(true, imk: false, at: 30) && needs(true, imk: false, at: 31.5))
        policy.selectionFailed(at: 31.5)
        check("no endless retries", !needs(true, imk: false, at: 65))
        policy.frontApplicationChanged()
        check("a different app can accept IMK after a refusal", !needs(true, imk: false, at: 66) && needs(true, imk: false, at: 66.3))
        policy.didSelect(secure: true, manually: false)
        policy.frontApplicationChanged()
        check("recheck if the next app forced ABC", !needs(true, imk: true, at: 67) && needs(true, imk: false, at: 67.3))
        policy.didSelect(secure: true, manually: false)
        check("recheck ABC on a new command even after a brief gap", !needs(false, imk: false, at: 68)
              && !needs(true, imk: false, at: 69) && needs(true, imk: false, at: 69.3))
        let startupOn = AutomaticInputSwitch()
        check("starting while secure selects IMK", !startupOn.shouldSwitch(secure: true, usingIMK: false, at: 0)
              && startupOn.shouldSwitch(secure: true, usingIMK: false, at: 0.3))
        let startup = AutomaticInputSwitch()
        check("startup observes existing IMK and restores the layout", !startup.shouldSwitch(secure: false, usingIMK: true, at: 0)
              && startup.shouldSwitch(secure: false, usingIMK: true, at: 2.2))
        let override = AutomaticInputSwitch()
        _ = override.shouldSwitch(secure: true, usingIMK: false, at: 0)
        override.didSelect(secure: true, manually: true)
        check("a shortcut can cancel a pending switch", !override.shouldSwitch(secure: true, usingIMK: false, at: 0.5))
    }

    static func testSecureInputObservation() {
        let state = SecureInputState()
        let first = Date(timeIntervalSince1970: 1_800_000_000)
        check("Secure Input starts off without observations", !state.isEnabled && state.detectedAt == nil
              && state.detailsDescription.isEmpty)

        state.observe(enabled: true, reportedPID: 101, reportedName: "Telegram",
                      frontPID: 101, frontName: "Telegram", at: first)
        check("the front app is shown only as an unverified macOS report",
              state.reportedAppDescription == "Telegram (PID 101) — chưa xác minh")
        check("first detection captures the time and front app", state.detectedAt == first
              && state.initialAppDescription == "Telegram (PID 101)")
        let detectionTime = state.detectionTimeDescription

        state.observe(enabled: true, reportedPID: 202, reportedName: "ViKey",
                      frontPID: 202, frontName: "ViKey", at: first.addingTimeInterval(12))
        check("a focus change updates the reported app with its uncertainty label",
              state.reportedAppDescription == "ViKey (PID 202) — chưa xác minh")
        check("a focus change does not rewrite the first observation or restart its clock",
              state.detectedAt == first && state.detectionTimeDescription == detectionTime
              && state.initialAppDescription == "Telegram (PID 101)")
        check("details distinguish the changing report from the fixed first observation",
              state.detailsDescription.contains("macOS báo: ViKey (PID 202) — chưa xác minh")
              && state.detailsDescription.contains("Ứng dụng khi phát hiện: Telegram (PID 101)"))

        state.observe(enabled: true, reportedPID: 303, reportedName: nil,
                      frontPID: 202, frontName: "ViKey", at: first.addingTimeInterval(15))
        check("a missing process name keeps the PID and uncertainty",
              state.reportedAppDescription == "Chưa xác định ứng dụng (PID 303) — chưa xác minh")
        state.observe(enabled: true, reportedPID: 0, reportedName: "stale name",
                      frontPID: 202, frontName: "ViKey", at: first.addingTimeInterval(16))
        check("a missing PID does not keep attributing the previous app",
              state.reportedAppDescription == "Chưa xác định" && state.detectedAt == first)

        state.observe(enabled: false, reportedPID: 303, reportedName: "stale name",
                      frontPID: 303, frontName: "stale name", at: first.addingTimeInterval(20))
        check("turning Secure Input off clears all attribution", !state.isEnabled && state.reportedPID == 0
              && state.detectedAt == nil && state.reportedAppDescription.isEmpty
              && state.initialAppDescription.isEmpty && state.detailsDescription.isEmpty)

        let second = first.addingTimeInterval(30)
        state.observe(enabled: true, reportedPID: 404, reportedName: "Ghostty",
                      frontPID: 404, frontName: "Ghostty", at: second)
        check("a new activation records a fresh first observation", state.detectedAt == second
              && state.initialAppDescription == "Ghostty (PID 404)")

        let alreadyEnabled = SecureInputState()
        alreadyEnabled.observe(enabled: true, reportedPID: -1, reportedName: nil,
                               frontPID: 0, frontName: nil, at: first)
        check("starting while already enabled records detection without inventing an owner",
              alreadyEnabled.detectedAt == first && alreadyEnabled.reportedPID == 0
              && alreadyEnabled.reportedAppDescription == "Chưa xác định"
              && alreadyEnabled.initialAppDescription == "Chưa xác định")
    }

    //macro files of UniKey, EVKey, OpenKey and the macOS text replacements
    static func testMacroFile() {
        let unikey = ";DO NOT DELETE THIS LINE*** version=1 ***\r\nvn:Việt Nam\r\n:):☺\r\nno colon\r\nk:a:b\r\n"
        let expected = [MacroFile.Entry(text: "vn", content: "Việt Nam"), .init(text: ":)", content: "☺"), .init(text: "k", content: "a:b")]
        check("UniKey file", MacroFile.read(Data(unikey.utf8)) == expected)
        check("UTF-8 file with a BOM", MacroFile.read(Data([0xEF, 0xBB, 0xBF]) + Data(unikey.utf8)) == expected)
        check("UTF-16 file with a BOM", MacroFile.read(Data([0xFF, 0xFE]) + unikey.data(using: .utf16LittleEndian)!) == expected)
        check("UTF-16 file without a BOM", MacroFile.read(unikey.data(using: .utf16LittleEndian)!) == expected)
        check("file without a header keeps the first line", MacroFile.read(Data("a:b\nc:d".utf8)).count == 2)
        check("ASCII UTF-16 file without a BOM", MacroFile.read("vk:ViKey\r\n".data(using: .utf16LittleEndian)!) == [.init(text: "vk", content: "ViKey")])

        let plist = try! PropertyListSerialization.data(fromPropertyList: [["shortcut": "omw", "phrase": "On my way!"], ["phrase": "no shortcut"]],
                                                        format: .xml, options: 0)
        check("macOS text replacements", MacroFile.read(plist) == [.init(text: "omw", content: "On my way!")])

        let written = MacroFile.text(of: expected)
        check("written file starts with the UniKey header", written.hasPrefix(MacroFile.header + "\n"))
        check("written file is read back", MacroFile.read(Data(written.utf8)) == expected)
        check("line breaks become spaces", MacroFile.text(of: [.init(text: "a", content: "x\ny")]).contains("\na:x y\n"))
    }

    //macro sync through a file in a synced folder. Two Macs: two MacroSync objects with their own settings;
    //the engine has one macro list, so each step first puts in it the macros of the Mac which acts
    static func testMacroSync(defaults: UserDefaults) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("vikey-sync-tests-\(getpid())", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let fileURL = folder.appendingPathComponent(MacroSync.fileName)

        func macros() -> [String: String] {
            Dictionary(VKMacroStore.allMacros().map { ($0.text, $0.content) }, uniquingKeysWith: { first, _ in first })
        }
        func setMacros(_ list: [String: String]) {
            VKMacroStore.addMacros(list.map { VKMacro(text: $0.key, content: $0.value) }, keepCurrent: false)
        }
        func file() -> MacroSyncFile? {
            (try? Data(contentsOf: fileURL)).flatMap { try? JSONDecoder().decode(MacroSyncFile.self, from: $0) }
        }
        func mac(_ name: String) -> (MacroSync, UserDefaults) {
            let suite = "vikey.sync.tests.\(name)"
            let macDefaults = UserDefaults(suiteName: suite)!
            macDefaults.removePersistentDomain(forName: suite)
            let sync = MacroSync(defaults: macDefaults)
            sync.runsSynchronously = true
            sync.setFolder(folder)
            return (sync, macDefaults)
        }
        let (macA, defaultsA) = mac("a")
        let (macB, defaultsB) = mac("b")
        defer {
            macA.setEnabled(false)
            macB.setEnabled(false)
            defaultsA.removePersistentDomain(forName: "vikey.sync.tests.a")
            defaultsB.removePersistentDomain(forName: "vikey.sync.tests.b")
            setMacros([:])
        }

        //Mac A turns sync on: there is no file yet
        setMacros(["a": "from A"])
        macA.setEnabled(true)
        check("first Mac writes the file", file()?.dictionary == ["a": "from A"] && file()?.base == nil)
        var listA = macros()

        //Mac B turns sync on: both lists are kept
        setMacros(["b": "from B", "a": "B's a"])
        macB.setEnabled(true)
        check("second Mac keeps both lists, its own change wins", macros() == ["a": "B's a", "b": "from B"])
        check("second Mac writes the merged list", file()?.dictionary == macros())
        var listB = macros()

        //Mac A sees the file made from its revision: it uses it
        setMacros(listA)
        macA.sync()
        check("first Mac gets the merged list", macros() == listB)

        //a macro removed on A is removed on B
        VKMacroStore.deleteMacro("b")
        macA.sync()
        listA = macros()
        setMacros(listB)
        macB.sync()
        check("a removed macro is removed on the other Mac", macros() == ["a": "B's a"])
        listB = macros()

        //both change at the same time: both changes are kept
        setMacros(listA)
        VKMacroStore.setMacro("c", content: "from A")
        macA.sync()
        listA = macros()
        setMacros(listB)
        VKMacroStore.setMacro("d", content: "from B")
        macB.sync()
        check("changes of both Macs are kept", macros().keys.sorted() == ["a", "c", "d"] && file()?.dictionary == macros())
        listB = macros()

        //a Mac which writes without having seen the file (it was not downloaded yet) does not remove the macros of the other
        let (macC, defaultsC) = mac("c")
        defer { macC.setEnabled(false); defaultsC.removePersistentDomain(forName: "vikey.sync.tests.c") }
        try! FileManager.default.removeItem(at: fileURL)
        setMacros(["e": "from C"])
        macC.setEnabled(true)
        check("new Mac wrote only its list", file()?.dictionary == ["e": "from C"])
        setMacros(listA)
        macA.sync()
        check("macros missing in a file which was not made from ours are kept", Set(macros().keys) == ["a", "c", "e"])
        listA = macros()
        setMacros(listB)
        macB.sync()
        check("nothing is lost: the other Mac brings back its macros", Set(macros().keys) == ["a", "c", "d", "e"]
              && file()?.dictionary == macros())
        setMacros(listA)

        //a file which can not be read is not overwritten
        try! Data("not json".utf8).write(to: fileURL)
        VKMacroStore.setMacro("f", content: "new")
        macA.sync()
        check("a broken file is not overwritten", (try? String(contentsOf: fileURL)) == "not json")
        check("the error is shown", macA.status.hasPrefix("Lỗi"))

        //names with ":" and line breaks keep their text
        try! FileManager.default.removeItem(at: fileURL)
        setMacros(["a:b": "x\ny"])
        macA.sync()
        check("names with a colon and contents with line breaks", file()?.dictionary == ["a:b": "x\ny"])
    }

    static func testMergeRules() {
        let base = ["kept": "1", "removed": "1", "changed": "1"]
        let local = ["kept": "1", "removed": "1", "changed": "1", "mine": "1"]
        let remote = ["kept": "1", "changed": "2", "theirs": "1"]
        check("merge with a file made from ours", MacroMerge.merge(base: base, local: local, remote: remote, remoteHasOurChanges: true)
              == ["kept": "1", "changed": "2", "mine": "1", "theirs": "1"])
        check("merge with another file keeps what it does not have", MacroMerge.merge(base: base, local: local, remote: remote, remoteHasOurChanges: false)
              == ["kept": "1", "removed": "1", "changed": "2", "mine": "1", "theirs": "1"])
        check("this Mac wins when both changed", MacroMerge.merge(base: ["x": "1"], local: ["x": "mine"], remote: ["x": "theirs"], remoteHasOurChanges: true)
              == ["x": "mine"])
    }
}
