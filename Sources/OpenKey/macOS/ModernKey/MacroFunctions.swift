import Foundation

/// Functions used by the one macro expansion path. Called only when a macro fires;
/// all work is local and bounded, with no UI, clipboard access or preferences reads here.
@objc final class MacroFunctions: NSObject {
    static func resolve(_ name: String, argument: String, now: Date = Date(), timeZone: TimeZone = .current) -> String? {
        guard argument.utf8.count <= 2048 else { return nil }
        let argument = argument.trimmingCharacters(in: .whitespacesAndNewlines)
        if name == "date" {
            let parts = argument.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard parts.count <= 2 else { return nil }
            let format: String, dateArgument: String
            if parts.count == 1 && ["iso", "full"].contains(parts[0]) {
                format = parts[0]; dateArgument = ""
            } else {
                dateArgument = parts[0]; format = parts.count == 2 ? parts[1] : "short"
            }
            guard ["short", "iso", "full"].contains(format) else { return nil }
            let values = QuickTools.results("/date " + dateArgument, now: now, timeZone: timeZone)
            let index = format == "iso" ? 1 : format == "full" ? 2 : 0
            return values.indices.contains(index) ? values[index].text : nil
        }
        if name == "time" {
            guard argument.isEmpty || argument == "seconds" else { return nil }
            return QuickTools.results("/time", now: now, timeZone: timeZone)[argument == "seconds" ? 1 : 0].text
        }
        let function: String
        switch name {
        case "lunar", "amlich": function = "/amlich"
        case "calc": function = "/calc"
        case "tien", "money": function = "/tien"
        case "number": function = "/number"
        case "uuid": guard argument.isEmpty else { return nil }; function = "/uuid"
        case "unicode", "u": function = "/unicode"
        case "symbol", "emoji": guard !argument.isEmpty else { return nil }; function = "/symbol"
        default: return nil
        }
        return QuickTools.results(function + " " + argument, now: now, timeZone: timeZone).first?.text
    }

    @objc static func installResolver() {
        VKMacroStore.setValueResolver { name, argument in resolve(name, argument: argument) }
    }

    /// One-time migration: preserve existing aliases and give the newly unified feature
    /// a usable starting set. Prefixes keep samples out of ordinary words.
    @objc static func prepare() {
        installResolver()
        let defaults = UserDefaults.standard
        guard defaults.integer(forKey: "UnifiedMacroTemplatesVersion") < 1 else { return }
        installSamples()
        defaults.set(1, forKey: "UnifiedMacroTemplatesVersion")
    }

    static func installSamples() {
        VKMacroStore.addMacros(MacroTemplates.samples.map { VKMacro(text: $0.alias, content: $0.content) }, keepCurrent: true)
        VKMacroStore.enableTyping()
        NotificationCenter.default.post(name: SettingsWindowController.settingsDidChangeNotification, object: nil)
    }
}

enum MacroTemplates {
    struct Sample: Identifiable {
        let alias: String
        let title: String
        let content: String
        let argument: String
        var id: String { alias }
        var invocation: String { argument.isEmpty ? alias : alias + ":" + argument }
    }
    static let samples: [Sample] = [
        Sample(alias: ";al", title: "Ngày âm lịch hôm nay", content: "{lunar}", argument: ""),
        Sample(alias: ";ngay", title: "Ngày dương lịch hôm nay", content: "{date}", argument: ""),
        Sample(alias: ";mai", title: "Ngày mai", content: "{date:+1}", argument: ""),
        Sample(alias: ";gio", title: "Giờ hiện tại", content: "{time}", argument: ""),
        Sample(alias: ";uuid", title: "UUID mới", content: "{uuid}", argument: ""),
        Sample(alias: ";tinh", title: "Tính toán", content: "{calc:{arg}}", argument: "2+3"),
        Sample(alias: ";tien", title: "Tiền bằng chữ", content: "{tien:{arg}}", argument: "1250000"),
        Sample(alias: ";so", title: "Định dạng số", content: "{number:{arg}}", argument: "1250000.5"),
        Sample(alias: ";unicode", title: "Ký tự Unicode", content: "{unicode:{arg}}", argument: "1F600"),
        Sample(alias: ";tim", title: "Emoji trái tim", content: "{emoji:heart}", argument: ""),
        Sample(alias: ";kyhieu", title: "Ký hiệu theo tên", content: "{symbol:{arg}}", argument: "right"),
    ]
    static let tokens: [(title: String, token: String)] = [
        ("Ngày dương lịch", "{date}"), ("Ngày mai", "{date:+1}"), ("Ngày ISO", "{date:iso}"),
        ("Ngày âm lịch Việt Nam", "{lunar}"), ("Giờ", "{time}"), ("Giờ có giây", "{time:seconds}"),
        ("Thứ", "{weekday}"), ("Ngày trong tháng", "{day}"), ("Tháng", "{month}"), ("Năm", "{year}"),
        ("Nội dung clipboard", "{clipboard}"), ("UUID mới", "{uuid}"),
        ("Tính toán từ tham số", "{calc:{arg}}"), ("Tiền bằng chữ từ tham số", "{tien:{arg}}"),
        ("Định dạng số từ tham số", "{number:{arg}}"), ("Unicode từ tham số", "{unicode:{arg}}"),
        ("Ký hiệu từ tham số", "{symbol:{arg}}"), ("Emoji trái tim", "{emoji:heart}"),
        ("Tham số nhập khi gõ", "{arg}"),
    ]
    static func expand(_ content: String, argument: String? = nil, clipboard: String? = nil) -> String? {
        VKMacroStore.expand(content, argument: argument, clipboard: clipboard)
    }
}
