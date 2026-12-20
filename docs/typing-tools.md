# Trợ lý gõ

Mở **Cài đặt → Trợ lý gõ** để đổi hoặc tắt từng phím tắt, quản lý từ điển và bật nhận diện chuỗi kỹ thuật. Các phím tắt mặc định dùng Control + Option.

| Phím | Hành động |
| --- | --- |
| ⌃⌥V | Bật Tiếng Việt; không đảo qua English nếu đang bật |
| ⌃⌥E | Bật English; không đảo qua Tiếng Việt nếu đang bật |
| ⌃⌥L | English tạm thời cho cả cụm, đến Enter, Esc, click hoặc chuyển ứng dụng; nhấn lại để kết thúc sớm |
| ⌃⌥R | Bảng sửa từ trước con trỏ hoặc đoạn đã chọn |

Trong bảng, dùng ↑/↓ để chọn, Enter để chèn, Esc để đóng. Phím tắt mới cần có phím bổ trợ và một phím chữ hoặc Space. Khi bị trùng, phím chuyển Việt/English và chuyển mã cũ có ưu tiên; cài đặt hiển thị cảnh báo.

## Chuyển Việt–Anh bằng Fn / 🌐

Trong **Cài đặt hệ thống → Bàn phím**, đặt **Press Fn / 🌐 key to → Do Nothing**. Sau đó vào **ViKey → Cài đặt → Bộ gõ → Phím tắt**, bật **Chuyển Việt / English bằng Fn / 🌐**. Tuỳ chọn mặc định tắt, dùng song song với phím tắt chuyển chế độ đang có.

Khi bật, ViKey đọc chức năng Fn của macOS. Nếu đang dùng để chuyển nguồn nhập, mở emoji hoặc đọc chính tả, ViKey hiện hộp thoại cảnh báo với nút **Mở cài đặt Bàn phím…** và **Để sau**. Cảnh báo vẫn hiện dưới công tắc và tự cập nhật khi bạn quay lại ViKey sau khi sửa. Nếu cấu hình chưa được lưu hoặc không đọc được, thông báo sẽ ghi **Chưa xác định chức năng Fn / 🌐**, không khẳng định có xung đột.

**Hai cài đặt Fn khác nhau:** ở màn **Bàn phím** chính, chọn **Press Fn / 🌐 key to → Do Nothing**. Còn trong **Keyboard Shortcuts → Modifier Keys**, phím **Globe / Fn** phải giữ vai trò **Globe / Fn**. Nếu chọn **No Action** ở Modifier Keys, macOS sẽ vô hiệu hoá Fn và ViKey không nhận được phím. ViKey cũng cảnh báo khi phát hiện Fn bị tắt hoặc đổi vai trò trong cấu hình của bàn phím đang kết nối.

Nút **Mở cài đặt Bàn phím…** giữ nguyên cửa sổ ViKey và đưa cửa sổ đó về phía trước sau khi bạn đóng System Settings. Nếu bạn chủ động chuyển sang ứng dụng khác hoặc đóng cửa sổ ViKey, ViKey sẽ huỷ việc tự quay lại.

Nhấn rồi thả riêng Fn để chuyển một lần giữa Tiếng Việt và English. Nếu giữ Fn cùng Delete, mũi tên, F1–F12, phím bổ trợ hoặc click chuột, ViKey giữ chức năng của tổ hợp và không chuyển chế độ. Bàn phím cần gửi sự kiện Fn cho macOS; một số bàn phím ngoài xử lý Fn hoàn toàn trong phần cứng.

## Gõ Việt–Anh và từ điển

Trong **Từ điển cá nhân**, nhập `pass`, `Notion` hoặc `SKU123` vào ô có khung **Từ, tên hoặc mã** (hiển thị ví dụ `pass`). Để trống **Gợi ý sửa** nếu muốn giữ nguyên từ. Để trống **Ứng dụng áp dụng** để dùng chung, hoặc bấm **Chọn ứng dụng…** để giới hạn phạm vi. Bấm **Lưu từ**; từ vừa lưu sẽ xuất hiện trong bảng phía trên.

Tên nhiều từ được bảo vệ từng từ. ViKey trả lại phím gốc khi kết thúc bằng Space, Tab hoặc Enter; khi đang gõ vẫn có thể thấy dấu tạm thời.

