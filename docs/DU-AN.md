# Lịch: mô tả dự án

> App tên "Lịch" (tới bản 1.1.0 là "Lịch Ta"). Repo và package id `top.qvtek.lichta` giữ nguyên, vì đổi package id là thành app khác.

## 1. Mục tiêu

App lịch miễn phí cho người Việt, ai thích thì xài, thay được Google Lịch cho nhu cầu cá nhân:

- Lịch dương kèm lịch âm Việt Nam.
- Sự kiện, công việc, ghi chú, nhắc giờ.
- Giỗ, rằm, mùng 1 lặp theo ngày âm.
- Ai muốn thì nối với Claude để thêm và sắp lịch bằng câu nói.

## 2. Đã chốt

| Mục | Quyết định |
|---|---|
| Người dùng | Công khai, mọi người |
| Nền tảng | Android (APK) trước, Windows sau |
| Phát triển | Trên máy Windows, bằng Claude Code |
| Code | GitHub, build bằng GitHub Actions |

## 3. Đề xuất, làm theo nếu chủ dự án không đổi

| Mục | Đề xuất |
|---|---|
| Framework | Flutter (Dart), một bộ code cho Android và Windows |
| Repo | `qvtek/lich-ta`, public |
| Package id | `top.qvtek.lichta` |
| Database trong máy | SQLite qua Drift |
| Server | TypeScript, Postgres, Docker |
| Giấy phép | MIT |

## 4. Nguyên tắc

1. **Cài là xài.** Không bắt đăng ký, không cần mạng. Tài khoản chỉ cần khi muốn đồng bộ hoặc nối Claude.
2. **Dữ liệu nằm trong máy người dùng.** Không quảng cáo, không theo dõi.
3. **Lấy dữ liệu ra được.** Xuất và nhập `.ics`, sao lưu và khôi phục ra file.
4. **Nhắc giờ phải kêu đúng.** Đây là chỗ người dùng bỏ app nhanh nhất.

## 5. Cấu trúc repo

```
app/       Flutter
server/    API đồng bộ + MCP (giai đoạn 2 và 3)
shared/    lunar-test-vectors.json và occurrence-test-vectors.json, dùng chung cho test của app và server
tools/     lunar_reference.py, bản Python mẫu đã chạy đúng
.github/workflows/
```

## 6. Lịch âm

Dùng thuật toán thiên văn của Hồ Ngọc Đức (tính điểm sóc và trung khí), **múi giờ UTC+7**. Không dùng thư viện lịch Trung Quốc vì tính theo UTC+8, có năm lệch.

Phạm vi hỗ trợ: 1900 đến 2100. Bản mẫu chạy được nằm ở `tools/lunar_reference.py`, bảng ngày đầu mọi tháng âm nằm ở `shared/lunar-test-vectors.json`.

Đã đối chiếu 2.487 tháng với thư viện thiên văn PyEphem: lệch 3 tháng (06/1944, 12/2072, 11/2077), đều do điểm sóc rơi sát nửa đêm chưa tới 2 phút. Giữ theo thuật toán Hồ Ngọc Đức.

Cả bảng tính thống nhất theo UTC+7. Trước năm 1968 lịch in ở Việt Nam có lúc theo múi giờ khác nên có thể lệch với lịch giấy thời đó.

### Test bắt buộc

Mùng 1 Tết:

| Năm | Việt Nam (UTC+7) | Nếu tính nhầm UTC+8 |
|---|---|---|
| 1968 | 29/01/1968 | 30/01/1968 |
| 1985 | 21/01/1985 | 20/02/1985 |
| 2007 | 17/02/2007 | 18/02/2007 |
| 2025 | 29/01/2025 | giống |
| 2026 | 17/02/2026 | giống |
| 2027 | 06/02/2027 | giống |
| 2028 | 26/01/2028 | giống |
| 2030 | 02/02/2030 | 03/02/2030 |

Ngày đầu tháng nhuận:

| Tháng nhuận | Ngày dương |
|---|---|
| Nhuận 4 năm 2020 | 23/05/2020 |
| Nhuận 2 năm 2023 | 22/03/2023 |
| Nhuận 6 năm 2025 | 25/07/2025 |
| Nhuận 5 năm 2028 | 23/06/2028 |
| Nhuận 3 năm 2031 | 21/04/2031 |
| Nhuận 11 năm 2033 | 22/12/2033 |

Ngày thường: 25/12/2026 là 17/11 âm năm 2026.

Thêm test đổi dương sang âm rồi đổi ngược lại cho mọi ngày từ 1900 đến 2100.

### Lặp theo ngày âm

- Lưu quy tắc gốc (ngày âm, tháng âm, có phải tháng nhuận), không lưu sẵn ngày dương.
- Rơi vào tháng nhuận: mặc định chỉ tính tháng thường. Cho chọn "cả tháng nhuận".
- Ngày gốc thuộc tháng nhuận mà năm đó không nhuận tháng ấy: dùng tháng thường cùng số.
- Ngày 30 mà tháng chỉ có 29 ngày: lùi về 29.
- Lặp hằng tháng (mùng 1, rằm): tính cả tháng nhuận.
- Cho nhắc trước N ngày. Giỗ mặc định nhắc trước 1 ngày.

## 7. Dữ liệu

**events:** `id` (UUID), `title`, `note`, `location`, `start_at`, `end_at`, `all_day`, `timezone`, `calendar_id`, `recurrence_type` (none, solar, lunar), `rrule`, `lunar_day`, `lunar_month`, `lunar_leap`, `lunar_freq` (monthly, yearly), `lunar_include_leap`, `created_at`, `updated_at`, `deleted_at`

**event_exceptions:** `event_id`, `original_date`, `cancelled`, các trường bị sửa riêng cho lần đó

