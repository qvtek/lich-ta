import assert from 'node:assert/strict';
import { test } from 'node:test';

import { deleteUser, setPassword } from '../src/accounts.ts';
import { allow, callback, connect, newRequest, post } from './claude.ts';
import { host, password, testServer } from './helpers.ts';

const { ctx, call, request: send, person } = testServer();
const base = `https://${host}`;

const mcp = (token: string) =>
  send('/mcp', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
      Accept: 'application/json, text/event-stream',
    },
    body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list' }),
  });
const works = async (token: string) => (await mcp(token)).status === 200;

const renew = (refresh: string, client_id = 'claude-thu') =>
  post(send, '/oauth/token', {
    grant_type: 'refresh_token',
    refresh_token: refresh,
    client_id,
  });

test('Chưa cho phép thì chỉ đường tới chỗ đăng nhập', async () => {
  const response = await send('/mcp', { method: 'POST', body: '{}' });
  assert.equal(response.status, 401);
  const header = response.headers.get('WWW-Authenticate')!;
  const url = /resource_metadata="([^"]+)"/.exec(header)![1]!;
  assert.ok(url.startsWith(base));

  const resource = (await (await send(new URL(url).pathname)).json()) as any;
  assert.equal(resource.resource, `${base}/mcp`);
  assert.deepEqual(resource.authorization_servers, [base]);
  const meta = (await (
    await send('/.well-known/oauth-authorization-server')
  ).json()) as any;
  assert.equal(meta.issuer, base);
  assert.deepEqual(meta.code_challenge_methods_supported, ['S256']);
  assert.equal(meta.token_endpoint, `${base}/oauth/token`);
});

test('Chỉ địa chỉ của Claude mới đăng ký được', async () => {
  const register = async (...redirect_uris: unknown[]) => {
    const response = await send('/oauth/register', {
      method: 'POST',
      body: JSON.stringify({ redirect_uris }),
    });
    return response.status;
  };
  assert.equal(await register(callback), 201);
  assert.equal(await register('http://localhost:3118/callback'), 201);
  assert.equal(await register('http://127.0.0.1:9/callback'), 201);
  for (const bad of [
    'https://xau.example/api/mcp/auth_callback',
    'https://claude.ai.xau.example/api/mcp/auth_callback',
    'https://claude.ai/api/mcp/auth_callback/../khac',
    'https://claude.ai@xau.example/',
    'http://localhost.xau.example/callback',
    'http://localhost:1@xau.example/callback',
    'http://localhost:80/callback?x=1',
    'javascript:alert(1)',
    7,
  ]) {
    assert.equal(await register(bad), 400, String(bad));
    assert.equal(await register(callback, bad), 400, String(bad));
  }
  assert.equal(await register(), 400);
});

test('Trang cho phép: đúng nội dung, không nhúng được, không chèn mã', async () => {
  const { request } = newRequest({ state: '"><script>alert(1)</script>' });
  const response = await send(
    `/oauth/authorize?${new URLSearchParams(request)}`,
  );
  const html = await response.text();
  assert.equal(response.status, 200);
  assert.match(html, /Cho Claude dùng lịch của bạn/);
  assert.match(html, /<b>claude\.ai<\/b>/);
  assert.ok(!html.includes('<script'));
  const policy = response.headers.get('Content-Security-Policy')!;
  assert.match(policy, /frame-ancestors 'none'/);
  assert.match(policy, /form-action 'self' https:\/\/claude\.ai/);
  assert.equal(response.headers.get('Cache-Control'), 'no-store');

  // Địa chỉ lạ thì báo tại chỗ, tuyệt đối không chuyển tới đó.
  for (const redirect_uri of ['https://xau.example/', '']) {
    const bad = newRequest({ redirect_uri }).request;
    for (const answer of [
      await send(`/oauth/authorize?${new URLSearchParams(bad)}`),
      await post(send, '/oauth/authorize', { ...bad, action: 'deny' }),
    ]) {
      assert.equal(answer.status, 400);
      assert.equal(answer.headers.get('Location'), null);
    }
  }
});

test('Yêu cầu thiếu PKCE hoặc nhắm máy chủ khác thì trả lỗi về Claude', async () => {
  for (const [changes, error] of [
    [{ code_challenge: '' }, 'invalid_request'],
    [{ code_challenge_method: 'plain' }, 'invalid_request'],
    [{ response_type: 'token' }, 'unsupported_response_type'],
    [{ resource: 'https://khac.example/mcp' }, 'invalid_target'],
  ] as const) {
    const { request } = newRequest(changes);
    const response = await send(
      `/oauth/authorize?${new URLSearchParams(request)}`,
    );
    const back = new URL(response.headers.get('Location')!);
    assert.equal(back.origin + back.pathname, callback);
    assert.equal(back.searchParams.get('error'), error);
    assert.equal(back.searchParams.get('state'), 'x&y');
  }
});

test('Đăng nhập sai, từ chối, rồi cho phép', async () => {
  const { username } = await person();
  const { request } = newRequest();
  const wrong = await post(send, '/oauth/authorize', {
    ...request,
    username,
    password: 'sai-mat-khau',
    action: 'allow',
  });
  assert.equal(wrong.status, 401);
  const page = await wrong.text();
  assert.match(page, /Tên hoặc mật khẩu không đúng/);
  assert.ok(page.includes(`value="${username}"`));
  assert.ok(!page.includes('sai-mat-khau'));

  const denied = await post(send, '/oauth/authorize', {
    ...request,
    action: 'deny',
  });
  const back = new URL(denied.headers.get('Location')!);
  assert.equal(back.searchParams.get('error'), 'access_denied');

  const allowed = await allow(send, username, request);
  assert.equal(allowed.origin + allowed.pathname, callback);
  assert.equal(allowed.searchParams.get('state'), 'x&y');
  assert.equal(allowed.searchParams.get('iss'), base);
});

