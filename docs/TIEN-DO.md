# Tiến độ

## Giai đoạn 1: APK offline

- [x] Mô tả dự án
- [x] Bản mẫu lịch âm và bảng đối chiếu 1900 đến 2100
- [x] Chốt package id `top.qvtek.lichta` (tên hiển thị "Lịch", tới bản 1.1.0 là "Lịch Ta")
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
- [x] Bốn giao diện chọn trong Cài đặt, sáng và tối (chủ dự án đã duyệt màu; còn xem lại màu sáng ngoài nắng)
- [x] Phát hành bản chính thức 1.0.0 ngày 25/12/2026 (bản dựng 6; còn xem lại màu sáng ngoài nắng)

## Giai đoạn 2: Đồng bộ

- [x] Máy chủ trong `server/`: tài khoản, đồng bộ, lịch sử, xoá tài khoản; có test người này không đọc được lịch người kia
- [x] Chạy bằng một file compose, tự sao lưu mỗi ngày, đã thử khôi phục
- [x] App: màn hình đồng bộ (chủ dự án đã duyệt mẫu)
- [x] App: gửi và nhận thay đổi, chạy được khi mất mạng (đã chạy khớp với máy chủ thật trong lúc viết; chủ dự án đã đăng nhập được trên điện thoại)
- [x] Dựng trên máy chủ của chủ dự án, có HTTPS (25/12/2026, đã gọi được từ Internet)
- [ ] Thử thật giữa hai máy
- [x] Nút thêm riêng cho Sinh nhật và Giỗ, đều nhắc trước 1 ngày (chủ dự án đã duyệt mẫu)

## Giai đoạn 3: Nối Claude

- [x] Máy chủ tính ngày âm và ngày lặp khớp với app (bảng đáp án chung `shared/occurrence-test-vectors.json`)
- [x] Trang cho phép Claude (chủ dự án đã duyệt mẫu), mỗi người một chìa riêng
- [x] 12 lệnh cho Claude, đã chạy thử bằng thư viện MCP chính thức
- [x] Cập nhật máy chủ thật, nối với Claude thật, Claude thêm lịch được (26/12/2026)

## Giai đoạn 4: Widget, Windows, chia sẻ, Telegram

- [x] Widget "Hôm nay" và "Lịch tháng" có ngày âm, theo giao diện đang chọn, tự sang ngày lúc 0 giờ (gói `app/packages/lichta_widget`)
- [x] Chủ dự án duyệt mẫu widget (25/12/2026)
- [x] Widget vẽ lại theo mẫu mới, mỗi giao diện một dáng riêng (chủ dự án duyệt 26/12/2026)
- [x] Thanh kéo "Độ trong suốt của widget" trong Cài đặt, 0 là theo giao diện (chủ dự án yêu cầu 26/12/2026)
- [x] Thử widget mới trên điện thoại, đúng mẫu
- [x] Thử thanh kéo độ trong suốt trên điện thoại, chủ dự án ưng (26/12/2026)
- [ ] Bản Windows
- [ ] Chia sẻ lịch
- [ ] Nhắc qua Telegram

## Thêm theo ý chủ dự án

- [x] Đổi tên app thành "Lịch", giữ package id
- [x] Lịch vạn niên trong màn hình tháng: nạp âm, tiết khí, thần sát, trực, giờ hoàng đạo, việc nên làm và nên tránh theo trực
- [x] Chủ dự án duyệt mẫu lịch vạn niên (25/12/2026)
- [x] Thẻ "Xem ngày" (chủ dự án duyệt mẫu 26/12/2026): xem tuổi, hợp tuổi, tìm ngày tốt; tính ngay trong máy, năm sinh không gửi đi đâu
- [x] Làm lại thẻ "Xem ngày" theo mẫu mới (chủ dự án duyệt 26/12/2026): lưu tên người nhà, hình con giáp, màu hợp mệnh, la bàn hướng nhà, bảng năm năm tới, bấm để coi giải thích; năm cưới, năm sinh con; tìm ngày ba tháng một lượt kèm giờ tốt
- [ ] Thử thẻ "Xem ngày" trên điện thoại
- [ ] Thử trên điện thoại: cập nhật app xong widget tự vẽ lại, không phải xoá đặt lại (đã sửa, chờ bản dựng sau)
