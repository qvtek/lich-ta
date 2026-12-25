import {
  createHash,
  randomBytes,
  scrypt,
  timingSafeEqual,
  type ScryptOptions,
} from 'node:crypto';

import type { Db } from './db.ts';

export interface User {
  id: string;
  username: string;
}

/** Lỗi do người dùng nhập, [code] để app chọn câu báo. */
export class AccountError extends Error {
  readonly code: string;

  constructor(code: string) {
    super(code);
    this.code = code;
  }
}

const cost = { N: 32768, r: 8, p: 1, maxmem: 64 * 1024 * 1024 };

function derive(password: string, salt: Buffer, options: ScryptOptions) {
  return new Promise<Buffer>((resolve, reject) =>
    scrypt(password.normalize('NFC'), salt, 32, options, (error, key) =>
      error ? reject(error) : resolve(key),
    ),
  );
}

export async function hashPassword(password: string): Promise<string> {
  const salt = randomBytes(16);
  const key = await derive(password, salt, cost);
  return ['scrypt', cost.N, cost.r, cost.p]
    .concat(salt.toString('base64'), key.toString('base64'))
    .join('$');
}

async function matches(password: string, stored: string): Promise<boolean> {
  const [, N, r, p, salt, key] = stored.split('$');
  const expected = Buffer.from(key!, 'base64');
  const actual = await derive(password, Buffer.from(salt!, 'base64'), {
    N: Number(N),
    r: Number(r),
    p: Number(p),
    maxmem: cost.maxmem,
  });
  return timingSafeEqual(actual, expected);
}

/** Tên không có trong máy vẫn phải tính như thật, để khỏi lộ ai có tài khoản. */
const nobody = hashPassword(randomBytes(16).toString('hex'));

export const tokenHash = (token: string) =>
  createHash('sha256').update(token).digest();

const cleanName = (name: string) => name.trim().normalize('NFC').toLowerCase();

function checkPassword(password: string) {
  if (password.length < 8 || password.length > 200) {
    throw new AccountError('bad_password');
  }
}

export async function createUser(
  db: Db,
  name: string,
  password: string,
): Promise<User> {
  const username = cleanName(name);
  if (!/^[\p{L}\p{N}._-]{2,40}$/u.test(username)) {
    throw new AccountError('bad_username');
  }
  checkPassword(password);
  const { rows } = await db.query<User>(
    `INSERT INTO users (username, password_hash) VALUES ($1, $2)
     ON CONFLICT (username) DO NOTHING RETURNING id, username`,
    [username, await hashPassword(password)],
  );
  if (!rows[0]) throw new AccountError('username_taken');
  return rows[0];
}

export async function findUser(db: Db, name: string): Promise<User | null> {
  const { rows } = await db.query<User>(
    'SELECT id, username FROM users WHERE username = $1',
    [cleanName(name)],
  );
  return rows[0] ?? null;
}

/** Trả về người dùng nếu đúng tên và mật khẩu. */
async function verify(
  db: Db,
  name: string,
  password: string,
): Promise<User | null> {
  const { rows } = await db.query<User & { password_hash: string }>(
    'SELECT id, username, password_hash FROM users WHERE username = $1',
    [cleanName(name)],
  );
  const row = rows[0];
  const ok = await matches(password, row?.password_hash ?? (await nobody));
  return row && ok ? { id: row.id, username: row.username } : null;
}

/** Chặn dò mật khẩu: sai quá [limit] lần trong [windowMs] thì phải chờ. */
export class LoginGuard {
  private readonly failures = new Map<string, number[]>();
  private readonly limit: number;
  private readonly windowMs: number;

  constructor(limit = 10, windowMs = 15 * 60_000) {
    this.limit = limit;
    this.windowMs = windowMs;
  }

  private recent(name: string): number[] {
    const since = Date.now() - this.windowMs;
    return (this.failures.get(name) ?? []).filter((time) => time > since);
  }

  /**
   * Ghi trước là sai rồi mới kiểm tra mật khẩu, để gửi dồn nhiều lần cùng lúc
   * cũng không lọt.
   */
  begin(name: string) {
    const key = cleanName(name).slice(0, 100);
    const recent = this.recent(key);
    if (recent.length >= this.limit) throw new AccountError('too_many_tries');
    this.failures.set(key, [...recent, Date.now()]);
    // Tên bịa ra hàng loạt không được làm đầy bộ nhớ.
    if (this.failures.size > 10_000) {
      for (const name of this.failures.keys()) {
        if (this.recent(name).length === 0) this.failures.delete(name);
      }
      const oldest = this.failures.keys().next().value;
      if (this.failures.size > 10_000 && oldest) this.failures.delete(oldest);
    }
  }

  succeeded(name: string) {
    this.failures.delete(cleanName(name).slice(0, 100));
  }
}

/** Kiểm tra tên và mật khẩu, có chặn dò. */
export async function checkLogin(
  db: Db,
  guard: LoginGuard,
  name: string,
  password: string,
): Promise<User> {
  guard.begin(name);
  const user = await verify(db, name, password);
  if (!user) throw new AccountError('wrong_login');
  guard.succeeded(name);
  return user;
}

export async function login(
  db: Db,
  guard: LoginGuard,
  name: string,
  password: string,
  device: string,
): Promise<{ token: string; user: User }> {
  const user = await checkLogin(db, guard, name, password);
  const token = randomBytes(32).toString('base64url');
  await db.query(
    'INSERT INTO sessions (token_hash, user_id, device) VALUES ($1, $2, $3)',
    [tokenHash(token), user.id, device],
  );
  return { token, user };
}

/** Người đang giữ [token], hoặc null nếu đã đăng xuất. */
export async function userOfToken(db: Db, token: string): Promise<User | null> {
  const { rows } = await db.query<User>(
    `UPDATE sessions s SET last_used_at = now() FROM users u
     WHERE s.token_hash = $1 AND u.id = s.user_id
     RETURNING u.id, u.username`,
    [tokenHash(token)],
  );
  return rows[0] ?? null;
}

export async function logout(db: Db, token: string): Promise<void> {
  await db.query('DELETE FROM sessions WHERE token_hash = $1', [
    tokenHash(token),
  ]);
}

/**
 * Đổi mật khẩu, đăng xuất mọi máy trừ máy đang giữ [keepToken], và ngắt Claude.
 */
export async function setPassword(
  db: Db,
  user: User,
  password: string,
  keepToken?: string,
): Promise<void> {
  checkPassword(password);
  const hash = await hashPassword(password);
  await db.query(
    `WITH changed AS (UPDATE users SET password_hash = $2 WHERE id = $1),
       codes AS (DELETE FROM oauth_codes WHERE user_id = $1),
       claude AS (DELETE FROM grants WHERE user_id = $1)
     DELETE FROM sessions WHERE user_id = $1 AND token_hash <> $3`,
    [user.id, hash, tokenHash(keepToken ?? '')],
  );
}

export async function requirePassword(
  db: Db,
  guard: LoginGuard,
  user: User,
  password: string,
): Promise<void> {
  await checkLogin(db, guard, user.username, password);
}

/** Xoá tài khoản cùng toàn bộ lịch, lịch sử và các máy đang đăng nhập. */
export async function deleteUser(db: Db, user: User): Promise<void> {
  await db.query('DELETE FROM users WHERE id = $1', [user.id]);
}
