import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { test } from 'node:test';

import { testServer } from './helpers.ts';

const { ctx, call } = testServer();

function user(...args: string[]) {
  const result = spawnSync(process.execPath, ['src/cli.ts', ...args], {
    env: { ...process.env, DATABASE_URL: ctx.url },
    encoding: 'utf8',
  });
  return { code: result.status, out: result.stdout };
}
const enter = async (password: string) =>
  (await call('/v1/login', { username: 'me', password, device: 'x' })).status;
const passwordIn = (out: string) => /: (\S+-\S+-\S+-\S+)/.exec(out)![1]!;

test('Tạo, đặt lại mật khẩu, xem, xoá tài khoản bằng lệnh', async () => {
  assert.match(user('list').out, /Chưa có tài khoản/);
  const first = passwordIn(user('add', 'Me').out);
  assert.equal(await enter(first), 200);
  assert.deepEqual(user('add', 'me'), { code: 1, out: 'Tên này có rồi\n' });
  assert.match(user('list').out, /^me: 1 máy/);

  const second = passwordIn(user('reset', 'me').out);
  assert.equal(await enter(first), 401);
  assert.equal(await enter(second), 200);

  assert.equal(user('remove', 'me').code, 1);
  assert.equal(await enter(second), 200);
  assert.equal(user('remove', 'me', '--yes').code, 0);
  assert.equal(await enter(second), 401);
  assert.equal(user('remove', 'me', '--yes').code, 1);
  assert.match(user().out, /Cách dùng/);
});
