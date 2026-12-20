//
//  MacroWindow.swift
//  ViKey
//
//  Window with the list of macros (gõ tắt).
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct MacroItem: Identifiable, Hashable {
    let text: String
    let content: String
    var id: String { text }
}

final class MacroModel: ObservableObject {
    @Published private(set) var macros: [MacroItem] = []
    @Published var search = ""
    private(set) var texts = Set<String>()

    init() {
        reload()
        //sync and import change the macros too
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .VKMacroStoreDidChange, object: nil)
    }

    @objc func reload() {
        macros = VKMacroStore.allMacros()
            .map { MacroItem(text: $0.text, content: $0.content) }
            .sorted { $0.text.localizedStandardCompare($1.text) == .orderedAscending }
        texts = Set(macros.map(\.text))
    }

    var shownMacros: [MacroItem] {
        guard !search.isEmpty else { return macros }
        return macros.filter { $0.text.localizedCaseInsensitiveContains(search) || $0.content.localizedCaseInsensitiveContains(search) }
    }

    /// false if the macro is too long for the saved data
    func save(text: String, content: String) -> Bool {
        VKMacroStore.setMacro(text, content: content)
    }

    func delete(_ texts: Set<String>) {
        for text in texts {
            VKMacroStore.deleteMacro(text)
        }
    }

    func importFromFile() {
        let panel = NSOpenPanel()
        panel.message = "Chọn file gõ tắt của UniKey (ukmacro.txt), EVKey (evkmacro.txt), OpenKey, ViKey, hoặc file Thay thế văn bản của macOS (.plist)"
        panel.allowedContentTypes = [.plainText, .propertyList]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = try? Data(contentsOf: url) else {
            showMessage("Không đọc được file", "Hãy kiểm tra lại file đã chọn.")
            return
        }
        let entries = MacroFile.read(data)
        guard !entries.isEmpty else {
            showMessage("Không có từ gõ tắt nào", "File này không có dòng nào dạng \"từ gõ tắt:nội dung\".")
            return
        }
        let alert = NSAlert()
        alert.messageText = "Nhập \(entries.count) từ gõ tắt"
        alert.informativeText = "Bạn có muốn giữ lại các từ gõ tắt hiện tại không? Khi giữ lại, từ đã có sẽ không bị thay đổi."
        alert.addButton(withTitle: "Giữ lại")
        alert.addButton(withTitle: "Thay thế")
        alert.addButton(withTitle: "Huỷ")
        let answer = alert.runModal()
        guard answer != .alertThirdButtonReturn else { return }
        let before = macros.count
        VKMacroStore.addMacros(entries.map { VKMacro(text: $0.text, content: $0.content) },
                               keepCurrent: answer == .alertFirstButtonReturn)
        VKLogger.log("imported \(entries.count) macros from \(url.lastPathComponent), \(before) -> \(macros.count)", category: "macro")
    }

    func exportToFile() {
        let panel = NSSavePanel()
        panel.message = "File xuất ra dùng được với UniKey, EVKey, OpenKey và ViKey"
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "ViKeyMacro.txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let entries = macros.map { MacroFile.Entry(text: $0.text, content: $0.content) }
        do {
            try Data(MacroFile.text(of: entries).utf8).write(to: url, options: .atomic)
        } catch {
            showMessage("Không lưu được file", error.localizedDescription)
        }
    }

    private func showMessage(_ message: String, _ information: String) {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = information
        alert.runModal()
    }
}

struct MacroView: View {
    @ObservedObject var model: MacroModel
    @State private var selection = Set<String>()
    @State private var text = ""
    @State private var content = ""
    @State private var sampleArgument = ""

    @State private var tooLong = false

    var body: some View {
        let shown = model.shownMacros
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("Tìm từ gõ tắt", text: $model.search)
                    .textFieldStyle(.plain)
            }
            .padding(8)
            Divider()

            Table(shown, selection: $selection) {
                TableColumn("Từ gõ tắt", value: \.text)
                    .width(min: 80, ideal: 120, max: 240)
                TableColumn("Nội dung", value: \.content)
            }
            .onChange(of: selection) { selected in
                //edit the selected macro in the fields below
                if selected.count == 1, let item = model.macros.first(where: { selected.contains($0.text) }) {
                    text = item.text
                    content = item.content
                    sampleArgument = MacroTemplates.samples.first(where: { $0.alias == item.text })?.argument ?? ""
                }
            }

