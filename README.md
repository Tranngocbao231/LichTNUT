# Lịch TNUT

Ứng dụng iPhone (iOS 18.0 trở lên, gồm 18.5) xem lịch học và lịch thi từ portal.tnut.edu.vn, có widget.
Đây là ứng dụng cá nhân, không phải sản phẩm chính thức của trường.

## Các widget

| Widget | Cỡ | Nội dung |
|---|---|---|
| Lịch học | nhỏ, vừa, lớn, màn hình khoá | Buổi đang học và các buổi sắp tới |
| Thời khoá biểu tuần | vừa, lớn | Cả tuần; học xong tuần này thì chuyển sang tuần sau |
| Lịch thi | nhỏ, vừa, lớn, màn hình khoá | Môn sắp thi, phòng, số ngày còn lại |

## Tạo file cài đặt (IPA) từ Windows

Apple chỉ cho build ứng dụng iOS trên máy Mac, nên ta dùng máy Mac miễn phí của GitHub.

1. Tạo tài khoản tại github.com, rồi tạo một repository mới.
2. Chọn **uploading an existing file**, kéo toàn bộ nội dung *bên trong* thư mục `LichTNUT` vào, kể cả thư mục `.github`. Bấm **Commit changes**.
3. Nếu `.github` không được tải lên: chọn **Add file → Create new file**, đặt tên `.github/workflows/build.yml` và dán nội dung file cùng tên vào.
4. Mở thẻ **Actions**, chờ **Build IPA** chạy xong.
5. Mở lần chạy đó, tải `LichTNUT-ipa` ở mục **Artifacts** và giải nén để lấy `LichTNUT.ipa`.

Mã nguồn không chứa mật khẩu. Đừng thêm tài khoản của bạn vào repository.

## Cài lên iPhone

1. Cài Sideloadly hoặc AltStore từ trang chính thức của họ trên máy Windows.
2. Cắm iPhone, mở `LichTNUT.ipa` và cài bằng Apple ID của bạn. Không chọn tuỳ chọn gỡ app extension/plugin, vì đó chính là widget.
3. Trên iPhone, tin cậy chứng chỉ trong **Cài đặt → Cài đặt chung → VPN & Quản lý thiết bị**, và bật **Quyền riêng tư & Bảo mật → Chế độ nhà phát triển**.
4. Mở ứng dụng, đăng nhập, rồi nhấn giữ màn hình chính để thêm widget “Lịch TNUT”.

Với Apple ID miễn phí, ứng dụng hết hạn sau 7 ngày và phải cài lại. Tài khoản Apple Developer trả phí thì dùng được một năm.

Nếu có máy Mac: `brew install xcodegen && xcodegen generate`, mở `LichTNUT.xcodeproj`, chọn Team cho cả hai target rồi bấm Run. Nếu Xcode báo trùng mã, đổi `vn.lichtnut.app` trong `project.yml`, `Shared/SnapshotStore.swift` và `App/AppModel.swift`.

## Cách hoạt động

- Ứng dụng đăng nhập và gọi đúng các API mà trang của trường đang dùng, chỉ để đọc lịch.
- Token được lưu trong Keychain của máy; mật khẩu chỉ được lưu khi bật “Ghi nhớ đăng nhập”.
- Lịch được lưu trên máy, nên widget xem được khi mất mạng.
- Lịch cập nhật khi mở ứng dụng (nếu bản cũ quá 1 giờ), khi kéo xuống, và ngầm khi iOS cho phép.
- Nếu trường đổi API, sửa `Shared/PortalClient.swift` và `Shared/PortalParser.swift`.
