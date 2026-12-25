import assert from 'node:assert/strict';
import { test } from 'node:test';

import { at, event, testServer } from './helpers.ts';

const { ctx, call, login, person, restart } = testServer();

async function sync(token: string, since: string, changes: unknown[] = []) {
  const { status, json } = await call('/v1/sync', { since, changes }, token);
  assert.equal(status, 200, JSON.stringify(json));
  return json as {
    cursor: string;
    more: boolean;
    reset: boolean;
    changes: ReturnType<typeof event>[];
  };
}
const titles = (result: { changes: { data: { title: string } }[] }) =>
  result.changes.map((c) => c.data.title);

test('Người này không đọc, không sửa được lịch người kia', async () => {
  const [an, binh] = [await person(), await person()];
  const a = await sync(an.token, '', [event('chung-ma', 'Của An', 5)]);
  assert.deepEqual((await sync(binh.token, '')).changes, []);

  // Trùng mã mục, giờ sửa mới hơn, kèm cả user_id giả: vẫn là hai lịch riêng.
  const forged = {
    ...event('chung-ma', 'Của Bình', 9),
    user_id: an.id,
    userId: an.id,
  };
  const b = await sync(binh.token, '', [forged]);
  assert.deepEqual(titles(await sync(an.token, '')), ['Của An']);
  assert.deepEqual(titles(await sync(binh.token, '')), ['Của Bình']);

  // Bản thua của Bình chỉ trả về bản thắng của chính Bình.
  const lost = await sync(binh.token, b.cursor, [event('chung-ma', 'Cũ', 1)]);
  assert.deepEqual(titles(lost), ['Của Bình']);
  // Mục chỉ An có thì với Bình là mục mới, không phải của An.
  await sync(an.token, a.cursor, [event('rieng-an', 'Bí mật', 5)]);
  const probe = await sync(binh.token, b.cursor, [event('rieng-an', 'Dò', 1)]);
  assert.deepEqual(titles(probe), ['Dò']);
  assert.deepEqual(titles(await sync(an.token, a.cursor)), ['Bí mật']);
});

test('Hai máy: gửi, nhận phần mới, sửa, xoá', async () => {
  const { username, token: phone } = await person();
  const pc = await login(username, 'Máy tính');
  const first = await sync(phone, '', [event('a', 'A', 1), event('b', 'B', 1)]);
  const got = await sync(pc, '');
  assert.deepEqual(titles(got), ['A', 'B']);
  assert.deepEqual(got.changes[0], event('a', 'A', 1));
  assert.deepEqual((await sync(pc, got.cursor)).changes, []);

  const gone = { ...event('b', 'B', 3), deletedAt: at(3) };
  await sync(pc, got.cursor, [event('a', 'A2', 2), gone]);
  const update = await sync(phone, first.cursor);
  assert.deepEqual(update.changes, [event('a', 'A2', 2), gone]);
});

test('Trùng thì bản sửa sau thắng, dù tới trước; bản thua còn trong lịch sử', async () => {
  const me = await person();
  const a = await sync(me.token, '', [event('x', 'Sửa sau', 9)]);
  const b = await sync(me.token, a.cursor, [event('x', 'Sửa trước', 2)]);
  // Máy gửi bản thua được trả bản thắng, dù số thứ tự không đổi.
  assert.deepEqual(titles(b), ['Sửa sau']);
  assert.equal(b.cursor, a.cursor);
  await sync(me.token, b.cursor, [event('x', 'Mới nhất', 10)]);
  const { rows } = await ctx.db.query(
    `SELECT data->>'title' AS title FROM history WHERE user_id = $1
     ORDER BY saved_at`,
    [me.id],
  );
  assert.deepEqual(
    rows.map((r) => r.title),
    ['Sửa trước', 'Sửa sau'],
  );
});

test('Cùng giờ sửa thì bản tới sau thắng', async () => {
  const me = await person();
  const { cursor } = await sync(me.token, '', [event('x', 'Một', 1)]);
  await sync(me.token, cursor, [event('x', 'Hai', 1)]);
  assert.deepEqual(titles(await sync(me.token, cursor)), ['Hai']);
});

test('Gửi lại y chang (mạng rớt) thì không sinh thay đổi mới', async () => {
  const me = await person();
  const changes = [event('x', 'X', 1)];
  const a = await sync(me.token, '', changes);
  assert.equal((await sync(me.token, '', changes)).cursor, a.cursor);
});

test('Đồng hồ chạy nhanh không thắng mãi', async () => {
  const me = await person();
  const future = { ...event('x', 'Tương lai', 1), updatedAt: '2090-01-01' };
  const [saved] = (await sync(me.token, '', [future])).changes;
  assert.ok(new Date(saved!.updatedAt) <= new Date());
  const now = new Date(Date.now() + 1000).toISOString();
  await sync(me.token, '', [{ ...event('x', 'Sửa thật', 1), updatedAt: now }]);
  assert.deepEqual(titles(await sync(me.token, '')), ['Sửa thật']);
});