            Divider()
            HStack(spacing: 8) {
                TextField("Từ gõ tắt", text: $text)
                    .frame(width: 130)
                TextField("Nội dung đầy đủ", text: $content)
                Menu {
                    Section("Điền khi gõ") {
                        ForEach(MacroTemplates.tokens, id: \.token) { value in
                            Button("\(value.title)  \(value.token)") { content += value.token }
                        }
                    }
                } label: {
                    Image(systemName: "curlybraces")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Chèn biến macro: ngày âm, ngày giờ, tính toán, tiền, UUID, ký hiệu,…")
                Button(model.texts.contains(text) ? "Sửa" : "Thêm") {
                    if model.save(text: text, content: content) {
                        text = ""
                        content = ""
                    } else {
                        tooLong = true
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(text.isEmpty || content.isEmpty)
            }
            .padding(10)

            VStack(alignment: .leading, spacing: 6) {
                if content.contains("{arg}") {
                    HStack {
                        Text("Tham số mẫu").foregroundColor(.secondary)
                        TextField("Ví dụ 1250000 hoặc 2+3", text: $sampleArgument)
                    }
                }
                let preview = content.isEmpty ? nil : MacroTemplates.expand(content,
                    argument: content.contains("{arg}") ? sampleArgument : nil, clipboard: "[nội dung clipboard]")
                HStack(alignment: .top) {
                    Text("Xem trước").foregroundColor(.secondary)
                    Text(content.isEmpty ? "Chọn một macro hoặc nhập nội dung để xem kết quả."
                         : preview ?? (content.contains("{arg}") ? "Nhập tham số phù hợp để thử macro." : "Biến hoặc tham số chưa hợp lệ."))
                        .foregroundColor(preview == nil ? .secondary : .primary).textSelection(.enabled).lineLimit(3)
                    Spacer(minLength: 0)
                }
                Text(text.isEmpty ? "Gõ từ tắt rồi nhấn Space để tự chèn ngay trong ứng dụng."
                    : "Gõ \(text)\(content.contains("{arg}") ? ":" + (sampleArgument.isEmpty ? "giá_trị" : sampleArgument) : "") rồi Space. Giá trị động được tính lại mỗi lần gõ.")
                    .font(.caption).foregroundColor(.secondary)
            }.padding(.horizontal, 10).padding(.bottom, 10)
            Divider()
            HStack {
                Button {
                    //only the rows on screen: the search may hide some selected ones
                    model.delete(selection.intersection(shown.map(\.text)))
                    selection = []
                    text = ""
                    content = ""
                } label: {
                    Image(systemName: "minus")
                }
                .help("Xoá các từ đã chọn")
                .disabled(selection.isEmpty)
                Spacer()
                Text("\(model.macros.count) từ gõ tắt")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Menu("Mẫu macro") {
                    ForEach(MacroTemplates.samples) { item in
                        Button("\(item.title) · \(item.alias)") {
                            selection = []; text = item.alias; content = item.content; sampleArgument = item.argument
                        }
                    }
                    Divider()
                    Button("Thêm tất cả mẫu còn thiếu") { MacroFunctions.installSamples() }
                }
                .fixedSize()
                Menu("Nhập / Xuất") {
                    Button("Nhập từ file…") { model.importFromFile() }
                    Button("Xuất ra file…") { model.exportToFile() }
                }
                .fixedSize()
            }
            .padding([.horizontal, .bottom], 10)
        }
        .frame(minWidth: 640, minHeight: 500)
        .background(Color(nsColor: .windowBackgroundColor))
        .alert("Từ gõ tắt quá dài", isPresented: $tooLong) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Từ gõ tắt tối đa 255 byte (khoảng 85 chữ có dấu), nội dung tối đa 65.535 byte.")
        }
    }
}

@objc final class MacroWindowController: NSWindowController {
    private let model = MacroModel()

    @objc convenience init() {
        self.init(window: nil)
        let window = NSWindow(contentViewController: NSHostingController(rootView: MacroView(model: model)))
        window.title = "Gõ tắt"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(NSSize(width: 720, height: 560))
        window.isReleasedWhenClosed = false
        window.center()
        self.window = window
    }

    @objc func show() {
        model.reload()
        showInFront()
    }
}