test('Dò mật khẩu ở trang này cũng bị chặn chung với app', async () => {
  const { username } = await person();
  const { request } = newRequest();
  const attempt = () =>
    post(send, '/oauth/authorize', {
      ...request,
      username,
      password: 'sai-mat-khau',
      action: 'allow',
    });
  for (let i = 0; i < 10; i++) assert.equal((await attempt()).status, 401);
  assert.equal((await attempt()).status, 429);
  const { status } = await call('/v1/login', {
    username,
    password,
    device: 'Máy',
  });
  assert.equal(status, 429);
});

test('Mã chỉ dùng một lần, phải đúng người xin', async () => {
  const { username } = await person();
  const redeem = async (changes: Record<string, string>, expire = false) => {
    const { verifier, request } = newRequest();
    const back = await allow(send, username, request);
    if (expire) await ctx.db.query(`UPDATE oauth_codes SET expires_at = now()`);
    const body = {
      grant_type: 'authorization_code',
      code: back.searchParams.get('code')!,
      code_verifier: verifier,
      client_id: request.client_id,
      redirect_uri: request.redirect_uri,
      ...changes,
    };
    const first = await post(send, '/oauth/token', body);
    const second = await post(send, '/oauth/token', body);
    assert.equal(second.status, 400);
    return first.status;
  };
  assert.equal(await redeem({}), 200);
  assert.equal(await redeem({ code_verifier: 'x'.repeat(43) }), 400);
  assert.equal(await redeem({ client_id: 'khac' }), 400);
  assert.equal(
    await redeem({ redirect_uri: 'http://localhost/callback' }),
    400,
  );
  assert.equal(await redeem({}, true), 400);
  for (const grant_type of ['password', 'constructor', '']) {
    assert.equal((await post(send, '/oauth/token', { grant_type })).status, 400);
  }
});

test('Chìa của Claude chỉ mở /mcp, chìa của app không mở được /mcp', async () => {
  const { username, token } = await person();
  const { access_token } = await connect(send, username);
  assert.equal(await works(access_token), true);
  assert.equal(await works(token), false);
  for (const [path, body] of [
    ['/v1/account', undefined],
    ['/v1/sync', { since: '', changes: [] }],
    ['/v1/password', { password, newPassword: 'mat-khau-moi' }],
    ['/v1/account/delete', { password }],
  ] as const) {
    assert.equal((await call(path, body, access_token)).status, 401, path);
  }
});

test('Làm mới chìa: đổi chìa, chìa cũ quay lại thì ngắt', async () => {
  const { username } = await person();
  const first = await connect(send, username);
  assert.equal((await renew(first.refresh_token, 'khac')).status, 400);
  const second = (await (await renew(first.refresh_token)).json()) as any;
  assert.equal(await works(first.access_token), false);
  assert.equal(await works(second.access_token), true);

  // Hai lần làm mới sát nhau: cả hai cùng dùng được.
  const twin = (await (await renew(first.refresh_token)).json()) as any;
  assert.equal(await works(twin.access_token), true);
  assert.equal(await works(second.access_token), true);

  await ctx.db.query(
    `UPDATE grants SET refreshed_at = now() - interval '2 minutes'`,
  );
  assert.equal((await renew(first.refresh_token)).status, 400);
  assert.equal(await works(second.access_token), false);
  assert.equal((await renew(second.refresh_token)).status, 400);
});

test('Hết hạn, bỏ lâu không dùng, ngắt kết nối', async () => {
  const { username } = await person();
  const { access_token, refresh_token } = await connect(send, username);
  await ctx.db.query('UPDATE grants SET access_expires_at = now()');
  assert.equal((await mcp(access_token)).status, 401);
  const next = (await (await renew(refresh_token)).json()) as any;
  assert.equal(await works(next.access_token), true);

  assert.equal(
    (await post(send, '/oauth/revoke', { token: next.refresh_token })).status,
    200,
  );
  assert.equal(await works(next.access_token), false);

  const old = await connect(send, username);
  await ctx.db.query(
    `UPDATE grants SET refreshed_at = now() - interval '181 days'`,
  );
  assert.equal((await renew(old.refresh_token)).status, 400);
});

test('Đổi mật khẩu hay xoá tài khoản là ngắt Claude', async () => {
  const an = await person();
  const binh = await person();
  const a = await connect(send, an.username);
  const b = await connect(send, binh.username);
  const { verifier, request } = newRequest();
  const back = await allow(send, an.username, request);

  await setPassword(ctx.db, an, 'mat-khau-moi', an.token);
  assert.equal(await works(a.access_token), false);
  assert.equal((await renew(a.refresh_token)).status, 400);
  const late = await post(send, '/oauth/token', {
    grant_type: 'authorization_code',
    code: back.searchParams.get('code')!,
    code_verifier: verifier,
    client_id: request.client_id,
    redirect_uri: request.redirect_uri,
  });
  assert.equal(late.status, 400);

  assert.equal(await works(b.access_token), true);
  await deleteUser(ctx.db, binh);
  assert.equal(await works(b.access_token), false);
});