test('Nhiều mục thì chia trang, không sót không trùng', async () => {
  const me = await person();
  let sent = 0;
  let cursor = '';
  for (const size of [500, 500, 201]) {
    const changes = Array.from({ length: size }, () =>
      event(`e${++sent}`, `T${sent}`, 1),
    );
    await sync(me.token, cursor, changes);
  }
  const ids: string[] = [];
  let pages = 0;
  for (let more = true; more; pages++) {
    const page = await sync(me.token, cursor);
    ids.push(...page.changes.map((c) => c.id));
    ({ cursor, more } = page);
  }
  assert.equal(pages, 3);
  assert.equal(ids.length, 1201);
  assert.equal(new Set(ids).size, 1201);
});

test('Nhiều máy gửi cùng lúc: không máy nào lỡ thay đổi', async () => {
  const me = await person();
  await Promise.all(
    Array.from({ length: 30 }, (_, i) =>
      sync(me.token, '', [event(`e${i}`, `T${i}`, 1), event('chung', `${i}`, i)]),
    ),
  );
  const all = await sync(me.token, '');
  assert.equal(all.changes.length, 31);
  const shared = all.changes.find((c) => c.id === 'chung');
  assert.equal(shared!.data.title, '29');
});

test('Khôi phục bản sao lưu cũ: mọi máy đều gửi lại, không mất gì', async () => {
  const { username, token: phone } = await person();
  const pc = await login(username, 'Máy tính');
  const old = event('cu', 'Có trong bản sao lưu', 1);
  const fromPhone = event('dt', 'Thêm ở điện thoại', 2);
  const fromPc = event('mt', 'Thêm ở máy tính', 2);
  await sync(phone, '', [old]);
  const a = await sync(phone, '', [fromPhone]);
  const b = await sync(pc, '', [fromPc]);

  // Database lùi về lúc mới có mục đầu.
  await ctx.db.query(
    `WITH r AS (DELETE FROM records WHERE id IN ('dt', 'mt'))
     UPDATE users SET seq = 1 WHERE username = $1`,
    [username],
  );
  restart();
  const all = [old, fromPhone, fromPc];
  // Điện thoại gửi lại trước, làm số thứ tự tăng vượt số máy tính đang giữ.
  assert.ok((await sync(phone, a.cursor)).reset);
  await sync(phone, '', all.slice(0, 2));
  await sync(phone, '', [event('moi', 'Thêm sau', 3)]);
  const late = await sync(pc, b.cursor);
  assert.ok(late.reset);
  assert.equal(late.changes.length, 3);
  const last = await sync(pc, late.cursor, [old, fromPc]);
  assert.ok(!last.reset);
  assert.equal((await sync(phone, '')).changes.length, 4);
});

test('Giữ nguyên tiếng Việt, emoji; bỏ ký tự database không nhận', async () => {
  const me = await person();
  const title = 'Giỗ bà Ngoại 🙏 "ngoặc" \\';
  const bad = event('x', `${title}\0\ud83d`, 1);
  assert.deepEqual(titles(await sync(me.token, '', [bad])), [`${title}\ufffd`]);
});

test('Dữ liệu sai thì từ chối cả gói, không lưu nửa chừng', async () => {
  const me = await person();
  const good = event('tot', 'Tốt', 1);
  const cases: [string, unknown][] = [
    ['không phải JSON', '{'],
    ['mảng', []],
    ['thiếu since', { changes: [] }],
    ['since số', { since: 0, changes: [] }],
    ['since lạ', { since: 'abc', changes: [] }],
    ['quá nhiều', { since: '', changes: Array(501).fill(good) }],
    ...Object.entries({
      loại: { kind: 'user' },
      'mã trống': { id: '' },
      'mã dài': { id: 'x'.repeat(201) },
      giờ: { updatedAt: 'hôm qua' },
      'giờ quá xa': { updatedAt: '+275000-01-01T00:00:00.000Z' },
      'giờ xoá': { deletedAt: 5 },
      'dữ liệu': { data: 'chữ' },
      'dữ liệu to': { data: { note: 'x'.repeat(70_000) } },
    }).map(([name, wrong]): [string, unknown] => [
      name,
      { since: '', changes: [good, { ...good, ...wrong }] },
    ]),
  ];
  for (const [name, body] of cases) {
    assert.equal((await call('/v1/sync', body, me.token)).status, 400, name);
  }
  const huge = { since: '', changes: [], note: 'x'.repeat(9 * 1024 * 1024) };
  assert.equal((await call('/v1/sync', huge, me.token)).status, 413);
  assert.deepEqual((await sync(me.token, '')).changes, []);
});
