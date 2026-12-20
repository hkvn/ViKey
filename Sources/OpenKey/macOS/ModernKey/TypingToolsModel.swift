import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum AssistShortcut: String, CaseIterable, Identifiable {
    case vietnamese, english, temporaryEnglish, reconvert
    var id: String { rawValue }
    var key: String { "AssistHotKey." + rawValue }
    var title: String {
        switch self {
        case .vietnamese: return "Bật Tiếng Việt"
        case .english: return "Bật English"
        case .temporaryEnglish: return "English tạm thời"
        case .reconvert: return "Sửa chữ / gợi ý có dấu"
        }
    }
    var defaultValue: Int32 {
        let key: (UInt16, UInt16)
        switch self {
        case .vietnamese: key = (9, 118) //V
        case .english: key = (14, 101) //E
        case .temporaryEnglish: key = (37, 108) //L
        case .reconvert: key = (15, 114) //R
        }
        return HotKey.with(keyCode: key.0, character: key.1, in: 0x300)
    }
    func value(in defaults: UserDefaults) -> Int32 {
        defaults.object(forKey: key) == nil ? defaultValue : Int32(truncatingIfNeeded: defaults.integer(forKey: key))
    }
}

struct UserTerm: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
    var replacement: String
    /// Empty means all applications. A replacement also supplies an accent/correction candidate.
    var bundleID: String
    func applies(to app: String) -> Bool { bundleID.isEmpty || bundleID == app }
}

final class TypingToolsPreferences: ObservableObject {
    static let shared = TypingToolsPreferences()
    static let termsKey = "AssistUserTerms"
    @Published private(set) var terms: [UserTerm] = []
    @Published private(set) var recognizeIdentifiers = false
    @Published private(set) var preserveTerms = true
    @Published private(set) var shortcuts: [AssistShortcut: Int32] = [:]
    let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults; reload() }
    func reload() {
        terms = (defaults.data(forKey: Self.termsKey).flatMap { try? JSONDecoder().decode([UserTerm].self, from: $0) }) ?? []
        recognizeIdentifiers = defaults.bool(forKey: "AssistRecognizeIdentifiers")
        preserveTerms = defaults.object(forKey: "AssistPreserveTerms") == nil || defaults.bool(forKey: "AssistPreserveTerms")
        shortcuts = Dictionary(uniqueKeysWithValues: AssistShortcut.allCases.map { ($0, $0.value(in: defaults)) })
    }
    func shortcut(_ item: AssistShortcut) -> Binding<Int32> {
        Binding(get: { self.shortcuts[item] ?? item.defaultValue }, set: { value in
            self.defaults.set(Int(value), forKey: item.key); self.reload(); VKTypingTools.reloadSettings()
        })
    }
    var identifiersBinding: Binding<Bool> {
        Binding(get: { self.recognizeIdentifiers }, set: {
            self.defaults.set($0, forKey: "AssistRecognizeIdentifiers"); self.reload(); VKTypingTools.reloadSettings()
        })
    }
    var termsBinding: Binding<Bool> {
        Binding(get: { self.preserveTerms }, set: {
            self.defaults.set($0, forKey: "AssistPreserveTerms"); self.reload(); VKTypingTools.reloadSettings()
        })
    }
    func save(text: String, replacement: String, bundleID: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 128, replacement.count <= 512 else { return }
        let app = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        var entries = terms.filter { !($0.text.caseInsensitiveCompare(text) == .orderedSame && $0.bundleID == app) }
        entries.append(UserTerm(text: text, replacement: replacement.trimmingCharacters(in: .whitespacesAndNewlines), bundleID: app))
        persist(entries)
    }
    func remove(_ ids: Set<UUID>) { persist(terms.filter { !ids.contains($0.id) }) }
    private func persist(_ entries: [UserTerm]) {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        defaults.set(data, forKey: Self.termsKey)
        //The keyboard thread gets an immutable, cheap-to-read copy; it never decodes JSON while typing.
        defaults.set(entries.filter { $0.replacement.isEmpty }.flatMap { entry in
            entry.text.split(whereSeparator: \.isWhitespace).map { ["text": String($0), "app": entry.bundleID] }
        }, forKey: "AssistLiteralTerms")
        reload(); VKTypingTools.reloadSettings()
    }
    var conflicts: [String] {
        var seen: [Int32: String] = [:], result: [String] = []
        for (name, value) in [("Chuyển Việt / English", vSwitchKeyStatus), ("Chuyển mã", VKConvertTool.hotKey)] + AssistShortcut.allCases.map({ ($0.title, shortcuts[$0] ?? $0.defaultValue) }) {
            let identity = value & 0xFFF
            guard identity & 0xFF < 0xFE else { continue }
            if let other = seen[identity] { result.append("\(name) trùng với \(other)") }
            seen[identity] = name
        }
        return result
    }
}

