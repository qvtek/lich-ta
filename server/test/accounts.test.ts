import assert from 'node:assert/strict';
import { test } from 'node:test';

import { createUser, LoginGuard } from '../src/accounts.ts';
import { openDb } from '../src/db.ts';
import { event, password, testServer } from './helpers.ts';

const { ctx, call, login, person } = testServer();

test('Hỏi thông tin không cần đăng nhập', async () => {
  const { status, json } = await call('/v1/info');
  assert.deepEqual([status, json], [200, { app: 'lichta', api: 1 }]);
});

test('Mở lại database đã có thì giữ nguyên dữ liệu', async () => {
  const me = await person();
  await (await openDb(ctx.url)).end();
  assert.equal((await call('/v1/account', undefined, me.token)).status, 200);
});

test('Chưa đăng nhập, mã sai hoặc đã đăng xuất đều bị từ chối', async () => {
  const me = await person();
  const paths: [string, unknown][] = [
    ['/v1/account', undefined],
    ['/v1/sync', { since: '', changes: [] }],
    ['/v1/password', { password, newPassword: 'moi-hoan-toan' }],
    ['/v1/account/delete', { password }],
    ['/v1/logout', {}],
  ];
  for (const [path, body] of paths) {
    assert.equal((await call(path, body)).status, 401, path);
    assert.equal((await call(path, body, 'x'.repeat(43))).status, 401, path);
  }
  await call('/v1/logout', {}, me.token);
  assert.equal((await call('/v1/account', undefined, me.token)).status, 401);
});

test('Tên không phân biệt hoa thường; sai tên hay sai mật khẩu báo như nhau', async () => {
  await createUser(ctx.db, 'Bà.Ngoại', password);
  assert.ok(await login(' bà.ngoại '));
  const answers = [];
  for (const username of ['bà.ngoại', 'không-có', 'a\0b']) {
    answers.push(
      await call('/v1/login', { username, password: 'sai rồi', device: 'x' }),
    );
  }
  for (const answer of answers) {
    assert.deepEqual(answer, { status: 401, json: { error: 'wrong_login' } });
  }
});

test('Tên trùng, tên xấu, mật khẩu ngắn thì không tạo được', async () => {
  await createUser(ctx.db, 'trung', password);
  const cases = [
    ['TRUNG', password, 'username_taken'],
    ['a b', password, 'bad_username'],
    ['x', password, 'bad_username'],
    ['nguoimoi', '1234567', 'bad_password'],
  ] as const;
  for (const [name, pass, code] of cases) {
    await assert.rejects(createUser(ctx.db, name, pass), { code });
  }
});

test('Dò mật khẩu thì bị chặn, kể cả gửi dồn cùng lúc', async () => {
  const me = await person();
  const tries = await Promise.all(
    Array.from({ length: 15 }, () =>
      call('/v1/login', {
        username: me.username,
        password: 'sai rồi nhé',
        device: 'x',
      }),
    ),
  );
  const statuses = tries.map((t) => t.status).sort();
  assert.deepEqual(statuses, [...Array(10).fill(401), ...Array(5).fill(429)]);
  // Đang bị chặn thì mật khẩu đúng cũng phải chờ, máy đã vào thì vẫn xài.
  await assert.rejects(login(me.username), /too_many_tries/);
  assert.equal((await call('/v1/account', undefined, me.token)).status, 200);
});

test('Hết thời gian chờ thì thử lại được', async () => {
  const guard = new LoginGuard(1, 20);
  guard.begin('a');
  assert.throws(() => guard.begin('A '), { code: 'too_many_tries' });
  await new Promise((resolve) => setTimeout(resolve, 30));
  guard.begin('a');
});

test('Đổi mật khẩu: đăng xuất máy khác, giữ máy đang dùng', async () => {
  const me = await person();
  const other = await login(me.username, 'Máy tính');
  const newPassword = 'mat-khau-moi';
  const change = (old: string) =>
    call('/v1/password', { password: old, newPassword }, me.token);
  assert.equal((await change('sai rồi nhé')).status, 401);
  assert.equal((await call('/v1/account', undefined, other)).status, 200);
  assert.equal((await change(password)).status, 200);
  assert.equal((await call('/v1/account', undefined, me.token)).status, 200);
  assert.equal((await call('/v1/account', undefined, other)).status, 401);
  await assert.rejects(login(me.username), /wrong_login/);
});

test('Xoá tài khoản là sạch mọi bảng, không đụng tới người khác', async () => {
  const [me, other] = [await person(), await person()];
  for (const { token } of [me, other]) {
    for (const title of ['Cũ', 'Mới']) {
      const changes = [event('e1', title, title === 'Cũ' ? 1 : 2)];
      await call('/v1/sync', { since: '', changes }, token);
    }
  }
  const wrong = { password: 'sai rồi nhé' };
  assert.equal((await call('/v1/account/delete', wrong, me.token)).status, 401);
  const done = await call('/v1/account/delete', { password }, me.token);
  assert.equal(done.status, 200);
  const rows = async (table: string, id: string) => {
    const column = table === 'users' ? 'id' : 'user_id';
    const sql = `SELECT 1 FROM ${table} WHERE ${column} = $1`;
    return (await ctx.db.query(sql, [id])).rowCount;
  };
  for (const table of ['users', 'sessions', 'records', 'history']) {
    assert.equal(await rows(table, me.id), 0, table);
    assert.equal(await rows(table, other.id), 1, table);
  }
  assert.equal((await call('/v1/account', undefined, me.token)).status, 401);
});

test('Database không giữ mật khẩu hay mã đăng nhập dạng đọc được', async () => {
  const me = await person();
  const { rows } = await ctx.db.query(
    `SELECT password_hash, encode(token_hash, 'escape') AS token
     FROM users u JOIN sessions s ON s.user_id = u.id WHERE u.id = $1`,
    [me.id],
  );
  const stored = JSON.stringify(rows);
  assert.ok(!stored.includes(password) && !stored.includes(me.token));
});
