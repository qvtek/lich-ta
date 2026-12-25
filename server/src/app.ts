import { randomBytes } from 'node:crypto';

import { Hono, type Context } from 'hono';
import { bodyLimit } from 'hono/body-limit';

import * as accounts from './accounts.ts';
import type { Db } from './db.ts';
import { mcpRoute } from './mcp.ts';
import { oauthRoutes } from './oauth.ts';
import { kinds, pageSize, sync, type Change, type Kind } from './sync.ts';

/** Tăng khi bản app cũ không nói chuyện được với máy chủ nữa. */
export const apiVersion = 1;

const maxItemBytes = 64 * 1024;

class BadRequest extends Error {}

type Json = Record<string, unknown>;

const isObject = (value: unknown): value is Json =>
  typeof value === 'object' && value !== null && !Array.isArray(value);

async function body(c: Context): Promise<Json> {
  const value: unknown = await c.req.json().catch(() => null);
  if (!isObject(value)) throw new BadRequest('body');
  return value;
}

function text(from: Json, key: string, max: number): string {
  const value = from[key];
  if (typeof value !== 'string' || value === '' || value.length > max) {
    throw new BadRequest(key);
  }
  return value;
}

function date(value: unknown, key: string): Date {
  const parsed = typeof value === 'string' ? new Date(value) : null;
  const year = parsed?.getUTCFullYear();
  // Loại cả ngày không hợp lệ (NaN) lẫn ngày Postgres không chứa được.
  if (!parsed || !(year! >= 1970 && year! <= 9999)) throw new BadRequest(key);
  return parsed;
}

/** Postgres không nhận ký tự rỗng và nửa ký tự emoji trong jsonb. */
function clean(value: unknown): unknown {
  if (typeof value === 'string') {
    return value.replaceAll('\0', '').toWellFormed();
  }
  if (Array.isArray(value)) return value.map(clean);
  if (!isObject(value)) return value;
  return Object.fromEntries(
    Object.entries(value).map(([key, item]) => [clean(key), clean(item)]),
  );
}

function readChange(value: unknown): Change {
  if (!isObject(value)) throw new BadRequest('changes');
  const kind = value.kind as Kind;
  if (!kinds.includes(kind)) throw new BadRequest('kind');
  if (!isObject(value.data)) throw new BadRequest('data');
  if (JSON.stringify(value.data).length > maxItemBytes) {
    throw new BadRequest('too_big');
  }
  return {
    kind,
    id: clean(text(value, 'id', 200)) as string,
    updatedAt: date(value.updatedAt, 'updatedAt'),
    deletedAt:
      value.deletedAt == null ? null : date(value.deletedAt, 'deletedAt'),
    data: clean(value.data) as Json,
  };
}

const statusOf: Record<string, 400 | 401 | 429> = {
  wrong_login: 401,
  too_many_tries: 429,
};

export function createApp(db: Db, guard = new accounts.LoginGuard()) {
  type Env = { Variables: { user: accounts.User; token: string } };
  const app = new Hono<Env>();
  const epoch = randomBytes(8).toString('hex');

  app.onError((error, c) => {
    if (error instanceof BadRequest) {
      return c.json({ error: 'bad_request', field: error.message }, 400);
    }
    if (error instanceof accounts.AccountError) {
      return c.json({ error: error.code }, statusOf[error.code] ?? 400);
    }
    console.error(c.req.method, c.req.path, error);
    return c.json({ error: 'server_error' }, 500);
  });
  app.notFound((c) => c.json({ error: 'not_found' }, 404));

  app.use(async (c, next) => {
    await next();
    c.header('Cache-Control', 'no-store');
    c.header('X-Content-Type-Options', 'nosniff');
  });
  app.use(
    bodyLimit({
      maxSize: 8 * 1024 * 1024,
      onError: (c) => c.json({ error: 'too_big' }, 413),
    }),
  );

  // App hỏi chỗ này để biết địa chỉ vừa nhập đúng là máy chủ Lịch Ta.
  app.get('/v1/info', async (c) => {
    await db.query('SELECT 1');
    return c.json({ app: 'lichta', api: apiVersion });
  });

  app.post('/v1/login', async (c) => {
    const input = await body(c);
    const { token, user } = await accounts.login(
      db,
      guard,
      clean(text(input, 'username', 100)) as string,
      text(input, 'password', 200),
      clean(text(input, 'device', 100)) as string,
    );
    return c.json({ token, username: user.username });
  });

  // Claude vào bằng chìa riêng, không dùng được ở các địa chỉ bên dưới.
  app.route('/', oauthRoutes(db, guard));
  app.all('/mcp', mcpRoute(db));

  // Từ đây trở xuống đều phải đăng nhập.
  app.use(async (c, next) => {
    const token = /^Bearer ([\w-]{43})$/.exec(
      c.req.header('Authorization') ?? '',
    )?.[1];
    const user = token ? await accounts.userOfToken(db, token) : null;
    if (!token || !user) return c.json({ error: 'signed_out' }, 401);
    c.set('user', user);
    c.set('token', token);
    return next();
  });

  app.post('/v1/logout', async (c) => {
    await accounts.logout(db, c.get('token'));
    return c.json({});
  });

  app.get('/v1/account', (c) => c.json({ username: c.get('user').username }));

  app.post('/v1/password', async (c) => {
    const input = await body(c);
    const user = c.get('user');
    const next = text(input, 'newPassword', 200);
    await accounts.requirePassword(
      db,
      guard,
      user,
      text(input, 'password', 200),
    );
    await accounts.setPassword(db, user, next, c.get('token'));
    return c.json({});
  });

  app.post('/v1/account/delete', async (c) => {
    const user = c.get('user');
    const password = text(await body(c), 'password', 200);
    await accounts.requirePassword(db, guard, user, password);
    await accounts.deleteUser(db, user);
    return c.json({});
  });

  app.post('/v1/sync', async (c) => {
    const input = await body(c);
    const since = input.since;
    // Trống là lần đầu.
    if (typeof since !== 'string' || !/^([0-9a-f]{16}\.\d{1,15})?$/.test(since)) {
      throw new BadRequest('since');
    }
    const changes = input.changes;
    if (!Array.isArray(changes) || changes.length > pageSize) {
      throw new BadRequest('changes');
    }
    return c.json(
      await sync(db, epoch, c.get('user').id, since, changes.map(readChange)),
    );
  });

  return app;
}