struct AssistCandidate: Identifiable, Equatable {
    let text: String
    let detail: String
    var id: String { detail + "\0" + text }
}

/// A small, editable local lexicon. Suggestions are explicit choices, never automatic corrections.
enum VietnameseSuggestions {
    static func folded(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
            .replacingOccurrences(of: "đ", with: "d").replacingOccurrences(of: "Đ", with: "d").lowercased()
    }
    private static let words = ("tôi bạn mình chúng ta họ anh chị em ông bà người những các một hai ba bốn năm sáu bảy tám chín mười "
        + "không có được đang đã sẽ muốn cần phải làm là và của cho với trong ngoài trên dưới đến đi về ở từ này đó đây kia "
        + "xin chào cảm ơn rất tốt đẹp vui buồn yêu thích biết hiểu nói nghe đọc viết gõ học hỏi trả lời tìm thấy xem sửa "
        + "tiếng việt việt nam ngày giờ tháng năm hôm nay mai qua sáng trưa chiều tối tuần thứ chủ nhật công việc "
        + "máy tính điện thoại bàn phím ứng dụng phần mềm hệ thống cấu hình cài đặt cập nhật phiên bản kiểm tra lỗi "
        + "dữ liệu thông tin tài liệu nội dung văn bản chữ dấu tên địa chỉ nhà công ty thành phố đường quận huyện tỉnh "
        + "số tiền đồng triệu nghìn trăm tỷ mua bán hàng sản phẩm đơn giá số lượng khách nhân viên liên hệ gửi nhận "
        + "đăng nhập mật khẩu bảo vệ riêng tư tạm thời chuyển đổi chế độ lưu mở đóng thêm xóa xoá mới cũ nhanh chậm "
        + "lớn nhỏ nhiều ít đúng sai trước sau đầu cuối giữa cùng khác tất cả tiếp tục hoàn thành hỗ trợ kết quả "
        + "hà nội hồ chí minh đà nẵng hải phòng huế bình dương thanh hóa nghệ an vũng tàu cần thơ nam định "
        + "nguyễn trần lê phạm hoàng huỳnh phan vũ võ đặng bùi đỗ lý thanh thảo linh hương tuấn minh hùng dũng "
        + "khỏe mạnh hạnh phúc sinh nhật chúc mừng sáng tạo thiết kế phát triển nghiên cứu tính năng sử dụng thuận tiện "
        + "chính xác chất lượng hiệu quả an toàn quyền truy cập kết nối mạng báo cáo đồng bộ danh sách tùy tuỳ chọn").components(separatedBy: " ")
    private static let phrases = ["xin chào", "cảm ơn", "tiếng việt", "việt nam", "hà nội", "hồ chí minh", "đà nẵng", "cài đặt", "cập nhật", "ứng dụng", "bộ gõ", "tôi đang gõ tiếng việt", "chúc mừng sinh nhật", "số lượng", "sản phẩm", "địa chỉ", "điện thoại", "công ty", "khách hàng"]
    static func candidates(for text: String, terms: [UserTerm], app: String) -> [AssistCandidate] {
        guard !text.isEmpty, text.count <= 2000 else { return [] }
        let applicable = terms.filter { $0.applies(to: app) }
        var results: [AssistCandidate] = []
        func add(_ value: String, _ detail: String) {
            guard value != text, !results.contains(where: { $0.text == value }) else { return }
            results.append(AssistCandidate(text: value, detail: detail))
        }
        for term in applicable where !term.replacement.isEmpty && folded(term.text) == folded(text) {
            add(term.replacement, "Từ điển của bạn")
        }
        let allWords = words + applicable.filter { !$0.replacement.isEmpty }.map(\.replacement)
        var lexicon: [String: [String]] = [:]
        for word in allWords where !word.contains(" ") {
            let key = folded(word)
            if !(lexicon[key] ?? []).contains(word) { lexicon[key, default: []].append(word) }
        }
        for phrase in phrases where folded(phrase) == folded(text) { add(matchCase(phrase, text), "Gợi ý có dấu") }
        let ns = text as NSString
        let regex = try! NSRegularExpression(pattern: "[\\p{L}]+")
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        var variants = [text]
        for match in matches.reversed() {
            let original = ns.substring(with: match.range)
            if applicable.contains(where: { $0.replacement.isEmpty && $0.text.caseInsensitiveCompare(original) == .orderedSame }) { continue }
            //Already accented words are left intact.
            guard folded(original) == original.lowercased(), let choices = lexicon[folded(original)] else { continue }
            variants = Array(variants.flatMap { value in choices.prefix(4).map {
                (value as NSString).replacingCharacters(in: match.range, with: matchCase($0, original))
            } }.prefix(8))
        }
        variants.forEach { add($0, "Gợi ý có dấu · kiểm tra trước khi chèn") }
        if matches.count == 1 && text.count >= 2 && text.count <= 24 {
            let prefix = folded(text)
            let completions = applicable.map { $0.replacement.isEmpty ? $0.text : $0.replacement } + allWords
            for word in completions where folded(word).hasPrefix(prefix) && folded(word) != prefix {
                add(matchCase(word, text), "Hoàn thành từ")
                if results.count >= 10 { break }
            }
        }
        //Fuzzy spelling is only useful for a single word, and is always offered as a choice.
        if matches.count == 1 && text.count >= 4 && text.count <= 24 {
            let key = folded(text)
            for word in allWords.sorted() where distanceAtMostOne(key, folded(word)) && key != folded(word) {
                add(matchCase(word, text), "Gần đúng trong từ điển")
                if results.count >= 12 { break }
            }
        }
        return Array(results.prefix(12))
    }
    private static func matchCase(_ value: String, _ original: String) -> String {
        if original == original.uppercased() { return value.uppercased() }
        if original.first?.isUppercase == true { return value.prefix(1).uppercased() + value.dropFirst() }
        return value
    }
    private static func distanceAtMostOne(_ a: String, _ b: String) -> Bool {
        let a = Array(a), b = Array(b)
        guard abs(a.count - b.count) <= 1 else { return false }
        var i = 0, j = 0, edits = 0
        while i < a.count && j < b.count {
            if a[i] == b[j] { i += 1; j += 1; continue }
            edits += 1
            if edits > 1 { return false }
            if a.count >= b.count { i += 1 }
            if b.count >= a.count { j += 1 }
        }
        return edits + (a.count - i) + (b.count - j) <= 1
    }
}

