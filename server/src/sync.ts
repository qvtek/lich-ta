import { transaction, type Db, type Tx } from './db.ts';

export const kinds = [
  'calendar',
  'event',
  'exception',
  'task',
  'reminder',
] as const;
export type Kind = (typeof kinds)[number];

/** Một mục của lịch. [data] là cả dòng như app lưu, máy chủ không sửa. */
export interface Change {
  kind: Kind;
  id: string;
  updatedAt: Date;
  deletedAt: Date | null;
  data: Record<string, unknown>;
}

export interface SyncResult {
  /** Gửi lại ở lần sau để chỉ nhận phần mới. App không cần hiểu bên trong. */
  cursor: string;
  /** Còn nữa, gọi tiếp ngay với [cursor]. */
  more: boolean;
  /** Máy chủ vừa chạy lại: app phải gửi lại mọi thứ đang có. */
  reset: boolean;
  changes: Change[];
}

export const pageSize = 500;
const historyDays = 90;

interface Row {
  kind: Kind;
  id: string;
  updated_at: Date;
  deleted_at: Date | null;
  data: Record<string, unknown>;
  seq: string;
}

const toChange = (row: Row): Change => ({
  kind: row.kind,
  id: row.id,
  updatedAt: row.updated_at,
  deletedAt: row.deleted_at,
  data: row.data,
});

/**
 * Khoá theo người: hai máy của cùng một người gửi cùng lúc thì lần lượt, nên
 * không máy nào lỡ mất một số thứ tự.
 */
export async function lockUser(
  tx: Tx,
  userId: string,
): Promise<{ seq: number; now: Date }> {
  const { rows } = await tx.query<{ seq: string; now: Date }>(
    'SELECT seq, clock_timestamp() AS now FROM users WHERE id = $1 FOR UPDATE',
    [userId],
  );
  if (!rows[0]) throw new Error('Tài khoản vừa bị xoá');
  return { seq: Number(rows[0].seq), now: rows[0].now };
}

/** Ghi các thay đổi, trả về số thứ tự mới và những bản thua. */
export async function store(
  tx: Tx,
  userId: string,
  state: { seq: number; now: Date },
  changes: Change[],
): Promise<{ seq: number; lost: Change[] }> {
  let { seq } = state;
  const { now } = state;
  const lost: Change[] = [];
  for (const change of changes) {
    // Đồng hồ máy chạy nhanh thì không được thắng mãi.
    const updatedAt = change.updatedAt > now ? now : change.updatedAt;
    const values = [
      userId,
      change.kind,
      change.id,
      JSON.stringify(change.data),
      updatedAt,
      change.deletedAt,
    ];
    const { rows } = await tx.query<{ older: boolean; same: boolean }>(
      `SELECT $5::timestamptz < updated_at AS older,
              data = $4::jsonb AND updated_at = $5
                AND deleted_at IS NOT DISTINCT FROM $6::timestamptz AS same
       FROM records WHERE user_id = $1 AND kind = $2 AND id = $3`,
      values,
    );
    const current = rows[0];
    if (current?.same) continue;
    if (current?.older) {
      lost.push(change);
      await tx.query(
        `INSERT INTO history (user_id, kind, id, data, updated_at, deleted_at)
         VALUES ($1, $2, $3, $4, $5, $6)`,
        values,
      );
      continue;
    }
    if (current) {
      await tx.query(
        `INSERT INTO history (user_id, kind, id, data, updated_at, deleted_at)
         SELECT user_id, kind, id, data, updated_at, deleted_at
         FROM records WHERE user_id = $1 AND kind = $2 AND id = $3`,
        [userId, change.kind, change.id],
      );
    }
    await tx.query(
      `INSERT INTO records
         (user_id, kind, id, data, updated_at, deleted_at, seq)
       VALUES ($1, $2, $3, $4, $5, $6, $7)
       ON CONFLICT (user_id, kind, id) DO UPDATE SET
         data = EXCLUDED.data, updated_at = EXCLUDED.updated_at,
         deleted_at = EXCLUDED.deleted_at, seq = EXCLUDED.seq`,
      [...values, ++seq],
    );
  }
  if (changes.length > 0) {
    await tx.query('UPDATE users SET seq = $2 WHERE id = $1', [userId, seq]);
    await tx.query(
      `DELETE FROM history
       WHERE user_id = $1 AND saved_at < now() - make_interval(days => $2)`,
      [userId, historyDays],
    );
  }
  return { seq, lost };
}

/**
 * Nhận thay đổi từ một máy, trả về những gì máy đó chưa có.
 *
 * Trùng thì bản sửa sau thắng. Bằng giờ nhau thì bản gửi tới sau thắng, vì app
 * chỉ ghi giờ tới giây. Bản thua được giữ trong bảng history.
 *
 * [epoch] đổi mỗi lần máy chủ khởi động. Database có thể vừa được khôi phục từ
 * bản sao lưu cũ, lúc đó số thứ tự app đang giữ không còn đáng tin, nên app và
 * máy chủ đối chiếu lại từ đầu. Mục giống nhau thì bỏ qua, nên không tốn mấy.
 */
export function sync(
  db: Db,
  epoch: string,
  userId: string,
  since: string,
  changes: Change[],
): Promise<SyncResult> {
  return transaction(db, async (tx) => {
    const state = await lockUser(tx, userId);
    const [sinceEpoch, sinceSeq] = since.split('.');
    const reset = since !== '' && sinceEpoch !== epoch;

    const { seq, lost } = await store(tx, userId, state, changes);

    const from = sinceEpoch === epoch ? Number(sinceSeq) : 0;
    const { rows: page } = await tx.query<Row>(
      `SELECT kind, id, updated_at, deleted_at, data, seq FROM records
       WHERE user_id = $1 AND seq > $2 ORDER BY seq LIMIT $3`,
      [userId, from, pageSize + 1],
    );
    const more = page.length > pageSize;
    if (more) page.pop();
    const cursor = more ? Number(page.at(-1)!.seq) : seq;

    // Máy gửi bản thua phải nhận lại bản thắng, dù đã từng nhận rồi.
    const winners: Row[] = [];
    const sent = new Set(page.map((row) => `${row.kind}/${row.id}`));
    for (const change of lost) {
      const key = `${change.kind}/${change.id}`;
      if (sent.has(key)) continue;
      sent.add(key);
      const { rows } = await tx.query<Row>(
        `SELECT kind, id, updated_at, deleted_at, data, seq FROM records
         WHERE user_id = $1 AND kind = $2 AND id = $3`,
        [userId, change.kind, change.id],
      );
      winners.push(...rows);
    }
    return {
      cursor: `${epoch}.${cursor}`,
      more,
      reset,
      changes: [...winners, ...page].map(toChange),
    };
  });
}