Bật **Giữ nguyên chuỗi kỹ thuật** nếu thường xuyên nhập email, URL, tên file, mã sản phẩm và camelCase. Các mẫu hỗ trợ gồm `user@example.com`, `https://example.vn`, `www.example.com`, `file_name`, `main.swift`, `camelCase`, `SKU-123`. Đây là nhận diện cú pháp, nên vẫn nên thêm thuật ngữ không thuộc các mẫu vào từ điển. Tính năng trả phím gốc áp dụng cho Unicode dựng sẵn; các bảng mã khác giữ cơ chế gõ hiện tại.

Điền **Gợi ý sửa** để thêm một cặp riêng, ví dụ `nguyn` → `Nguyễn`. Cặp này xuất hiện khi mở bảng sửa chữ; không tự thay từ trong khi nhập. Nút **Ghi nhớ gợi ý** trong bảng lưu cặp đang chọn cho ứng dụng nguồn.

ViKey không tự học nội dung đã gõ và không lưu lịch sử nhập. Bộ đệm nhận diện từ chỉ nằm trong bộ nhớ, giới hạn 128 ký tự, xoá khi kết thúc từ, xoá/sửa bằng phím, đổi vị trí hoặc đổi ứng dụng. Secure Input và ô nhập mật khẩu chặn trợ lý gõ.

## Sửa chữ và gợi ý theo yêu cầu

Ví dụ, gõ nhầm `chaof` khi ở English, nhấn ⌃⌥R rồi chọn **Gõ lại bằng Telex** để nhận `chào`. Có thể bôi đen nhiều từ rồi mở bảng. Phần xem trước được tính trong một phiên riêng, giữ nguyên cấu hình và từ đang gõ của bộ máy gõ.

Các lựa chọn gồm Telex/VNI, thêm dấu, hoàn thành từ, từ gần đúng và bỏ dấu. Từ điển cơ bản đi kèm còn nhỏ; tên riêng hoặc thuật ngữ chuyên ngành nên thêm vào từ điển cá nhân. Đoạn không dấu có nhiều cách hiểu, vì vậy hãy kiểm tra bản xem trước. Gợi ý không dùng mô hình ngôn ngữ hoặc dịch vụ mạng.

Bảng luôn hiện nội dung gốc sẽ thay. Trước khi chèn, ViKey quay lại ứng dụng nguồn rồi so khớp ô nhập, nội dung và vùng chọn. Nếu đã thay đổi, ViKey giữ kết quả trong bảng để sao chép và yêu cầu đặt lại con trỏ. ViKey không dùng thao tác xoá từ hoặc Select All khi không biết vị trí nhập. Chèn tối đa 8.192 đơn vị UTF-16, không sửa clipboard. Nội dung dài hơn dùng nút **Sao chép**.

**Hoàn tác lần chèn trước** xuất hiện sau khi ViKey xác nhận được kết quả chèn. Hoàn tác cũng kiểm tra nội dung và vị trí; nếu đã chỉnh sửa tiếp, hãy dùng chức năng Undo của ứng dụng khi được hỗ trợ.

## Macro

Mọi giá trị động dùng chung macro: gõ từ tắt rồi Space để tự chèn trong ứng dụng. Ví dụ `;al` chèn ngày âm hôm nay, `;tinh:2+3` chèn `5`, `;tien:1250000` chèn số tiền bằng chữ. Quản lý trong **Cài đặt → Gõ tắt → Bảng gõ tắt…**, có mẫu và xem trước kết quả.

Từ điển của Trợ lý gõ dùng để giữ thuật ngữ hoặc cung cấp gợi ý sửa khi nhấn ⌃⌥R. Nội dung cần tự thay sau Space được khai báo trong tab Gõ tắt. Xem [hướng dẫn macro](macros.md) cho cú pháp, biến và các mẫu có sẵn.

## Kiểm tra khi phát triển

`scripts/run-tests.sh` kiểm tra bộ máy gõ, phiên xem trước, từ điển theo ứng dụng, nhận diện chuỗi, gợi ý dấu/gần đúng, công cụ, các mốc lịch âm và kiểm tra vị trí chèn. Build ứng dụng đầy đủ bằng Xcode để kiểm tra cầu nối Swift/Objective-C++ và giao diện.

`scripts/run-typing-tools-smoke.sh` chạy thêm kiểm tra callback nhận phím và giao diện sáng/tối trong một ứng dụng thử riêng. Cần phiên macOS đang đăng nhập có màn hình; toàn bộ phím thử được bộ thu nội bộ giữ lại, không gửi sang ứng dụng khác. Ảnh kiểm tra được lưu trong `build/typing-tools-*.png`.
