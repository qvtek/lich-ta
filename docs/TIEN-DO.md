# Tiến độ

## Giai đoạn 1: APK offline

- [x] Mô tả dự án
- [x] Bản mẫu lịch âm và bảng đối chiếu 1900 đến 2100
- [x] Chốt package id `top.qvtek.lichta` (tên hiển thị "Lịch Ta", đổi sau được)
- [x] Tạo khung Flutter trong `app/`
- [x] Lịch âm bằng Dart, test khớp hết bảng
- [x] Actions chạy được, có APK chạy thử
- [x] Màn hình tháng có ngày âm
- [x] Database, sự kiện, công việc
- [x] Lặp theo ngày dương và ngày âm (tên bắt đầu bằng "Giỗ" tự lặp ngày âm, "Sinh nhật" tự lặp ngày dương)
- [x] Chọn ngày đầu tuần, nhớ kiểu xem lần trước
- [x] Nhắc giờ (chủ dự án thử lại trên máy thật ngày 25/12/2026, khởi động lại máy vẫn báo đúng giờ)
- [x] Xem tuần, ngày, danh sách
- [x] Sao lưu, nhập và xuất .ics (sao lưu, khôi phục đã thử đạt trên máy thật; chưa thử với file thật từ Google Lịch)
- [x] Biểu tượng app: tờ lịch có trăng
- [x] Mục Giới thiệu, hướng dẫn cài trong README
- [x] Lời giới thiệu bản phát hành (`docs/loi-phat-hanh.md`)
- [x] App bị buộc dừng thì mở lại sẽ đặt lại lời nhắc; không cho Android chép lịch lên mây
- [x] Ký APK (khoá và 2 secret đã có, đã kiểm tra đúng khoá)
- [x] Bản nháp 0.1.0: cài, khôi phục, nhắc giờ sau khi buộc dừng app đều đạt trên máy thật
- [ ] Bốn giao diện chọn trong Cài đặt, sáng và tối (code và test xong, bản nháp 0.1.2 đã dịu màu nền sáng, chờ chủ dự án thử)
- [ ] Phát hành bản chính thức 1.0.0 (build lại sau khi duyệt giao diện; bản nháp 1.0.0 cũ chưa có giao diện mới)

## Giai đoạn 2: Đồng bộ
## Giai đoạn 3: Nối Claude
## Giai đoạn 4: Widget, Windows, chia sẻ, Telegram
