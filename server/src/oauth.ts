/**
 * Đăng nhập cho Claude theo OAuth 2.1: người dùng gõ mật khẩu trên trang của
 * chính máy chủ này, Claude chỉ nhận một chìa riêng để dùng ở /mcp.
 *
 * Mã chỉ được gửi về đúng địa chỉ của Claude (xem [allowedClient]), nên không
 * cần nhớ danh sách app đã đăng ký: app lạ có đăng ký cũng không nhận được gì.
 */
import { createHash, randomBytes } from 'node:crypto';

import { Hono, type Context } from 'hono';

import {
  AccountError,
  checkLogin,
  tokenHash,
  type LoginGuard,
  type User,
} from './accounts.ts';
import { consentPage, errorPage, type LoginProblem } from './consent_page.ts';
import { transaction, type Db, type Tx } from './db.ts';

const accessSeconds = 60 * 60;
/** Không dùng tới lâu như vầy thì phải cho phép lại. */
const idleDays = 180;
const codeMinutes = 5;
/** Claude có thể làm mới hai lần sát nhau, chìa cũ còn dùng được một chút. */
const graceSeconds = 60;

const claudeCallbacks = [
  'https://claude.ai/api/mcp/auth_callback',
  'https://claude.com/api/mcp/auth_callback',
];

/** Tên hiện cho người dùng, null nếu không phải địa chỉ của Claude. */
export function allowedClient(redirectUri: string): string | null {
  if (claudeCallbacks.includes(redirectUri)) return new URL(redirectUri).host;
  // Claude Code mở một cổng bất kỳ ngay trên máy của người dùng.
  return /^http:\/\/(localhost|127\.0\.0\.1)(:\d{1,5})?\/callback$/.test(
    redirectUri,
  )
    ? 'Claude Code trên máy này'
    : null;
}

/** Địa chỉ máy chủ như bên ngoài thấy. Proxy lo HTTPS nên bên trong là http. */
export function baseUrl(c: Context): string {
  const host = c.req.header('Host') ?? '';
  if (!/^[\w.-]+(:\d{1,5})?$/.test(host)) return 'https://invalid';
  const local = /^(localhost|127\.0\.0\.1)(:|$)/.test(host);
  return `${local ? 'http' : 'https'}://${host}`;
}

const secret = () => randomBytes(32).toString('base64url');

async function issue(db: Db | Tx, userId: string, clientId: string) {
  const [access, refresh] = [secret(), secret()];
  await db.query(
    `INSERT INTO grants
       (user_id, client_id, access_hash, access_expires_at, refresh_hash)
     VALUES ($1, $2, $3, now() + make_interval(secs => $4), $5)`,
    [userId, clientId, tokenHash(access), accessSeconds, tokenHash(refresh)],
  );
  await db.query('DELETE FROM oauth_codes WHERE expires_at < now()');
  await db.query(
    'DELETE FROM grants WHERE refreshed_at < now() - make_interval(days => $1)',
    [idleDays],
  );
  return tokens(access, refresh);
}

const tokens = (access: string, refresh: string) => ({
  access_token: access,
  token_type: 'Bearer',
  expires_in: accessSeconds,
  refresh_token: refresh,
  scope: 'calendar',
});

async function redeem(
  db: Db,
  input: Record<string, string>,
): Promise<ReturnType<typeof tokens> | null> {
  // Xoá ngay khi đọc: mã chỉ dùng được một lần, dù lần đó sai.
  const { rows } = await db.query<{
    user_id: string;
    client_id: string;
    redirect_uri: string;
    challenge: string;
  }>(
    `DELETE FROM oauth_codes WHERE code_hash = $1 AND expires_at > now()
     RETURNING user_id, client_id, redirect_uri, challenge`,
    [tokenHash(input.code ?? '')],
  );
  const code = rows[0];
  const challenge = createHash('sha256')
    .update(input.code_verifier ?? '')
    .digest('base64url');
  if (
    !code ||
    code.challenge !== challenge ||
    code.client_id !== input.client_id ||
    code.redirect_uri !== input.redirect_uri
  ) {
    return null;
  }
  return issue(db, code.user_id, code.client_id);
}