struct TypingToolsSettingsView: View {
    @ObservedObject var preferences: TypingToolsPreferences
    @State private var selection = Set<UUID>()
    @State private var text = ""
    @State private var replacement = ""
    @State private var bundleID = ""
    var body: some View {
        Form {
            Section("Chuyển chế độ gõ") {
                ForEach([AssistShortcut.vietnamese, .english, .temporaryEnglish]) { item in
                    shortcutRow(item)
                }
                Text("⌃⌥V bật Tiếng Việt, ⌃⌥E bật English. ⌃⌥L giữ English cho cả cụm; nhấn lại hoặc dùng Enter, Esc, click hay chuyển ứng dụng để kết thúc.")
                    .font(.caption).foregroundColor(.secondary)
                ForEach(preferences.conflicts, id: \.self) { Text($0).font(.caption).foregroundColor(.orange) }
            }
            Section("Sửa chữ đã gõ") {
                shortcutRow(.reconvert)
                Text("Bôi đen đoạn cần sửa hoặc đặt con trỏ sau từ vừa gõ, rồi nhấn ⌃⌥R. Ví dụ: chaof → chào. Chọn gõ lại bằng Telex/VNI, thêm dấu, hoàn thành từ, sửa gần đúng hoặc bỏ dấu.")
                Text("Gợi ý chỉ được áp dụng khi bạn chọn. Hãy đọc lại trước khi chèn; nếu ứng dụng không hỗ trợ chèn qua Accessibility, dùng Sao chép.")
                    .font(.caption).foregroundColor(.secondary)
            }
            Section("Gõ Việt–Anh") {
                Toggle("Giữ nguyên thuật ngữ trong từ điển", isOn: preferences.termsBinding)
                Toggle("Giữ nguyên chuỗi kỹ thuật", isOn: preferences.identifiersBinding)
                Text("Nhận diện email, URL, tên file, mã sản phẩm và camelCase. ViKey giữ phím gốc khi bạn nhấn Space, Tab hoặc Enter. Tính năng này dùng bảng mã Unicode.")
                    .font(.caption).foregroundColor(.secondary)
            }
            Section("Từ điển cá nhân") {
                Table(preferences.terms, selection: $selection) {
                    TableColumn("Từ", value: \.text)
                    TableColumn("Gợi ý sửa") { Text($0.replacement.isEmpty ? "Giữ nguyên" : $0.replacement) }
                    TableColumn("Ứng dụng") { Text($0.bundleID.isEmpty ? "Tất cả" : $0.bundleID).lineLimit(1).help($0.bundleID) }
                }.frame(height: 155)
                    .overlay(alignment: .center) {
                        if preferences.terms.isEmpty {
                            VStack(spacing: 5) {
                                Text("Chưa có từ nào")
                                Text("Nhập từ ở các ô bên dưới, rồi bấm Lưu từ.").font(.caption)
                            }
                            .foregroundColor(.secondary).padding(.top, 24)
                            .allowsHitTesting(false)
                        }
                    }
                    .onChange(of: selection) { ids in
                        if ids.count == 1, let entry = preferences.terms.first(where: { ids.contains($0.id) }) {
                            text = entry.text; replacement = entry.replacement; bundleID = entry.bundleID
                        }
                    }
                HStack(alignment: .top, spacing: 12) {
                    dictionaryField("Từ, tên hoặc mã", prompt: "Ví dụ: pass", value: $text, identifier: "dictionary-word")
                    dictionaryField("Gợi ý sửa (tuỳ chọn)", prompt: "Để trống nếu muốn giữ nguyên", value: $replacement, identifier: "dictionary-replacement")
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Ứng dụng áp dụng (tuỳ chọn)").font(.subheadline)
                    HStack(spacing: 8) {
                        TextField("Ứng dụng áp dụng", text: $bundleID, prompt: Text("Để trống: tất cả ứng dụng"))
                            .labelsHidden().textFieldStyle(.roundedBorder).controlSize(.regular)
                            .frame(maxWidth: .infinity, minHeight: 24)
                            .accessibilityLabel("Ứng dụng áp dụng").accessibilityIdentifier("dictionary-app")
                        Button("Chọn ứng dụng…") {
                            let panel = NSOpenPanel(); panel.allowedContentTypes = [.applicationBundle]
                            if panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier { bundleID = id }
                        }
                    }
                }
                HStack {
                    Button("Xoá") { preferences.remove(selection); selection = [] }.disabled(selection.isEmpty)
                    Spacer()
                    Button("Lưu từ") {
                        preferences.save(text: text, replacement: replacement, bundleID: bundleID)
                        text = ""; replacement = ""; selection = []
                    }
                    .buttonStyle(.borderedProminent).controlSize(.regular)
                    .accessibilityIdentifier("dictionary-save")
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text.count > 128 || replacement.count > 512)
                }
                Text("Để trống Gợi ý sửa để giữ nguyên thuật ngữ như Notion, Swift, SKU123. Điền gợi ý như nguyn → Nguyễn để chọn khi nhấn ⌃⌥R. Muốn tự thay nội dung sau Space, hãy khai báo trong tab Gõ tắt.")
                    .font(.caption).foregroundColor(.secondary)
                Text("Các gợi ý chạy tại máy, dùng từ điển cơ bản và các mục bạn chủ động thêm. ViKey không tự học nội dung đã gõ.")
                    .font(.caption).foregroundColor(.secondary)
            }
        }.formStyle(.grouped).toggleStyle(.switch).frame(width: 650, height: 640)
            .onAppear { preferences.reload() }
    }

    private func dictionaryField(_ title: String, prompt: String, value: Binding<String>, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline)
            TextField(title, text: value, prompt: Text(prompt))
                .labelsHidden().textFieldStyle(.roundedBorder).controlSize(.regular)
                .frame(maxWidth: .infinity, minHeight: 24)
                .accessibilityLabel(title).accessibilityIdentifier(identifier)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func shortcutRow(_ item: AssistShortcut) -> some View {
        LabeledContent(item.title) {
            HotKeyEditor(status: preferences.shortcut(item))
            Button { preferences.shortcut(item).wrappedValue = Int32(bitPattern: 0xFE0000FE) } label: { Image(systemName: "xmark.circle") }
                .buttonStyle(.borderless).help("Tắt phím này")
        }
    }
}