**tasks:** `id`, `title`, `note`, `due_at`, `done_at`, `priority`, `updated_at`, `deleted_at`

**reminders:** `id`, `owner_type`, `owner_id`, `minutes_before`

**calendars:** `id`, `name`, `color`

Có `updated_at` và `deleted_at` (xoá mềm) ngay từ đầu để sau này đồng bộ khỏi sửa database.

## 8. Nhắc giờ trên Android

- Dùng báo thức chính xác. Xem tài liệu Android về `USE_EXACT_ALARM` cho app lịch.
- Xin quyền thông báo lúc người dùng tạo lời nhắc đầu tiên, có giải thích.
- Android giới hạn số báo thức mỗi app: chỉ đặt cho khoảng 30 ngày tới, tự nối thêm khi mở app và qua tác vụ nền.
- Đặt lại sau khi khởi động máy, cập nhật app, đổi giờ hoặc múi giờ.
- Xiaomi, Oppo, Vivo, Samsung hay tắt app nền: có trang hướng dẫn tắt tiết kiệm pin và nút "Thử thông báo".

## 9. Các giai đoạn

### Giai đoạn 1: APK chạy offline

- Xem tháng, tuần, ngày, danh sách. Mỗi ô ngày có ngày âm; mùng 1 và rằm nổi hơn.
- Bấm vào ngày: ngày âm, can chi, ngày lễ Việt Nam.
- Thêm, sửa, xoá sự kiện và công việc.
- Lặp theo ngày dương và ngày âm.
- Nhắc giờ, sao lưu và khôi phục, nhập và xuất `.ics`.
- Giao diện sáng và tối, tiếng Việt, tuần bắt đầu thứ Hai (đổi được).

**Xong khi:** test lịch âm qua hết; lời nhắc kêu đúng giờ lúc tắt màn hình và sau khi khởi động lại máy; nhập được file xuất từ Google Lịch; APK ký tải được từ Releases.

### Giai đoạn 2: Đồng bộ (tự chọn)

- Người dùng chọn: không đồng bộ, dùng máy chủ của dự án, hoặc nhập địa chỉ máy chủ tự dựng.
- Nhiều tài khoản. Mọi truy vấn phải lọc theo người dùng, có test chứng minh người này không đọc được dữ liệu người kia.
- Máy đang offline vẫn sửa được. Trùng thì bản sửa sau thắng, giữ lịch sử để khôi phục.
- Có nút xoá tài khoản kèm toàn bộ dữ liệu.
- Server chạy bằng một file compose.

### Giai đoạn 3: Nối Claude qua MCP

- Đường dẫn `https://<tên miền>/mcp`, cổng 443, mở được từ Internet.
- Mỗi người đăng nhập bằng OAuth của server, Claude chỉ thấy lịch của người đó. Không dùng API key chung.
- Không đặt đường dẫn này sau trang đăng nhập SSO của reverse proxy. Kiểm tra tường lửa và CDN không chặn Claude.
- Đọc tài liệu connector mới nhất của Claude trước khi viết phần OAuth.
- Các tool:
  - `list_events`, `search_events`, `create_event`, `update_event`, `delete_event`
  - `list_tasks`, `create_task`, `update_task`, `complete_task`, `delete_task`
  - `find_free_time`
  - `convert_date`: đổi âm dương, để Claude khỏi tự tính
- Kết quả luôn kèm ngày dương, ngày âm, thứ và múi giờ.
- Gắn đúng nhãn tool chỉ đọc và tool xoá.

### Giai đoạn 4: Mở rộng

- Widget Android: tháng và hôm nay, có ngày âm.
- Bản Windows.
- Chia sẻ lịch cho gia đình hoặc nhóm.
- Nhắc qua Telegram.

## 10. GitHub và phát hành

- Mỗi lần push: chạy phân tích code và test.
- Chạy tay workflow "Phát hành" với số phiên bản: build APK ký, tạo bản nháp trên Releases kèm mã SHA-256. Bấm Publish mới công khai và tạo tag.
- **Đánh số:** trước khi tăng số phiên bản phải hỏi chủ dự án. Sửa nhẹ thì gom lại hoặc thay file, giữ nguyên số; tính năng mới lên 1.1, 1.2; lỗi nặng thì đề nghị tăng số. Số bản dựng trong mục Giới thiệu tự tăng để phân biệt.
- Keystore và mật khẩu nằm trong GitHub Secrets. Giữ thêm một bản sao lưu ngoài GitHub, mất là không ra bản cập nhật cài đè được.
- Repo public: không commit token, mật khẩu, địa chỉ IP nội bộ hay dữ liệu lịch thật.
- Google đang siết việc cài app từ nhà phát triển chưa xác minh, dự kiến áp dụng toàn cầu trong 2027. Trước khi phát rộng, đăng ký Android Developer Console và package id: https://developer.android.com/developer-verification

## 11. Chưa chốt

- [x] Tên app: Lịch. Package id: `top.qvtek.lichta`
- [x] Máy chủ đồng bộ: trước mắt chỉ cho nhà chủ dự án, chủ máy chủ tạo tài khoản; người khác tự dựng. Dữ liệu vẫn tách theo người để sau này mở được
- [ ] Có đưa lên Google Play không

## 12. Việc đầu tiên

1. Kiểm tra máy đã có Git và Flutter chưa, hướng dẫn cài nếu thiếu.
2. Tạo khung repo như mục 5.
3. Viết phần lịch âm cùng toàn bộ test ở mục 6. Test chưa qua thì chưa làm giao diện.
4. Dựng Actions để có APK chạy thử sớm.
5. Làm màn hình tháng có ngày âm, đưa xem thử rồi mới làm tiếp.
