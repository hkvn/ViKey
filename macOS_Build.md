## Build ViKey cho macOS

Yêu cầu:
- macOS 13 trở lên.
- Xcode 15 trở lên (đã thử với Xcode 26).
- Một chứng chỉ ký mã trong Keychain: "Apple Development" (tạo miễn phí trong Xcode → Settings → Accounts) hoặc "Developer ID Application".

Dự án Xcode: `Sources/OpenKey/macOS/OpenKey.xcodeproj`, scheme `OpenKey`, sản phẩm là `ViKey.app`.

Target `OpenKey` tự build và ký `ViKeyInput.app`, đóng gói tại `ViKey.app/Contents/Helpers/`. Cả hai cùng biên dịch bộ xử lý C++ trong `Sources/OpenKey/engine`. Lần đầu chuyển sang IMK, dù tự động hay bằng **⌃⌥I**, ViKey chép helper vào `~/Library/Input Methods/` và đăng ký với macOS. Nếu macOS chưa cập nhật danh sách nguồn nhập, ViKey mở lại một lần và kiểm tra lại Secure Input trước khi tiếp tục chuyển tự động.

### Build bằng dòng lệnh

```sh
cd Sources/OpenKey/macOS
xcodebuild -project OpenKey.xcodeproj -scheme OpenKey -configuration Release \
  CODE_SIGN_IDENTITY="Apple Development: you@example.com (XXXXXXXXXX)" \
  CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=<TEAM_ID> PROVISIONING_PROFILE_SPECIFIER="" \
  build
```

`TEAM_ID` là giá trị `OU` của chứng chỉ:

```sh
security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject
```

Nếu build trong Xcode, hãy chọn team của bạn trong *Signing & Capabilities*.

### Chạy kiểm thử

```sh
scripts/run-tests.sh
```

- `Tests/engine`: bộ gõ (Telex, VNI, chính tả, cách đặt dấu), công cụ chuyển mã, gõ tắt (cả giá trị tự động như `{date}`), bộ nhớ theo ứng dụng, chuyển đổi UTF-8. Viết bằng C++, không cần Xcode project.
- `Tests/inputmethod` kiểm tra phím tắt Carbon, chọn và khôi phục nguồn nhập, ghép chữ và chuyển cài đặt khi đang gõ. Các bài kiểm thử dùng nguồn nhập và ứng dụng giả lập, không đổi bàn phím hệ thống.
- `Tests/settings`: logic của cửa sổ Cài đặt (phím tắt, các tuỳ chọn), đọc file gõ tắt của UniKey / EVKey / macOS, đồng bộ gõ tắt qua thư mục. Dùng bản giả của AppDelegate nên không đụng tới cài đặt thật.

### Kiểm tra chuyển cơ chế trên máy

Để đo thời gian chuyển hai chiều, mở ViKey, bật **Tự chuyển theo Secure Input** và chọn ABC. Chạy lệnh sau từ thư mục gốc khi Secure Input đang tắt. Để bàn phím nghỉ khoảng 6 giây.

```sh
mkdir -p build
clang -fobjc-arc -I Sources/OpenKey/macOS/InputMethod -framework Cocoa -framework Carbon \
  Tests/macos/AutomaticInputSwitchSmoke.m -o build/auto-switch-smoke
build/auto-switch-smoke
```

Bài thử này tạo hai yêu cầu Secure Input thật, cách nhau 0,8 giây. Nó chỉ quan sát nguồn nhập do ViKey chọn và chỉ nhả yêu cầu của tiến trình thử. Vì có tác động đến bàn phím đang dùng, bài thử được chạy riêng ngoài `scripts/run-tests.sh`.

Để kiểm tra cả việc gõ và phím tắt, làm theo các bước sau.

1. Mở ViKey, chọn ABC, Telex và tiếng Việt. Bật **Tự chuyển theo Secure Input** trong menu ViKey.
2. Bật Secure Keyboard Entry của Terminal. Đợi chữ **i** xuất hiện trên biểu tượng ViKey. Trong ô văn bản thường đang ở chế độ **V**, gõ `chaof tieengs vieetj` kèm dấu cách. Kiểm tra kết quả `chào tiếng việt` và trạng thái IMK trong *Chẩn đoán…*.
3. Tắt rồi bật lại Secure Keyboard Entry trong vòng một giây. ViKey phải giữ IMK. Khi tắt liên tục hơn hai giây và ngừng gõ, kiểm tra chữ **e**, bố cục ABC và kết quả gõ bằng Event Tap.
4. Nhấn **⌃⌥I**. Kiểm tra IMK vẫn được giữ sau khi chờ và đổi ứng dụng. Bật rồi tắt Secure Keyboard Entry, kiểm tra ViKey tự trở lại Event Tap. Tắt tuỳ chọn tự động và thử lại hai chiều bằng **⌃⌥I**. Khôi phục cài đặt ban đầu sau khi thử.