function refresh(db: Db, input: Record<string, string>) {
  const hash = tokenHash(input.refresh_token ?? '');
  return transaction(db, async (tx) => {
    const { rows } = await tx.query<{
      id: string;
      user_id: string;
      client_id: string;
      current: boolean;
      recent: boolean;
      expired: boolean;
    }>(
      `SELECT id, user_id, client_id, refresh_hash = $1 AS current,
              refreshed_at > now() - make_interval(secs => $3) AS recent,
              refreshed_at < now() - make_interval(days => $4) AS expired
       FROM grants
       WHERE (refresh_hash = $1 OR old_refresh_hash = $1) AND client_id = $2
       FOR UPDATE`,
      [hash, input.client_id ?? '', graceSeconds, idleDays],
    );
    const grant = rows[0];
    if (!grant) return null;
    // Chìa cũ quay lại sau một lúc nghĩa là có người giữ bản chép: ngắt luôn.
    if (grant.expired || (!grant.current && !grant.recent)) {
      await tx.query('DELETE FROM grants WHERE id = $1', [grant.id]);
      return null;
    }
    // Hai lần làm mới sát nhau: cho lần sau một chìa riêng, để không làm hỏng
    // chìa lần trước vừa nhận.
    if (!grant.current) return issue(tx, grant.user_id, grant.client_id);
    const [access, next] = [secret(), secret()];
    await tx.query(
      `UPDATE grants SET access_hash = $2, refresh_hash = $3,
         access_expires_at = now() + make_interval(secs => $4),
         old_refresh_hash = $5, refreshed_at = now()
       WHERE id = $1`,
      [grant.id, tokenHash(access), tokenHash(next), accessSeconds, hash],
    );
    return tokens(access, next);
  });
}

/** Người đã cho phép chìa [access], null nếu chìa sai hoặc hết hạn. */
export async function userOfAccess(
  db: Db,
  access: string,
): Promise<User | null> {
  const { rows } = await db.query<User>(
    `SELECT u.id, u.username FROM grants g JOIN users u ON u.id = g.user_id
     WHERE g.access_hash = $1 AND g.access_expires_at > now()`,
    [tokenHash(access)],
  );
  return rows[0] ?? null;
}

const fields = new Set([
  'response_type',
  'client_id',
  'redirect_uri',
  'code_challenge',
  'code_challenge_method',
  'state',
  'resource',
]);

function html(c: Context, page: string, status: 200 | 400 | 401 | 429) {
  // form-action chặn cả lần chuyển trang sau khi bấm nút, nên phải kể ra những
  // nơi được chuyển về.
  c.header(
    'Content-Security-Policy',
    "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; " +
      "frame-ancestors 'none'; form-action 'self' https://claude.ai " +
      'https://claude.com http://localhost:* http://127.0.0.1:*',
  );
  c.header('X-Frame-Options', 'DENY');
  c.header('Referrer-Policy', 'no-referrer');
  return c.html(page, status);
}

/** Đọc mọi trường chữ của biểu mẫu, bỏ file và trường lạ kiểu. */
async function form(c: Context): Promise<Record<string, string>> {
  const input = await c.req.parseBody().catch(() => ({}));
  return Object.fromEntries(
    Object.entries(input).filter(
      (entry): entry is [string, string] => typeof entry[1] === 'string',
    ),
  );
}

