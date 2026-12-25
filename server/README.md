# Máy chủ đồng bộ Lịch Ta

Giữ lịch chung giữa nhiều máy của cùng một người. Không bắt buộc: không có máy chủ thì app vẫn chạy đủ.

Không có trang đăng ký. Chủ máy chủ tạo tài khoản cho từng người bằng lệnh.

## Dựng

Cần Docker có Compose.

```bash
git clone https://github.com/qvtek/lich-ta.git && cd lich-ta/server
```

```bash
umask 077; echo "POSTGRES_PASSWORD=$(openssl rand -hex 24)" > .env
```

```bash
docker compose up -d --build
```

Máy chủ nghe ở `127.0.0.1:8080`. Trỏ reverse proxy (Caddy, Nginx, Cloudflare Tunnel...) có **HTTPS** vào đó. Muốn đổi địa chỉ thì xem `.env.example`.

Máy đã có Traefik (đọc nhãn Docker) thì không cần bước trỏ: điền phần Traefik trong `.env` theo `.env.example` rồi chạy lại lệnh trên. Đừng gắn trang đăng nhập SSO trước địa chỉ này, app sẽ không vào được.

## Tài khoản

```bash
docker compose exec server node src/cli.ts add TÊN
```

Lệnh in ra mật khẩu một lần. Các lệnh khác: `list`, `reset TÊN`, `remove TÊN --yes`.

## Nối Claude

Cần máy chủ mở được từ Internet qua HTTPS, không nằm sau trang đăng nhập SSO.

1. Vào [Connectors](https://claude.ai/customize/connectors) trên web hoặc app máy tính, thêm custom connector với địa chỉ `https://<tên miền>/mcp`.
2. Bấm kết nối, gõ tên và mật khẩu Lịch Ta trên trang hiện ra rồi bấm **Đăng nhập và cho phép**.

Claude Code thì chạy `claude mcp add --transport http lich-ta https://<tên miền>/mcp`, rồi gõ `/mcp` để đăng nhập.

Mỗi người chỉ thấy lịch của chính mình. Claude giữ một chìa riêng, không đọc được mật khẩu và không đổi được tài khoản. Đổi mật khẩu là ngắt Claude.

## Cập nhật

```bash
git pull && docker compose up -d --build
```

## Sao lưu

Mỗi ngày một bản trong `backups/`, giữ 14 bản. Nên chép thư mục này sang chỗ khác. Trong đó có lịch của mọi người, giữ như giữ mật khẩu.

Khôi phục, thay `TÊN-FILE` bằng bản muốn lấy lại:

```bash
docker compose stop server
```

```bash
docker compose exec backup pg_restore --clean --if-exists --single-transaction -d lichta /backups/TÊN-FILE
```

```bash
docker compose start server
```

Lần đồng bộ kế tiếp, mỗi máy tự gửi lại phần máy chủ còn thiếu.

## API

Gửi và nhận JSON. Trừ `info` và `login`, mọi đường dẫn cần `Authorization: Bearer <token>`.

| Đường dẫn | Việc |
|---|---|
| `GET /v1/info` | `{app, api}`, để app biết đúng máy chủ Lịch Ta |
| `POST /v1/login` | `{username, password, device}` → `{token, username}` |
| `POST /v1/logout` | Đăng xuất máy này |
| `GET /v1/account` | `{username}` |
| `POST /v1/password` | `{password, newPassword}`, đăng xuất các máy khác |
| `POST /v1/account/delete` | `{password}`, xoá tài khoản kèm toàn bộ dữ liệu |
| `POST /v1/sync` | `{since, changes}` → `{cursor, more, reset, changes}` |

`changes` gồm `{kind, id, updatedAt, deletedAt, data}`, tối đa 500 mục mỗi lần; `kind` là `calendar`, `event`, `exception`, `task`, `reminder`. Lần đầu `since` để chuỗi rỗng, lần sau gửi lại `cursor` vừa nhận. `more` là còn nữa, gọi tiếp. `reset` là máy chủ vừa chạy lại (có thể sau khi khôi phục bản cũ), app gửi lại mọi thứ đang có.

Claude vào ở `/mcp` (MCP qua Streamable HTTP), đăng nhập theo OAuth 2.1 ở `/oauth/*`. Mã đăng nhập chỉ gửi về địa chỉ của Claude, xem `src/oauth.ts`.

Trùng thì bản có `updatedAt` sau thắng; bản thua giữ 90 ngày trong bảng `history`.

## Phát triển

Cần Node 22.18 trở lên và một Postgres để test (`TEST_DATABASE_URL`, mặc định `postgres://postgres:postgres@localhost:5432/postgres`).

```bash
npm ci && npm run check && npm test
```
