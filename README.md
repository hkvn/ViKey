# ViKey
[![GitHub release](https://img.shields.io/github/v/release/hkvn/ViKey.svg)](https://github.com/hkvn/ViKey/releases/latest)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue.svg)](LICENSE)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-lightgrey.svg)

### [Tải bản mới nhất](https://github.com/hkvn/ViKey/releases/latest)

**Bộ gõ Tiếng Việt nguồn mở cho macOS**, phát triển tiếp từ [OpenKey](https://github.com/tuyenvm/OpenKey) của Mai Vũ Tuyên.
ViKey có hai cơ chế nhập dùng chung bộ xử lý tiếng Việt. **Event Tap** dùng `Backspace` để đặt dấu mà không gạch chân. **IMK** dùng InputMethodKit của macOS để soạn văn bản khi Secure Input chặn Event Tap. Hoàn toàn miễn phí và là nguồn mở theo giấy phép GPL-3.0.

> **Lưu ý:** khi dùng ViKey, hãy tắt hẳn bộ gõ khác (kể cả OpenKey), vì hai bộ gõ chạy cùng lúc sẽ gõ sai.

<p align="center">
  <img src="docs/images/settings-typing-light.png" width="420" alt="Cài đặt ViKey - Bộ gõ">
  <img src="docs/images/settings-macro-dark.png" width="420" alt="Cài đặt ViKey - Gõ tắt (giao diện tối)">
</p>

## Điểm mới so với OpenKey
- Cửa sổ cài đặt mới theo phong cách System Settings của macOS, hỗ trợ giao diện sáng / tối.
- Tuỳ chọn nhấn riêng **Fn / 🌐** để chuyển Việt–Anh trong *Cài đặt → Bộ gõ → Phím tắt*. Đặt **Press Fn / 🌐 key to → Do Nothing** trong cài đặt Bàn phím của macOS trước khi bật; các tổ hợp Fn với phím khác vẫn hoạt động.
- Bật **Tự chuyển theo Secure Input** để ViKey tự chọn IMK khi Terminal bật Secure Input và trở về Event Tap khi tắt. Dùng **⌃⌥I** để chuyển thủ công. Đổi phím tại *Cài đặt → Bộ gõ → Cơ chế nhập*.
- Kiểm tra bản mới qua GitHub Releases của ViKey.
- Khởi động cùng macOS hoạt động trở lại (dùng SMAppService, không cần ứng dụng phụ).
- Tự chép cài đặt (gõ tắt, phím tắt, tuỳ chọn) từ OpenKey ở lần chạy đầu.
- Lần đầu mở: cửa sổ hướng dẫn cấp quyền, ViKey tự chạy ngay khi có quyền, không cần mở lại.
- Tab **Ứng dụng**: chọn các ứng dụng luôn dùng English, xem và sửa chế độ gõ, bảng mã ViKey nhớ cho từng ứng dụng.
- Nhận biết đúng nơi bạn đang gõ, cả các bảng nổi như Spotlight, Alfred, Raycast, bảng emoji: chế độ gõ nhớ theo ứng dụng và danh sách "luôn dùng English" áp dụng đúng cho chúng.
- Gõ tắt có **giá trị tự động** (ngày, giờ, thứ, nội dung clipboard), nhập file gõ tắt của UniKey, EVKey và Thay thế văn bản của macOS, **đồng bộ gõ tắt** giữa các máy Mac qua iCloud Drive.
- Cửa sổ **Chẩn đoán**: xem nhanh vì sao không gõ được và sao chép báo cáo để báo lỗi.
- **Trợ lý gõ**: từ điển cá nhân theo ứng dụng, English tạm thời cho cả cụm, sửa từ đã gõ và gợi ý có dấu theo yêu cầu.
- Nhận phím trên luồng riêng: gõ không bị chậm khi ViKey đang mở cửa sổ hoặc hộp thoại.
- Cửa sổ Gõ tắt (có tìm kiếm) và Công cụ chuyển mã mới.
- Sửa nhiều lỗi: chuyển mã ký tự cuối, chữ hoa khi chuyển mã, chính tả "uych", gõ trong Spotlight, bộ gõ bị tắt sau khi chuyển mã nhanh,...

## Tính năng
**Kiểu gõ:** Telex, VNI, Simple Telex 1, Simple Telex 2.

**Bảng mã:** Unicode dựng sẵn, TCVN3 (ABC), VNI Windows, Unicode tổ hợp, Vietnamese Locale CP 1258.

**Bộ gõ**
- Phím tắt chuyển Tiếng Việt / English tuỳ chọn (⌃ ⌥ ⇧ ⌘ + một phím), có thể kêu beep khi chuyển.
- Tạm tắt ViKey bằng phím ⌘.
- Chuyển chế độ thông minh: nhớ Tiếng Việt / English cho từng ứng dụng, cả Spotlight, Alfred, Raycast.
- Tự ghi nhớ bảng mã theo ứng dụng, hợp với Photoshop, CAD,... dùng VNI hoặc TCVN3.
- Tự tắt tiếng Việt khi bộ gõ hệ thống không phải tiếng Anh.

**Ứng dụng**
- Luôn dùng English trong các ứng dụng bạn chọn (Terminal, trò chơi, trình soạn code,...).
- Xem, sửa hoặc quên chế độ gõ và bảng mã ViKey đã nhớ cho từng ứng dụng.

**Chính tả**
- Kiểm tra chính tả, tự khôi phục phím khi từ không phải tiếng Việt.
- Cho phép "z w j f" làm phụ âm, tạm tắt chính tả bằng phím ⌃.
- Đặt dấu kiểu mới (oà, uý) hoặc kiểu cũ (òa, úy).
- Viết hoa chữ cái đầu câu.

**Gõ tắt**
- Gõ tắt không giới hạn độ dài (gõ tắt của macOS chỉ tới 20 ký tự), tìm kiếm, nhập / xuất danh sách ra file.
- Macro tự thay ngay trong ứng dụng khi gõ từ tắt rồi nhấn Space. Nội dung có thể chứa `{date}`, `{time}`, `{weekday}`, `{day}`, `{month}`, `{year}`, `{clipboard}`, **`{lunar}`** (ngày âm), `{date:+1}`, `{calc:2+3}`, `{tien:1250000}`, `{uuid}`, `{unicode:1F600}` và `{emoji:heart}`. Bấm nút `{ }` hoặc **Mẫu macro** trong bảng gõ tắt; có xem trước kết quả. [Hướng dẫn macro](docs/macros.md).
- Macro nhận tham số bằng `{arg}`: chẳng hạn `;tinh` → `{calc:{arg}}`; gõ `;tinh:2+3` rồi Space sẽ ra `5`. Có sẵn mẫu `;al`, `;ngay`, `;mai`, `;gio`, `;uuid`, `;tinh`, `;tien`, `;so`, `;unicode`, `;tim`, `;kyhieu`; không ghi đè macro đã có.
- Nhập file gõ tắt của UniKey (`ukmacro.txt`), EVKey (`evkmacro.txt`), OpenKey, hoặc các mục Thay thế văn bản của macOS (chọn các mục trong *System Settings → Keyboard → Text Replacements*, kéo ra Finder để có file `.plist`). File xuất ra dùng được với UniKey, EVKey và OpenKey.
- Đồng bộ gõ tắt giữa các máy Mac: bật trong *Cài đặt → Gõ tắt → Đồng bộ*. ViKey lưu danh sách vào file `ViKey Macros.json` trong iCloud Drive (hoặc thư mục bạn chọn, như Dropbox). Khi hai máy cùng sửa, ViKey gộp hai danh sách chứ không ghi đè.
- Dùng gõ tắt cả khi tắt tiếng Việt, tự viết hoa theo phím tắt.
- Gõ nhanh phụ âm đôi: cc → ch, gg → gi, kk → kh, nn → ng, qq → qu, pp → ph, tt → th.
- Gõ tắt phụ âm đầu (f → ph, j → gi, w → qu) và phụ âm cuối (g → ng, h → nh, k → ch).

**Hệ thống**
- Khởi động cùng macOS, biểu tượng đơn sắc trên thanh menu, hiện biểu tượng trên Dock.
- Sửa lỗi gợi ý trên trình duyệt và Excel, sửa lỗi trên Chromium (beta).
- Chế độ "Gửi từng phím" cho ứng dụng không tương thích.
- Tương thích Telex trên layout khác (Dvorak, Colemak,...).

**Trợ lý gõ** — cấu hình trong tab *Trợ lý gõ*, [hướng dẫn chi tiết](docs/typing-tools.md).
- `⌃⌥V` bật Tiếng Việt; `⌃⌥E` bật English. Nhấn nhiều lần vẫn giữ đúng chế độ đó.
- `⌃⌥L` giữ nguyên English cho cả cụm, kể cả dấu cách; Enter, Esc, click hoặc chuyển ứng dụng kết thúc chế độ tạm thời. Nhấn lại phím tắt để kết thúc sớm.
- `⌃⌥R` xem các cách sửa từ ngay trước con trỏ hoặc đoạn đã bôi đen: gõ lại bằng Telex/VNI, thêm dấu từ từ điển, hoàn thành từ, sửa gần đúng hoặc bỏ dấu. Chọn kết quả rồi Enter để chèn; có nút hoàn tác lần chèn trước.
- Từ điển giữ nguyên thuật ngữ, tên, mã sản phẩm; thêm gợi ý sửa riêng, áp dụng toàn bộ hoặc theo từng ứng dụng. Nhận diện email, URL, tên file và camelCase là tuỳ chọn riêng.
- Các gợi ý chạy tại máy và không tự áp dụng. Chèn bản sửa trực tiếp cần ứng dụng cung cấp ô nhập qua Accessibility; nếu không có, dùng nút Sao chép.

**Công cụ chuyển mã:** chuyển văn bản trong clipboard giữa các bảng mã (ví dụ VNI, TCVN3 sang Unicode), có phím tắt chuyển mã nhanh.

## Cài đặt
1. Tải file `ViKey-x.y.z.dmg` mới nhất từ [trang phát hành](https://github.com/hkvn/ViKey/releases/latest), mở ra và kéo `ViKey.app` vào thư mục Applications.
2. Lần đầu mở, nếu macOS chặn ứng dụng: vào *System Settings → Privacy & Security*, bấm **Open Anyway**. (ViKey được ký số nhưng chưa được Apple notarize.)
3. ViKey cần quyền Accessibility (Trợ năng). Lần đầu mở, ViKey hiện cửa sổ hướng dẫn: bấm **Cấp quyền…**, bật `ViKey` trong *System Settings → Privacy & Security → Accessibility*, rồi quay lại, ViKey tự chạy. **Không tắt quyền này khi đang dùng ViKey.**

Nếu bạn chuyển từ OpenKey sang: ViKey tự chép cài đặt của OpenKey ở lần chạy đầu và đề nghị thoát OpenKey nếu nó đang chạy.

## Cập nhật
ViKey kiểm tra bản mới mỗi khi khởi động (tắt được trong *Cài đặt → Hệ thống*), hoặc khi bạn bấm **Kiểm tra bản mới…** trong tab *Giới thiệu*. Khi có bản mới, bấm **Tải về** để mở trang phát hành, tải file `dmg` và thay `ViKey.app` cũ trong Applications. Các bản phát hành được ký cùng một chứng chỉ, nên bạn không phải cấp lại quyền Accessibility.

Danh sách các phiên bản: [Releases](https://github.com/hkvn/ViKey/releases) · [Changelog của OpenKey](https://github.com/tuyenvm/OpenKey/blob/master/CHANGELOG.md)

## Gõ khi Terminal bật Secure Input

Trên thanh menu, chữ lớn **V** hoặc **E** cho biết bạn đang gõ tiếng Việt hay tiếng Anh. Chữ nhỏ ở góc dưới bên phải cho biết cơ chế đang dùng, **i** là IMK và **e** là Event Tap. Khi Secure Input chặn Event Tap, ổ khoá thay cho chữ lớn.

Bật **Tự chuyển theo Secure Input** trong menu ViKey hoặc *Cài đặt → Bộ gõ → Cơ chế nhập*. Tuỳ chọn này mặc định tắt.

- Khi Secure Input bật, ViKey chuyển từ bố cục hỗ trợ ASCII như ABC sang **IMK** trong vài phần mười giây. ViKey giữ nguyên bộ gõ khác nếu bạn đang dùng bộ gõ đó.
- Khi Secure Input tắt liên tục khoảng 2 giây và bạn đã ngừng gõ, ViKey trở về **Event Tap** và khôi phục bố cục trước đó nếu còn khả dụng. Khoảng chờ này giữ IMK hoạt động giữa các lệnh Terminal chạy liên tiếp.
- Nhấn **Control + Option + I** hoặc dùng menu ViKey để chuyển thủ công. Lựa chọn này được giữ đến khi Secure Input đổi trạng thái ổn định lần tiếp theo.

Lần đầu chuyển sang IMK, ViKey cài nguồn nhập `~/Library/Input Methods/ViKeyInput.app` và có thể tự mở lại một lần. Trong ô văn bản thường, khi thấy **IMK · Tiếng Việt**, bạn có thể gõ như bình thường. Terminal, iTerm2 và Ghostty gạch chân từ đang gõ cho đến khi kết thúc từ. ViKey giữ nguyên Secure Input và tôn trọng giới hạn của ô mật khẩu.

Phím chuyển cơ chế độc lập với phím chuyển Việt / Anh. Nếu thấy **IMK · English**, dùng **⌃⌥V** (mặc định) để bật tiếng Việt và kiểm tra danh sách ứng dụng luôn gõ English. IMK dùng chung kiểu gõ, bảng mã và gõ tắt cơ bản. Các công cụ như gõ lại từ, từ điển giữ nguyên và macro có tham số vẫn cần Event Tap.

Để gỡ nguồn nhập, tắt **Tự chuyển theo Secure Input**, chuyển về Event Tap, xoá ViKey khỏi *Cài đặt hệ thống → Bàn phím → Nguồn nhập*, rồi chuyển `~/Library/Input Methods/ViKeyInput.app` vào Thùng rác.

## Không gõ được tiếng Việt?
Mở menu ViKey → **Chẩn đoán…**: cửa sổ này cho biết quyền Accessibility, Secure Input, ứng dụng đang nhận phím, bộ gõ khác đang chạy,... Bấm **Sao chép báo cáo** để gửi kèm khi báo lỗi (báo cáo không chứa nội dung bạn gõ).

- Khi thấy **ổ khoá trên thanh menu**, thử **⌃⌥I** trong ô văn bản thường. Nếu phím tắt bị trùng, chuyển từ menu ViKey và chọn tổ hợp khác trong *Cài đặt → Bộ gõ → Cơ chế nhập*.
- **Chẩn đoán…** hiển thị cơ chế đang dùng, thời điểm ViKey phát hiện Secure Input và ứng dụng đang ở phía trước khi phát hiện. Tên và PID do macOS báo chỉ là đầu mối vì đôi khi macOS trả về ứng dụng đang ở phía trước.
- **Mất quyền Accessibility:** vào *System Settings → Privacy & Security → Accessibility*, xoá `ViKey` bằng nút "−", rồi mở lại ViKey để cấp quyền.
- **Bộ gõ khác đang chạy:** tắt các bộ gõ tiếng Việt khác.

## Phát triển
- Build từ mã nguồn và tạo bản phát hành: xem [macOS_Build.md](macOS_Build.md).
- ViKey chỉ phát triển bản macOS. Mã nguồn bản Windows và Linux có trong [kho OpenKey](https://github.com/tuyenvm/OpenKey).

## Giấy phép
ViKey là phần mềm nguồn mở theo giấy phép [GPL-3.0](LICENSE), phát triển tiếp từ OpenKey © Mai Vũ Tuyên. Nếu bạn phân phối lại bản sửa đổi, bản đó cũng phải là nguồn mở và ghi rõ nguồn gốc.

## Tác giả OpenKey
- Mai Vũ Tuyên - maivutuyen.91@gmail.com
- Fanpage: [https://www.facebook.com/OpenKeyVN](https://www.facebook.com/OpenKeyVN)
- Ủng hộ tác giả OpenKey: [Buy me a coffee](https://tuyenvm.github.io/donate.html) · [PayPal](https://paypal.me/tuyenmai)
