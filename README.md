<img width="1170" height="2532" alt="vien-4" src="https://github.com/user-attachments/assets/b7b2e8c6-eb6e-436e-b0ab-b74606e1ae27" />
<img width="1170" height="2532" alt="khoi-dong" src="https://github.com/user-attachments/assets/eafc0250-f38d-4eb8-a3ec-cfdd6f1e4724" />
<img width="1170" height="2532" alt="f85c9f9f-5c9b-4695-afe1-6a0e42d54124" src="https://github.com/user-attachments/assets/995a1e5b-0615-436f-bacc-b9d290b3a7ee" />
<img width="1170" height="2532" alt="0af7fbdc-1d34-4737-97f0-ad4c61c66a7a" src="https://github.com/user-attachments/assets/8a993f22-e5ed-4b83-8f23-f4cc2f0c9c7e" />
# Lịch TNUT

Ứng dụng iPhone (iOS 18.0 trở lên, gồm 18.5) dùng cổng sinh viên portal.tnut.edu.vn: lịch học, lịch thi, điểm, học phí và các chức năng khác, có widget.
Đây là ứng dụng cá nhân, không phải sản phẩm chính thức của trường.

## Giao diện

- Khung lịch học xem được theo **Tuần**, **Tháng** hoặc **Năm**. Chấm xanh là ngày học, chấm cam là ngày thi. Xem tháng hoặc năm xa thì ứng dụng tự tải thêm học kỳ đó và lưu trên máy.
- Quanh khung lịch có viền sáng chạy, một vòng 4 giây. Bật **Giảm chuyển động** của iPhone thì viền và các hiệu ứng rung sẽ tắt.
- Nút mặt trăng, mặt trời ở góc trên đổi nền sáng hoặc đen. Chọn trùng với cài đặt của iPhone thì ứng dụng lại tự đổi theo máy.

## Các widget

| Widget | Cỡ | Nội dung |
|---|---|---|
| Lịch học | nhỏ, vừa, lớn, màn hình khoá | Buổi đang học và các buổi sắp tới |
| Thời khoá biểu tuần | vừa, lớn | Cả tuần; học xong tuần này thì chuyển sang tuần sau |
| Lịch thi | nhỏ, vừa, lớn, màn hình khoá | Môn sắp thi, phòng, số ngày còn lại |

Widget dùng chung kiểu kính và giọt nước với ứng dụng, và đổi sáng hoặc đen theo nút trong ứng dụng. iOS không cho widget chạy hiệu ứng liên tục, nên vệt sáng trên viền widget tuần đứng yên.

Thêm widget xong, mở ứng dụng vài giây để widget lấy lịch. Tab **Tài khoản**, mục **Widget** cho biết widget đã nhận lịch chưa.

## Tab Học vụ

| Mục | Cách dùng |
|---|---|
| Điểm, Học phí, Chương trình, Thông báo | Màn hình riêng trong ứng dụng, chỉ để xem |
| Đóng học phí | Mở trang thanh toán của trường ngay trong ứng dụng, rồi sang trang ngân hàng |
| Đăng ký môn, đơn từ, hoá đơn, khảo sát… | Danh sách lấy từ menu của tài khoản trên cổng; bấm vào là mở đúng trang đó, đã đăng nhập sẵn |

- Trên trang của trường, nút **⋯** có tải lại và in hoặc lưu PDF. Tệp tải về mở ngay để xem, lưu hoặc chia sẻ.
- Tên trang đang mở luôn hiện ở đầu màn hình. Hãy nhìn tên đó trước khi nhập thông tin ngân hàng.
- Ứng dụng theo đúng quy định xem điểm của trường: nếu trường khoá điểm tới khi làm khảo sát, ứng dụng cũng khoá và có nút mở khảo sát.
- Mục nào cổng không mở cho tài khoản của bạn thì ứng dụng cũng không xem được.

## Thông báo nhắc lịch

