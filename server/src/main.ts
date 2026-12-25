import { serve } from '@hono/node-server';

import { createApp } from './app.ts';
import { databaseUrl } from './config.ts';
import { openDb } from './db.ts';

const db = await openDb(databaseUrl());
const port = Number(process.env.PORT ?? 8080);
const server = serve({ fetch: createApp(db).fetch, port }, () =>
  console.log(`Máy chủ Lịch Ta chạy ở cổng ${port}`),
);

for (const signal of ['SIGINT', 'SIGTERM'] as const) {
  process.on(signal, () => {
    server.close(() => db.end().then(() => process.exit(0)));
  });
}
