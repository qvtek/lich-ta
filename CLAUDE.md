# Lịch Ta

App lịch âm dương cho người Việt. Flutter, Android trước, Windows sau. Miễn phí, mã nguồn mở.

@docs/DU-AN.md

## Đang ở đâu

Xem và cập nhật `docs/TIEN-DO.md` sau mỗi phần làm xong.

## Luật làm việc

- Làm đúng thứ tự giai đoạn trong `docs/DU-AN.md`. Không viết server khi giai đoạn 1 chưa xong.
- Phần lịch âm phải khớp toàn bộ `shared/lunar-test-vectors.json`. Test sai thì sửa code, không sửa file dữ liệu.
- Mỗi tính năng có test. Trước khi commit: `dart format`, `flutter analyze`, `flutter test`, chạy trong `app/`.
- Tra phiên bản mới nhất của Flutter và các gói trước khi thêm, đừng ghi theo trí nhớ.
- Commit nhỏ, ghi rõ đã làm gì.
- Tác giả commit là `qvtek` với email ẩn của GitHub (đặt `user.name`, `user.email` trong git của repo, tắt `commit.gpgsign`), không dùng email thật. Không ghi dòng `Co-Authored-By` hay `Claude-Session` vào commit.
- Repo public: không commit keystore, mật khẩu, token, IP nội bộ hay lịch thật của ai.
- Chữ trên giao diện để trong file ngôn ngữ, mặc định tiếng Việt.

## Lệnh

```
python tools/lunar_reference.py    # sinh lại bảng lịch âm
cd app
flutter pub get
flutter analyze
flutter test
flutter run
flutter build apk --release
```