Ứng dụng nhắc vào ngày trước mỗi ngày có lịch học hoặc lịch thi, mặc định lúc 20:00. Đổi giờ, tắt hoặc gửi thử trong tab **Tài khoản**.
Thông báo được đặt sẵn trên máy cho tối đa 60 lần nhắc tới và được đặt lại mỗi khi lịch cập nhật.

## Tạo file cài đặt (IPA) từ Windows

Apple chỉ cho build ứng dụng iOS trên máy Mac, nên ta dùng máy Mac miễn phí của GitHub.

1. Tạo tài khoản tại github.com, rồi tạo một repository mới.
2. Chọn **uploading an existing file**, kéo toàn bộ nội dung *bên trong* thư mục `LichTNUT` vào, kể cả thư mục `.github`. Bấm **Commit changes**.
3. Nếu `.github` không được tải lên: chọn **Add file → Create new file**, đặt tên `.github/workflows/build.yml` và dán nội dung file cùng tên vào.
4. Mở thẻ **Actions**, chờ **Build IPA** chạy xong.
5. Mở lần chạy đó, tải `LichTNUT-ipa` ở mục **Artifacts** và giải nén để lấy `LichTNUT.ipa`.

Mã nguồn không chứa mật khẩu. Đừng thêm tài khoản của bạn vào repository.

Mỗi lần đổi code, mục **Chụp thử giao diện** trong thẻ Actions chạy ứng dụng với lịch mẫu trên iPhone giả lập; ảnh nằm trong tệp `anh-chup-thu.html` ở cuối trang của lượt chạy.

## Cài lên iPhone

1. Cài Sideloadly hoặc AltStore từ trang chính thức của họ trên máy Windows.
2. Cắm iPhone, mở `LichTNUT.ipa` và cài bằng Apple ID của bạn. Không chọn tuỳ chọn gỡ app extension/plugin, vì đó chính là widget.
3. Trên iPhone, tin cậy chứng chỉ trong **Cài đặt → Cài đặt chung → VPN & Quản lý thiết bị**, và bật **Quyền riêng tư & Bảo mật → Chế độ nhà phát triển**.
4. Mở ứng dụng, đăng nhập, rồi nhấn giữ màn hình chính để thêm widget “Lịch TNUT”.

Với Apple ID miễn phí, ứng dụng hết hạn sau 7 ngày và phải cài lại. Tài khoản Apple Developer trả phí thì dùng được một năm.

Nếu có máy Mac: `brew install xcodegen && xcodegen generate`, mở `LichTNUT.xcodeproj`, chọn Team cho cả hai target rồi bấm Run. Nếu Xcode báo trùng mã, đổi `vn.lichtnut.app` trong `project.yml`, `Shared/SnapshotStore.swift` và `App/AppModel.swift`.

## Cách hoạt động

- Ứng dụng đăng nhập và gọi đúng các API mà trang của trường đang dùng. Các màn hình trong ứng dụng chỉ đọc dữ liệu; mọi việc gửi đi (đăng ký, thanh toán, khảo sát) làm trên trang của trường.
- Ứng dụng không đọc hay lưu thông tin thẻ và tài khoản ngân hàng.
- Điểm và học phí chỉ giữ trong bộ nhớ khi ứng dụng đang mở, không ghi xuống máy.
- Token được lưu trong Keychain của máy; mật khẩu chỉ được lưu khi bật “Ghi nhớ đăng nhập”.
- Lịch được lưu trên máy, nên widget xem được khi mất mạng.
- Sideloadly với Apple ID miễn phí không cấp App Group. Vì vậy widget lấy lịch từ ứng dụng qua 127.0.0.1 (đã mã hoá) lúc ứng dụng đang chạy, rồi tự lưu một bản.
- Lịch cập nhật khi mở ứng dụng (nếu bản cũ quá 1 giờ), khi kéo xuống, và ngầm khi iOS cho phép.
- Nếu trường đổi API, sửa `Shared/PortalClient.swift`, `Shared/PortalParser.swift` (lịch), `Shared/PortalServices.swift` và `Shared/PortalRecords.swift` (các mục khác).