export function oauthRoutes(db: Db, guard: LoginGuard) {
  const app = new Hono();

  const resource = (c: Context) =>
    c.json({
      resource: `${baseUrl(c)}/mcp`,
      authorization_servers: [baseUrl(c)],
      scopes_supported: ['calendar'],
      bearer_methods_supported: ['header'],
      resource_name: 'Lịch Ta',
    });
  app.get('/.well-known/oauth-protected-resource', resource);
  app.get('/.well-known/oauth-protected-resource/mcp', resource);

  app.get('/.well-known/oauth-authorization-server', (c) => {
    const base = baseUrl(c);
    return c.json({
      issuer: base,
      authorization_endpoint: `${base}/oauth/authorize`,
      token_endpoint: `${base}/oauth/token`,
      registration_endpoint: `${base}/oauth/register`,
      revocation_endpoint: `${base}/oauth/revoke`,
      scopes_supported: ['calendar'],
      response_types_supported: ['code'],
      grant_types_supported: ['authorization_code', 'refresh_token'],
      token_endpoint_auth_methods_supported: ['none'],
      revocation_endpoint_auth_methods_supported: ['none'],
      code_challenge_methods_supported: ['S256'],
      authorization_response_iss_parameter_supported: true,
    });
  });

  // Không lưu gì: quyền nằm ở chỗ mã chỉ gửi về địa chỉ của Claude.
  app.post('/oauth/register', async (c) => {
    const input: unknown = await c.req.json().catch(() => null);
    const uris = (input as { redirect_uris?: unknown } | null)?.redirect_uris;
    if (
      !Array.isArray(uris) ||
      uris.length === 0 ||
      !uris.every((uri) => typeof uri === 'string' && allowedClient(uri))
    ) {
      return c.json({ error: 'invalid_redirect_uri' }, 400);
    }
    return c.json(
      {
        client_id: `claude-${randomBytes(12).toString('hex')}`,
        client_id_issued_at: Math.floor(Date.now() / 1000),
        client_name: 'Claude',
        redirect_uris: uris,
        grant_types: ['authorization_code', 'refresh_token'],
        response_types: ['code'],
        token_endpoint_auth_method: 'none',
      },
      201,
    );
  });

  /**
   * Kiểm tra yêu cầu của Claude. Địa chỉ nhận mã mà sai thì báo ngay tại trang,
   * không chuyển đi đâu; lỗi khác thì báo về cho Claude.
   */
  function check(c: Context, input: Record<string, string | undefined>) {
    const redirect = input.redirect_uri ?? '';
    const client = allowedClient(redirect);
    const clientId = input.client_id ?? '';
    if (!client || !clientId || clientId.length > 500) {
      return { page: html(c, errorPage(), 400) };
    }
    const back = (values: Record<string, string>) => {
      const url = new URL(redirect);
      for (const [key, value] of Object.entries(values)) {
        url.searchParams.set(key, value);
      }
      if (input.state) url.searchParams.set('state', input.state);
      url.searchParams.set('iss', baseUrl(c));
      return c.redirect(url.href, 303);
    };
    if (input.response_type !== 'code') {
      return { page: back({ error: 'unsupported_response_type' }) };
    }
    if (
      input.code_challenge_method !== 'S256' ||
      !/^[\w-]{43}$/.test(input.code_challenge ?? '')
    ) {
      return { page: back({ error: 'invalid_request' }) };
    }
    const wanted = input.resource?.replace(/\/$/, '');
    if (wanted && ![baseUrl(c), `${baseUrl(c)}/mcp`].includes(wanted)) {
      return { page: back({ error: 'invalid_target' }) };
    }
    const hidden: Record<string, string> = {};
    for (const [key, value] of Object.entries(input)) {
      if (value && fields.has(key)) hidden[key] = value;
    }
    return { client, clientId, redirect, back, hidden };
  }

  app.get('/oauth/authorize', (c) => {
    const request = check(c, c.req.query());
    if (request.page) return request.page;
    return html(c, consentPage(request.client, request.hidden), 200);
  });

  app.post('/oauth/authorize', async (c) => {
    const input = await form(c);
    const request = check(c, input);
    if (request.page) return request.page;
    if (input.action !== 'allow') return request.back({ error: 'access_denied' });

    const username = (input.username ?? '').slice(0, 100).replaceAll('\0', '');
    let user: User;
    try {
      user = await checkLogin(
        db,
        guard,
        username,
        (input.password ?? '').slice(0, 201),
      );
    } catch (error) {
      if (!(error instanceof AccountError)) throw error;
      const problem = error.code as LoginProblem;
      return html(
        c,
        consentPage(request.client, request.hidden, username, problem),
        problem === 'too_many_tries' ? 429 : 401,
      );
    }
    const code = secret();
    await db.query(
      `INSERT INTO oauth_codes
         (code_hash, user_id, client_id, redirect_uri, challenge, expires_at)
       VALUES ($1, $2, $3, $4, $5, now() + make_interval(mins => $6))`,
      [
        tokenHash(code),
        user.id,
        request.clientId,
        request.redirect,
        input.code_challenge,
        codeMinutes,
      ],
    );
    return request.back({ code });
  });

  app.post('/oauth/token', async (c) => {
    const input = await form(c);
    const kinds: Record<string, typeof redeem> = {
      authorization_code: redeem,
      refresh_token: refresh,
    };
    const run = Object.hasOwn(kinds, input.grant_type ?? '')
      ? kinds[input.grant_type!]
      : undefined;
    if (!run) return c.json({ error: 'unsupported_grant_type' }, 400);
    const result = await run(db, input);
    return result ? c.json(result) : c.json({ error: 'invalid_grant' }, 400);
  });

  app.post('/oauth/revoke', async (c) => {
    const { token } = await form(c);
    await db.query(
      'DELETE FROM grants WHERE access_hash = $1 OR refresh_hash = $1',
      [tokenHash(token ?? '')],
    );
    return c.body(null, 200);
  });

  return app;
}
