import Foundation

enum QuickTools {
    static func results(_ query: String, now: Date = Date(), timeZone: TimeZone = .current) -> [AssistCandidate] {
        let parts = query.trimmingCharacters(in: .whitespacesAndNewlines).split(maxSplits: 1, whereSeparator: \.isWhitespace)
        guard let command = parts.first?.lowercased() else { return [] }
        let argument = parts.count > 1 ? String(parts[1]) : ""
        func item(_ text: String, _ detail: String) -> [AssistCandidate] { [AssistCandidate(text: text, detail: detail)] }
        switch command {
        case "/calc", "=":
            guard let number = Arithmetic.evaluate(argument) else { return [] }
            let formatter = NumberFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.maximumFractionDigits = 10; formatter.usesGroupingSeparator = false
            return item(formatter.string(from: NSNumber(value: number)) ?? String(number), "Kết quả tính toán")
        case "/date", "/amlich":
            var calendar = Calendar(identifier: .gregorian); calendar.timeZone = timeZone
            if command == "/amlich" { calendar.timeZone = TimeZone(secondsFromGMT: 7*3600)! }
            guard let date = dateArgument(argument, now: now, calendar: calendar) else { return [] }
            if command == "/amlich" {
                //Vietnamese civil calendar always uses UTC+7, regardless of the Mac's time zone.
                return VietnameseLunarCalendar.description(of: date).map { item($0, "Âm lịch Việt Nam · UTC+7") } ?? []
            }
            let formatter = DateFormatter(); formatter.locale = Locale(identifier: "vi_VN"); formatter.timeZone = timeZone
            formatter.dateFormat = "dd/MM/yyyy"
            let short = formatter.string(from: date)
            formatter.dateFormat = "yyyy-MM-dd"; let iso = formatter.string(from: date)
            formatter.dateFormat = "EEEE, 'ngày' d 'tháng' M 'năm' yyyy"
            return [AssistCandidate(text: short, detail: "Ngày/tháng/năm"), AssistCandidate(text: iso, detail: "Ngày ISO"),
                    AssistCandidate(text: formatter.string(from: date), detail: "Ngày đầy đủ")]
        case "/time":
            let formatter = DateFormatter(); formatter.timeZone = timeZone; formatter.locale = Locale(identifier: "vi_VN")
            formatter.dateFormat = "HH:mm"; let short = formatter.string(from: now)
            formatter.dateFormat = "HH:mm:ss"
            return [AssistCandidate(text: short, detail: "Giờ hiện tại"), AssistCandidate(text: formatter.string(from: now), detail: "Giờ có giây")]
        case "/uuid": return item(UUID().uuidString.lowercased(), "UUID mới")
        case "/tien", "/money":
            guard let value = Int64(argument), absSafe(value) <= 999_999_999_999_999 else { return [] }
            return item(VietnameseNumber.words(value) + " đồng", "Số tiền bằng chữ")
        case "/number":
            guard let number = Decimal(string: argument, locale: Locale(identifier: "en_US_POSIX")) else { return [] }
            let formatter = NumberFormatter(); formatter.locale = Locale(identifier: "vi_VN"); formatter.numberStyle = .decimal
            formatter.maximumFractionDigits = 10
            return item(formatter.string(from: NSDecimalNumber(decimal: number)) ?? argument, "Định dạng số Việt Nam")
        case "/unicode", "/u":
            let hex = argument.uppercased().replacingOccurrences(of: "U+", with: "")
            guard let value = UInt32(hex, radix: 16), value >= 0x20, !(0x7F...0x9F).contains(value), let scalar = UnicodeScalar(value) else { return [] }
            return item(String(scalar), "Unicode U+" + hex)
        case "/symbol", "/emoji":
            let key = VietnameseSuggestions.folded(argument)
            return symbols.filter { key.isEmpty || VietnameseSuggestions.folded($0.detail).contains(key) || $0.text == argument }
        default:
            if query.hasPrefix("=") { return results("/calc " + query.dropFirst(), now: now, timeZone: timeZone) }
            return []
        }
    }
    private static func absSafe(_ value: Int64) -> UInt64 { value.magnitude }
    static func dateArgument(_ text: String, now: Date, calendar: Calendar) -> Date? {
        if text.isEmpty || text == "today" || text == "hôm nay" { return now }
        if text == "tomorrow" || text == "mai" { return calendar.date(byAdding: .day, value: 1, to: now) }
        if text == "yesterday" || text == "hôm qua" { return calendar.date(byAdding: .day, value: -1, to: now) }
        if let offset = Int(text), absSafe(Int64(offset)) <= 36500 { return calendar.date(byAdding: .day, value: offset, to: now) }
        let formatter = DateFormatter(); formatter.calendar = calendar; formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone; formatter.dateFormat = "yyyy-MM-dd"; formatter.isLenient = false
        guard let date = formatter.date(from: text), formatter.string(from: date) == text else { return nil }
        return date
    }
    private static let symbols: [AssistCandidate] = [
        ("❤️", "trái tim heart yêu love"), ("👍", "đồng ý thumbs up"), ("👎", "không đồng ý thumbs down"),
        ("😊", "cười smile vui"), ("😂", "cười lớn laugh"), ("🙏", "cảm ơn thanks"), ("🎉", "chúc mừng party"),
        ("🎂", "sinh nhật birthday"), ("✅", "đúng check hoàn thành"), ("❌", "sai cross"), ("⚠️", "cảnh báo warning"),
        ("⭐", "ngôi sao star"), ("🔥", "lửa fire"), ("💡", "ý tưởng idea"), ("🚀", "tên lửa rocket"),
        ("→", "mũi tên phải right arrow"), ("←", "mũi tên trái left arrow"), ("↑", "mũi tên lên up arrow"),
        ("↓", "mũi tên xuống down arrow"), ("↔", "mũi tên hai chiều arrow"), ("•", "chấm đầu dòng bullet"),
        ("…", "ba chấm ellipsis"), ("—", "gạch dài dash"), ("✓", "dấu tích check"), ("×", "nhân multiply"),
        ("÷", "chia divide"), ("±", "cộng trừ plus minus"), ("≠", "khác not equal"), ("≈", "xấp xỉ approximate"),
        ("≤", "nhỏ hơn bằng less equal"), ("≥", "lớn hơn bằng greater equal"), ("∞", "vô cực infinity"),
        ("π", "pi toán math"), ("°", "độ degree"), ("²", "bình phương square"), ("³", "lập phương cube"),
        ("₫", "đồng tiền dong"), ("€", "euro tiền money"), ("£", "bảng anh pound tiền"), ("¥", "yen tiền"),
        ("©", "bản quyền copyright"), ("®", "đăng ký registered"), ("™", "thương hiệu trademark")
    ].map { AssistCandidate(text: $0.0, detail: $0.1) }
}

