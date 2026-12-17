# Film Meter

Máy đo sáng cho máy ảnh phim và máy quay phim, chạy trên Android. Giao diện tối, mang chất phim điện ảnh.

## Tải về

Mỗi lần có code mới trên nhánh `main`, GitHub tự build. File `FilmMeter-<số>.apk` nằm ở mục **Releases**: tải về điện thoại, mở để cài (cho phép "cài ứng dụng không rõ nguồn gốc" nếu máy hỏi). Khi có bản mới, app tự báo lúc mở.

## Bản 0.8 (phát hành 18/12/2026)

Hướng dẫn sử dụng đầy đủ: https://minhanh12o.github.io/film-meter/huong-dan.html

- Sổ ghi khung hình: tab Cuộn phim, mỗi cuộn có tên tự gõ, ISO, 24/27/36 kiểu. Nút Ghi khung ở màn đo lưu khẩu, tốc độ, bù sáng, ND, kính màu, giờ và nơi chụp (nếu bật). Chấm điểm sau khi tráng, ghi chú, chia sẻ bản tóm tắt hoặc bảng CSV. Chỉ lưu trên máy.
- Đo màu ánh sáng: ước lượng nhiệt độ màu từ camera, gợi ý kính 85/80A… cho phim cân bằng đèn (T) hoặc ánh sáng ngày (D), tự cộng phần bù sáng của kính đang gắn.
- Bảng "Có gì mới" hiện một lần sau khi cập nhật, nội dung lấy từ tab Tải app ở trang quản lý Film Garden.

## Bản 0.7

- Icon mới: vòng ngắm đo điểm trên nền đỏ gạch, dạng icon thích ứng (adaptive) nên hợp mọi kiểu bo góc của Android, có cả bản đơn sắc cho Android 13 trở lên.

## Bản 0.6.1

- Rút gọn dòng bản quyền: © Film Garden, Film Meter thuộc sở hữu của Film Garden.

## Bản 0.6

- Thêm ô "Về chúng tôi" ở màn Hiệu chỉnh: Film Meter do Film Garden làm, tặng cộng đồng chụp phim.
- Link tải cố định cho bản mới nhất: https://github.com/minhanh12o/film-meter/releases/latest/download/FilmMeter.apk

## Bản 0.5

- Đo nhanh hơn: số đo đổi ngay khi ánh sáng đổi (khoảng 0,1 giây), không còn chờ camera tự chỉnh sáng xong.
- Khi ánh sáng đổi mạnh, tốc độ nhảy thẳng tới số mới (ví dụ 1/60 → 1/1000) thay vì đi qua từng nấc.
- Độ sáng ảnh và thông số phơi sáng giờ được lấy từ cùng một khung hình, nên số đo đúng cả khi camera đang chỉnh.

## Bản 0.4

- Khung ngắm camera chạy mượt 30 khung/giây (hiển thị trực tiếp bằng Texture, không còn gửi ảnh JPEG).
- Số đo không còn nhảy qua lại giữa hai nấc; số tốc độ và EV chuyển động mượt khi đổi.
- Dòng trạng thái giữ chỗ cố định nên các hàng bên dưới không còn giật lên xuống.
- Vòng đo điểm trượt mượt tới chỗ vừa chạm; đổi tab không còn tắt hẳn camera rồi mở lại từ đầu.

## Bản 0.3

- Giao diện mới theo hướng tối giản Thuỵ Sĩ: nền trắng, chữ đen, khung ngắm tràn mép, tốc độ hiện số thật to, chấm đỏ đánh dấu điểm đo.
- Chạm vào ISO / khẩu / bù sáng để chọn trong danh sách, hoặc vuốt lên xuống để đổi từng nấc.
- Font Archivo (OFL) đi kèm app.

## Bản 0.2

- **Khung ngắm camera sau:** thấy rõ đang đo chỗ nào. Ba kiểu đo: Điểm (chạm vào khung để chọn), Vùng giữa, Trung bình.
- **Số đo không còn nhảy liên tục:** làm mượt và chỉ đổi khi ánh sáng đổi thật.
- **Phân biệt rõ 2 cách đo:** Camera sau (đo phản xạ, có khung ngắm) và Cảm biến trước (đo ánh sáng tới); nút ? giải thích.
- **Cập nhật ngay trong app:** bấm Cập nhật là tải và mở màn hình cài.

## Bản 0.1 có gì

- **Đo sáng 3 cách:** camera sau (đo vùng giữa hoặc trung bình cả khung), cảm biến ánh sáng (đo ánh sáng tới), nhập tay EV hoặc lux.
- **Ưu tiên khẩu hoặc ưu tiên tốc độ** (chạm ô giữa để đổi), ISO, bù sáng; bước chỉnh 1, 1/2 hoặc 1/3 stop.
- **Hiệu chỉnh & kiểm tra độ chính xác:** so với máy đo chuẩn, app tính tỉ lệ số đo nằm trong ±1/3 stop (mục tiêu ≥ 90%) và gợi ý độ lệch cho từng điện thoại.
- **Công cụ:** máy quay phim (fps + góc màn trập → T-stop), phơi lâu (kính ND, bù tương hỗ, đồng hồ đếm ngược), Sunny 16.
- Tự kiểm tra bản mới trên GitHub.

## Công thức (chuẩn APEX / ISO 2720)

| Việc | Công thức |
|---|---|
| EV100 từ thông số camera | `log2(N²/t) − log2(ISO/100)` |
| EV100 từ lux (C = 250) | `log2(lux / 2.5)` |
| EV cần đặt | `EV100 + log2(ISO/100) − bù − ND` |
| Tốc độ khi khoá khẩu | `t = N² / 2^EV` |
| Khẩu khi khoá tốc độ | `N = √(t · 2^EV)` |
| Máy quay | `t = góc / 360 / fps` |
| Bù tương hỗ (ước lượng) | `t' = t^p` khi t > 1s |

Các công thức có kiểm thử tự động trong `test/exposure_test.dart`, chạy mỗi lần build.

## Lộ trình

- Đang cân nhắc: phơi chồng, đo đèn flash, giờ vàng / giờ xanh theo vị trí.

## Cấu trúc

- `lib/exposure.dart` – toàn bộ công thức
- `lib/native.dart` – nhận số đo từ Android
- `lib/rolls.dart`, `lib/screens/rolls.dart` – sổ ghi khung hình
- `lib/colortemp.dart` – màu ánh sáng và kính lọc
- `lib/whatsnew.dart` – bảng Có gì mới sau khi cập nhật
- `android_overrides/MainActivity.kt` – đo bằng Camera2 và cảm biến ánh sáng
- `design/icons/` – 4 phương án icon (đang dùng phương án 1)
- `.github/workflows/build-apk.yml` – build, kiểm thử, đăng APK
