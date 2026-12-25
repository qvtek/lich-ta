export type LoginProblem = 'wrong_login' | 'too_many_tries';

const problems: Record<LoginProblem, string> = {
  wrong_login: 'Tên hoặc mật khẩu không đúng.',
  too_many_tries: 'Sai quá nhiều lần. Chờ 15 phút rồi thử lại.',
};

const escape = (text: string) =>
  text.replace(/[&<>"']/g, (char) => `&#${char.charCodeAt(0)};`);

const page = (body: string) => `<!doctype html>
<html lang="vi">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>Lịch Ta</title>
<style>
:root {
  color-scheme: light dark;
  --bg: #ede2ce; --card: #fbf3e4; --ink: #2b1f17; --dim: #6d5d4e;
  --line: #d6c6aa; --red: #b8231c; --link: #b8231c;
}
@media (prefers-color-scheme: dark) {
  :root {
    --bg: #1c1613; --card: #2a211c; --ink: #f3e8d8; --dim: #b8a795;
    --line: #4d4036; --red: #c93a31; --link: #f0776d;
  }
}
* { box-sizing: border-box; }
body {
  margin: 0 auto; max-width: 420px; padding: 32px 24px;
  background: var(--bg); color: var(--ink);
  font: 16px/1.45 system-ui, sans-serif;
}
.logo {
  width: 60px; height: 60px; margin: 0 auto 14px; border-radius: 14px;
  background: var(--red); color: #fff7e6; display: grid; place-items: center;
  font-size: 28px; font-weight: 700;
}
h1 { font-size: 23px; line-height: 1.25; margin: 0 0 6px; text-align: center; text-wrap: balance; }
.note { color: var(--dim); font-size: 14px; margin: 6px 0 14px; text-align: center; text-wrap: balance; }
ul { list-style: none; margin: 0 0 16px; padding: 12px 16px; background: var(--card); border-radius: 14px; }
li { margin: 5px 0; font-size: 15px; }
.no { color: var(--dim); }
label { display: block; font-size: 14px; color: var(--dim); margin-bottom: 10px; }
input {
  display: block; width: 100%; height: 46px; margin-top: 4px; padding: 0 12px;
  border: 1px solid var(--line); border-radius: 10px;
  background: var(--card); color: var(--ink); font: inherit;
}
.problem { color: var(--link); font-size: 14px; margin: 0; }
button {
  width: 100%; min-height: 48px; margin-top: 8px; border: 0; border-radius: 24px;
  font: inherit; font-weight: 600; cursor: pointer;
}
.allow { background: var(--red); color: #fff; }
.deny { background: none; color: var(--link); }
:focus-visible { outline: 2px solid var(--link); outline-offset: 2px; }
</style>
<body>
<div class="logo" aria-hidden="true">25</div>
${body}
</body>
</html>
`;

/** Trang hỏi người dùng có cho Claude dùng lịch không. */
export function consentPage(
  client: string,
  hidden: Record<string, string>,
  username = '',
  problem?: LoginProblem,
): string {
  const inputs = Object.entries(hidden)
    .map(
      ([name, value]) =>
        `<input type="hidden" name="${escape(name)}" value="${escape(value)}">`,
    )
    .join('\n');
  return page(`<h1>Cho Claude dùng lịch của bạn?</h1>
<p class="note">Yêu cầu từ <b>${escape(client)}</b></p>
<ul>
<li>✓ Xem lịch và công việc</li>
<li>✓ Thêm, sửa, xoá sự kiện và công việc</li>
<li>✓ Đổi ngày âm dương</li>
<li class="no">✕ Không thấy mật khẩu của bạn</li>
</ul>
<form method="post" action="/oauth/authorize">
${inputs}
<label>Tên<input name="username" value="${escape(username)}" autocomplete="username" autocapitalize="none" spellcheck="false" required maxlength="100"></label>
<label>Mật khẩu<input name="password" type="password" autocomplete="current-password" required maxlength="200"></label>
${problem ? `<p class="problem" role="alert">${problems[problem]}</p>` : ''}
<button class="allow" name="action" value="allow">Đăng nhập và cho phép</button>
<button class="deny" name="action" value="deny" formnovalidate>Từ chối</button>
</form>
<p class="note">Muốn ngắt thì xoá kết nối trong Claude, hoặc đổi mật khẩu trong app Lịch Ta.</p>`);
}

export const errorPage = () =>
  page(`<h1>Yêu cầu không hợp lệ</h1>
<p class="note">Trang này chỉ mở từ Claude. Quay lại Claude rồi kết nối lại.</p>`);
