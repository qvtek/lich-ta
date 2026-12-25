import { randomUUID } from 'node:crypto';
import { after, before } from 'node:test';

import pg from 'pg';

import { createUser, LoginGuard } from '../src/accounts.ts';
import { createApp } from '../src/app.ts';
import { openDb, type Db } from '../src/db.ts';

export const password = 'mat-khau-thu';
export const host = 'lich.example';

const server =
  process.env.TEST_DATABASE_URL ??
  'postgres://postgres:postgres@localhost:5432/postgres';

/** Mỗi file test một database riêng, xong thì bỏ. */
export function testServer() {
  const name = `lichta_test_${randomUUID().replaceAll('-', '')}`;
  const url = new URL(server);
  url.pathname = `/${name}`;
  const ctx = {} as { db: Db; url: string; guard: LoginGuard };
  let app: ReturnType<typeof createApp>;

  const admin = async (sql: string) => {
    const client = new pg.Client(server);
    await client.connect();
    await client.query(sql);
    await client.end();
  };
  before(async () => {
    await admin(`CREATE DATABASE ${name}`);
    ctx.url = url.href;
    ctx.db = await openDb(url.href);
    ctx.guard = new LoginGuard();
    app = createApp(ctx.db, ctx.guard);
  });
  after(async () => {
    await ctx.db.end();
    await admin(`DROP DATABASE ${name}`);
  });

  async function call(path: string, body?: unknown, token?: string) {
    const response = await app.request(path, {
      method: body === undefined ? 'GET' : 'POST',
      headers: token ? { Authorization: `Bearer ${token}` } : {},
      body: typeof body === 'string' ? body : JSON.stringify(body),
    });
    return { status: response.status, json: (await response.json()) as any };
  }

  /** Gọi thẳng, để xem cả đầu trả lời. Như proxy chuyển vào từ [host]. */
  const request = (path: string, init: RequestInit = {}) =>
    Promise.resolve(
      app.request(path, {
        ...init,
        headers: { Host: host, ...(init.headers as Record<string, string>) },
      }),
    );

  async function login(username: string, device = 'Điện thoại') {
    const { status, json } = await call('/v1/login', {
      username,
      password,
      device,
    });
    if (status !== 200) throw new Error(JSON.stringify(json));
    return json.token as string;
  }

  let count = 0;
  /** Tạo người mới và đăng nhập. */
  async function person() {
    const username = `nguoi${++count}`;
    const user = await createUser(ctx.db, username, password);
    return { ...user, token: await login(username) };
  }

  /** Như chạy lại máy chủ trên cùng database. */
  const restart = () => (app = createApp(ctx.db, ctx.guard));

  return { ctx, call, request, login, person, restart };
}

export const at = (minute: number) =>
  new Date(Date.UTC(2026, 11, 25, 8, minute)).toISOString();

export const event = (id: string, title: string, minute: number) => ({
  kind: 'event',
  id,
  updatedAt: at(minute),
  deletedAt: null as string | null,
  data: { id, title },
});
