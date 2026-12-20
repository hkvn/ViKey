# Macro (gõ tắt)

Macro tự thay ngay trong ứng dụng: gõ từ tắt rồi nhấn **Space**. Không cần mở ViKey để tìm kết quả. Có thể kết thúc bằng Tab hoặc Enter; macro thông thường cũng giữ các dấu kết thúc được hỗ trợ trước đây.

Quản lý tại **Cài đặt → Gõ tắt → Bảng gõ tắt…**. Bật **Cho phép gõ tắt**; bật thêm **Gõ tắt cả khi tắt tiếng Việt** nếu dùng ở chế độ English hoặc các ứng dụng luôn dùng English.

## Dùng ngay

Bản hợp nhất thêm các mẫu sau một lần và bật gõ tắt ở cả hai chế độ. Tiền tố `;` giúp tránh đụng các từ thông thường. Những từ tắt đã có được giữ nguyên; mẫu bạn xoá sẽ không tự thêm lại khi mở ViKey.

| Gõ rồi Space | Kết quả |
| --- | --- |
| `;al` | Ngày âm lịch hôm nay, kèm năm Can Chi |
| `;ngay` | Ngày dương lịch hôm nay |
| `;mai` | Ngày mai |
| `;gio` | Giờ hiện tại |
| `;uuid` | UUID mới |
| `;tinh:2+3` | `5` |
| `;tien:1250000` | `một triệu hai trăm năm mươi nghìn đồng` |
| `;so:1250000.5` | `1.250.000,5` |
| `;unicode:1F600` | 😀 |
| `;tim` | ❤️ |
| `;kyhieu:right` | → |

Bạn có thể đổi từ tắt: ví dụ đổi `;al` thành `al`. Trong bảng gõ tắt, chọn **Mẫu macro** để dùng từng mẫu hoặc thêm các mẫu còn thiếu.

## Tự tạo macro

Một macro gồm **Từ gõ tắt** và **Nội dung**. Nội dung có thể là văn bản thường, biến động hoặc cả hai:

| Từ gõ tắt | Nội dung | Cách gọi |
| --- | --- | --- |
| `dc` | Địa chỉ của bạn | `dc` + Space |
| `al` | `{lunar}` | `al` + Space |
| `nn` | `Hà Nội, ngày {day} tháng {month} năm {year}` | `nn` + Space |
| `tinh` | `{calc:{arg}}` | `tinh:25*4` + Space |
| `tt` | `{tien:{arg}}` | `tt:500000` + Space |
| `am` | `{lunar:{arg}}` | `am:2026-02-17` + Space |

Dùng nút **{ }** cạnh ô nội dung để chèn biến, hoặc tự nhập cú pháp. Kết quả **Xem trước** dùng cùng bộ xử lý với lúc gõ. Nếu có `{arg}`, ô **Tham số mẫu** giúp thử giá trị; khi dùng thực tế, thay bằng giá trị sau dấu `:`. Tham số nhập trực tiếp không chứa dấu cách, và cả chuỗi gọi tối đa 128 ký tự ASCII. Với biểu thức có dấu cách hoặc văn bản dài, đặt cố định trong nội dung macro hoặc dùng clipboard.

## Các biến

| Biến | Ý nghĩa |
| --- | --- |
| `{date}` | Ngày dương `dd/MM/yyyy` theo múi giờ máy |
| `{date:+7}` hoặc `{date:-1}` | Ngày sau 7 ngày hoặc hôm qua |
| `{date:2026-12-25}` | Một ngày cụ thể |
| `{date:iso}` | Ngày hôm nay dạng `yyyy-MM-dd` |
| `{date:+7\|full}` | Ngày sau 7 ngày, có thứ và ngày tháng đầy đủ |
| `{time}`, `{time:seconds}` | Giờ `HH:mm`, hoặc có giây |
| `{weekday}`, `{day}`, `{month}`, `{year}` | Thứ, ngày, tháng, năm hiện tại |
| `{lunar}` hoặc `{amlich}` | Ngày âm lịch Việt Nam hôm nay, UTC+7 |
| `{lunar:2026-02-17}` | `1/1/2026 (Bính Ngọ)` |
| `{calc:(100+25)*1.08}` | Kết quả tính toán |
| `{tien:1250000}` hoặc `{money:1250000}` | Số tiền bằng chữ tiếng Việt, kèm “đồng” |
| `{number:1250000.5}` | Số theo định dạng Việt Nam |
| `{uuid}` | UUID mới mỗi lần gõ |
| `{unicode:1F600}` hoặc `{u:U+2192}` | Ký tự Unicode |
| `{symbol:right}` hoặc `{emoji:heart}` | Ký hiệu/emoji theo từ khoá Việt hoặc Anh; dùng kết quả khớp đầu tiên |
| `{clipboard}` | Nội dung clipboard, tối đa 2.000 ký tự |
| `{arg}` | Giá trị sau `từ_tắt:` khi gõ |

Ngày âm hỗ trợ năm dương 1900–2099 và luôn dùng UTC+7. Tiền bằng chữ nhận số nguyên, có thể âm, tối đa 999.999.999.999.999 đồng; không đọc phần lẻ. Máy tính hỗ trợ `+ - * / ^`, ngoặc, `%`, `× ÷`; giới hạn biểu thức 512 byte và kết quả hiển thị 10 chữ số thập phân.

Biến có thể lồng nhau, tối đa 8 mức, ví dụ `{calc:{clipboard}}` tính biểu thức đã sao chép. Chỉ cú pháp trong định nghĩa được xử lý: nội dung của clipboard và tham số không được diễn giải lại thành biến. Tham số sai, phép chia cho 0 hoặc thiếu `{arg}` giữ nguyên chuỗi gọi để bạn sửa; không chèn kết quả rỗng hoặc xoá mất chuỗi gọi.

Macro nhập/xuất và đồng bộ vẫn dùng định dạng hiện tại. Các bộ gõ khác có thể không hiểu các biến riêng của ViKey.