### Luồng bắt phím và nhật ký

- `VKInputSources` đăng ký phím chuyển cơ chế qua Carbon. Khi macOS chọn nguồn nhập ViKey, Event Tap ngừng xử lý phím. IMK nhận phím từ ứng dụng qua `IMKInputController` và đọc cài đặt từ miền `com.hkvn.vikey`. Thông báo giữa hai tiến trình chỉ báo thay đổi cài đặt hoặc ngôn ngữ.

- ViKey nhận phím trên một luồng riêng (`OpenKeyManager`), để cửa sổ hay hộp thoại trên luồng chính không làm chậm việc gõ. Bộ gõ và dữ liệu dùng chung (gõ tắt, bộ nhớ theo ứng dụng, phiên gõ) được bảo vệ bằng `ENGINE_LOCK` (xem `Engine.h`). Luồng bắt phím không bao giờ chờ luồng chính, chỉ gửi việc bằng `dispatch_async`.
- Nhật ký dùng `VKLog` (`Logging.h`): hiện trong cửa sổ *Chẩn đoán…* và trong Console.app với subsystem `com.hkvn.vikey`. Không bao giờ ghi nội dung người dùng gõ.

  ```sh
  log show --last 1h --predicate 'subsystem == "com.hkvn.vikey"' --style compact
  ```

GitHub Actions (`.github/workflows/macos.yml`) chạy kiểm thử và build ViKey khi một bản phát hành được publish trên GitHub, để kiểm tra bản đó build được trên máy sạch. Có thể chạy tay bằng nút **Run workflow** trong tab Actions. Script phát hành cũng chạy kiểm thử trên máy của bạn trước khi build.

### Vì sao nên ký bằng chứng chỉ thật

macOS ghi nhớ quyền Accessibility theo chữ ký của ứng dụng. Nếu ký ad-hoc (`CODE_SIGN_IDENTITY="-"`), mỗi bản build có chữ ký khác nhau, nên phải cấp quyền lại sau mỗi lần build. Ký bằng cùng một chứng chỉ thì quyền được giữ khi build lại hoặc cập nhật.

## Tạo bản phát hành trên GitHub

Script `scripts/release-macos.sh` làm toàn bộ việc phát hành trên máy Mac của bạn, chứng chỉ không rời khỏi máy:

```sh
scripts/release-macos.sh 2.1.0 --dry-run   # chỉ build và đóng gói, để kiểm tra
scripts/release-macos.sh 2.1.0             # phát hành thật
```

Tuỳ chọn:
- `--draft`: tạo bản nháp trên GitHub. Người dùng và chức năng kiểm tra bản mới chưa thấy bản này cho đến khi bạn bấm Publish.
- `--notes FILE`: dùng nội dung FILE làm ghi chú phát hành (mặc định: danh sách commit từ bản phát hành trước).
- `--yes`: không hỏi lại trước khi phát hành.
- Biến môi trường `VIKEY_SIGN_IDENTITY`: chọn chứng chỉ khác (mặc định: "Developer ID Application" nếu có, nếu không thì "Apple Development").

Script sẽ:
1. Kiểm tra: `gh` đã đăng nhập, không có thay đổi chưa commit, tag `v<version>` chưa tồn tại.
2. Build `ViKey.app` với phiên bản mới và số build tăng thêm 1, ký bằng chứng chỉ của bạn.
3. Đóng gói `ViKey-<version>.dmg`, `ViKey-<version>.zip` và `SHA256SUMS.txt` vào `build/release/<version>/`.
4. Hỏi lại, rồi commit phiên bản mới ("Release ViKey <version>"), tạo tag `v<version>`, push nhánh hiện tại và tag lên `origin`.
5. Tạo GitHub release với các file trên và ghi chú cài đặt.

Chức năng kiểm tra bản mới trong ViKey đọc bản phát hành mới nhất của `hkvn/ViKey` (bỏ qua bản nháp), so sánh với phiên bản đang chạy, rồi mở trang tải về nếu có bản mới.

Quy trình gợi ý: làm việc trên nhánh `dev`, merge vào `master`, rồi chạy script trên `master`.

### Lưu ý về Gatekeeper

Bản phát hành được ký bằng chứng chỉ "Apple Development" nhưng chưa được Apple notarize, nên lần đầu mở, người dùng phải vào *System Settings → Privacy & Security* và bấm **Open Anyway**. Muốn bỏ bước này, cần chứng chỉ "Developer ID Application" (Apple Developer Program) và notarize bản build.
