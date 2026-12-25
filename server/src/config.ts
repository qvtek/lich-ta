export function databaseUrl(): string {
  const url = process.env.DATABASE_URL;
  if (url) return url;
  const password = process.env.POSTGRES_PASSWORD;
  if (!password) {
    console.error('Thiếu POSTGRES_PASSWORD trong file .env');
    process.exit(1);
  }
  const host = process.env.POSTGRES_HOST ?? 'db';
  return `postgres://lichta:${encodeURIComponent(password)}@${host}/lichta`;
}