/// Bounded arithmetic parser: no scripts, shell, NSExpression, variables or network access.
enum Arithmetic {
    static func evaluate(_ text: String) -> Double? {
        guard !text.isEmpty, text.utf8.count <= 512 else { return nil }
        if text.range(of: "[0-9.]\\s+[0-9.]", options: .regularExpression) != nil { return nil }
        var parser = Parser(chars: Array(text.filter { !$0.isWhitespace }))
        guard let result = parser.sum(depth: 0), parser.index == parser.chars.count, result.isFinite else { return nil }
        return result
    }
    private struct Parser {
        let chars: [Character]
        var index = 0
        mutating func take(_ char: Character) -> Bool {
            guard index < chars.count, chars[index] == char else { return false }
            index += 1; return true
        }
        mutating func sum(depth: Int) -> Double? {
            guard depth < 32, var result = product(depth: depth + 1) else { return nil }
            while index < chars.count {
                if take("+") { guard let next = product(depth: depth + 1) else { return nil }; result += next }
                else if take("-") { guard let next = product(depth: depth + 1) else { return nil }; result -= next }
                else { break }
            }
            return result
        }
        mutating func product(depth: Int) -> Double? {
            guard var result = unary(depth: depth + 1) else { return nil }
            while index < chars.count {
                if take("*") || take("×") { guard let next = unary(depth: depth + 1) else { return nil }; result *= next }
                else if take("/") || take("÷") {
                    guard let next = unary(depth: depth + 1), next != 0 else { return nil }; result /= next
                } else { break }
            }
            return result
        }
        mutating func unary(depth: Int) -> Double? {
            guard depth < 32 else { return nil }
            if take("+") { return unary(depth: depth + 1) }
            if take("-") { return unary(depth: depth + 1).map { -$0 } }
            return power(depth: depth + 1)
        }
        mutating func power(depth: Int) -> Double? {
            guard depth < 32, var value = atom(depth: depth + 1) else { return nil }
            if take("^") { guard let exponent = unary(depth: depth + 1) else { return nil }; value = pow(value, exponent) }
            while take("%") { value /= 100 }
            return value.isFinite ? value : nil
        }
        mutating func atom(depth: Int) -> Double? {
            guard depth < 32 else { return nil }
            if take("(") { guard let value = sum(depth: depth + 1), take(")") else { return nil }; return value }
            let start = index
            while index < chars.count && (chars[index].isASCII && chars[index].isNumber || chars[index] == ".") { index += 1 }
            guard index > start else { return nil }
            return Double(String(chars[start..<index]))
        }
    }
}

enum VietnameseNumber {
    private static let digits = ["không", "một", "hai", "ba", "bốn", "năm", "sáu", "bảy", "tám", "chín"]
    static func words(_ value: Int64) -> String {
        guard value != 0 else { return digits[0] }
        var number = value.magnitude, groups: [Int] = []
        while number > 0 { groups.append(Int(number % 1000)); number /= 1000 }
        let units = ["", "nghìn", "triệu", "tỷ", "nghìn tỷ", "triệu tỷ", "tỷ tỷ"]
        var parts: [String] = []
        for index in groups.indices.reversed() where groups[index] != 0 {
            let n = groups[index], hundreds = n / 100, tens = n / 10 % 10, ones = n % 10
            var group: [String] = []
            if hundreds > 0 || index < groups.count - 1 { group += [digits[hundreds], "trăm"] }
            if tens > 1 { group += [digits[tens], "mươi"] }
            else if tens == 1 { group.append("mười") }
            else if !group.isEmpty && ones > 0 { group.append("lẻ") }
            if ones > 0 { group.append(ones == 1 && tens > 1 ? "mốt" : ones == 5 && tens > 0 ? "lăm" : digits[ones]) }
            if !units[index].isEmpty { group.append(units[index]) }
            parts.append(group.joined(separator: " "))
        }
        return (value < 0 ? "âm " : "") + parts.joined(separator: " ")
    }
}
