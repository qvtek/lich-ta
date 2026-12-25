import pg from 'pg';

export type Db = pg.Pool;
export type Tx = pg.PoolClient;

/** Mỗi phần tử là một lần đổi cấu trúc. Chỉ thêm vào cuối, không sửa cái cũ. */
const migrations = [
  `
  CREATE TABLE users (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    username text NOT NULL UNIQUE,
    password_hash text NOT NULL,
    -- Số thứ tự của lần thay đổi gần nhất, riêng cho từng người.
    seq bigint NOT NULL DEFAULT 0,
    created_at timestamptz NOT NULL DEFAULT now()
  );

  CREATE TABLE sessions (
    token_hash bytea PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES users ON DELETE CASCADE,
    device text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    last_used_at timestamptz NOT NULL DEFAULT now()
  );
  CREATE INDEX sessions_user ON sessions (user_id);

  -- Bản hiện hành của mọi mục. Khoá chính có user_id nên hai người trùng mã
  -- mục cũng không đụng nhau.
  CREATE TABLE records (
    user_id uuid NOT NULL REFERENCES users ON DELETE CASCADE,
    kind text NOT NULL,
    id text NOT NULL,
    data jsonb NOT NULL,
    updated_at timestamptz NOT NULL,
    deleted_at timestamptz,
    seq bigint NOT NULL,
    PRIMARY KEY (user_id, kind, id)
  );
  CREATE UNIQUE INDEX records_seq ON records (user_id, seq);

  -- Bản bị thay hoặc bị bỏ vì cũ hơn, giữ một thời gian để khôi phục.
  CREATE TABLE history (
    user_id uuid NOT NULL REFERENCES users ON DELETE CASCADE,
    kind text NOT NULL,
    id text NOT NULL,
    data jsonb NOT NULL,
    updated_at timestamptz NOT NULL,
    deleted_at timestamptz,
    saved_at timestamptz NOT NULL DEFAULT now()
  );
  CREATE INDEX history_user ON history (user_id, saved_at);
  `,
  `
  -- Mỗi lần người dùng cho phép Claude là một dòng. Tách khỏi sessions để chìa
  -- của Claude không đổi được mật khẩu hay xoá được tài khoản.
  CREATE TABLE grants (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES users ON DELETE CASCADE,
    client_id text NOT NULL,
    access_hash bytea NOT NULL UNIQUE,
    access_expires_at timestamptz NOT NULL,
    refresh_hash bytea NOT NULL UNIQUE,
    -- Chìa làm mới vừa bị thay, và lúc thay.
    old_refresh_hash bytea UNIQUE,
    refreshed_at timestamptz NOT NULL DEFAULT now(),
    created_at timestamptz NOT NULL DEFAULT now()
  );
  CREATE INDEX grants_user ON grants (user_id);

  CREATE TABLE oauth_codes (
    code_hash bytea PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES users ON DELETE CASCADE,
    client_id text NOT NULL,
    redirect_uri text NOT NULL,
    challenge text NOT NULL,
    expires_at timestamptz NOT NULL
  );
  CREATE INDEX oauth_codes_user ON oauth_codes (user_id);
  `,
];

export async function transaction<T>(
  db: Db,
  run: (tx: Tx) => Promise<T>,
): Promise<T> {
  const tx = await db.connect();
  let broken = false;
  try {
    await tx.query('BEGIN');
    const result = await run(tx);
    await tx.query('COMMIT');
    return result;
  } catch (error) {
    await tx.query('ROLLBACK').catch(() => (broken = true));
    throw error;
  } finally {
    tx.release(broken);
  }
}

/** Kết nối và đưa database lên cấu trúc mới nhất. */
export async function openDb(url: string): Promise<Db> {
  const db = new pg.Pool({ connectionString: url, max: 10 });
  // Postgres khởi động lại thì kết nối rảnh báo lỗi; đừng để sập cả máy chủ.
  db.on('error', (error) => console.error('postgres:', error.message));
  await transaction(db, async (tx) => {
    // Hai tiến trình cùng mở thì làm lần lượt.
    await tx.query('SELECT pg_advisory_xact_lock(5310)');
    await tx.query('CREATE TABLE IF NOT EXISTS schema_version (version int)');
    const { rows } = await tx.query('SELECT version FROM schema_version');
    const current: number = rows[0]?.version ?? 0;
    if (current > migrations.length) {
      throw new Error('Database của bản máy chủ mới hơn, hãy cập nhật máy chủ');
    }
    for (const sql of migrations.slice(current)) await tx.query(sql);
    await tx.query('DELETE FROM schema_version');
    await tx.query('INSERT INTO schema_version VALUES ($1)', [
      migrations.length,
    ]);
  });
  return db;
}
