import { randomInt } from 'node:crypto';

import {
  AccountError,
  createUser,
  deleteUser,
  findUser,
  setPassword,
} from './accounts.ts';
import { databaseUrl } from './config.ts';
import { openDb, type Db } from './db.ts';

const help = `Cách dùng:
  user add TÊN            tạo tài khoản, in ra mật khẩu
  user reset TÊN          đặt lại mật khẩu, đăng xuất mọi máy
  user list               xem các tài khoản
  user remove TÊN --yes   xoá tài khoản cùng toàn bộ lịch của người đó`;

const messages: Record<string, string> = {
  bad_username: 'Tên dài 2 đến 40 ký tự, chỉ gồm chữ, số, dấu . _ -',
  username_taken: 'Tên này có rồi',
};

/** Dễ đọc cho nhau qua điện thoại: bỏ các ký tự nhìn giống nhau. */
function newPassword(): string {
  const letters = 'abcdefghjkmnpqrstuvwxyz23456789';
  const group = () =>
    Array.from({ length: 4 }, () => letters[randomInt(letters.length)]).join(
      '',
    );
  return [group(), group(), group(), group()].join('-');
}

async function run(db: Db, [command, name, flag]: string[]): Promise<boolean> {
  if (command === 'list') {
    const { rows } = await db.query(
      `SELECT username,
         (SELECT count(*) FROM sessions s WHERE s.user_id = u.id) AS devices,
         (SELECT max(last_used_at) FROM sessions s WHERE s.user_id = u.id)
           AS last_used
       FROM users u ORDER BY username`,
    );
    if (rows.length === 0) console.log('Chưa có tài khoản nào');
    for (const { username, devices, last_used } of rows) {
      const used = last_used?.toISOString().slice(0, 10) ?? 'chưa dùng';
      console.log(`${username}: ${devices} máy, dùng gần nhất ${used}`);
    }
    return true;
  }
  if (!name || !['add', 'reset', 'remove'].includes(command ?? '')) {
    console.log(help);
    return false;
  }
  if (command === 'add') {
    const password = newPassword();
    const user = await createUser(db, name, password);
    console.log(`Đã tạo tài khoản: ${user.username}\nMật khẩu: ${password}`);
    return true;
  }
  const user = await findUser(db, name);
  if (!user) {
    console.log(`Không có tài khoản ${name}`);
    return false;
  }
  if (command === 'reset') {
    const password = newPassword();
    await setPassword(db, user, password);
    console.log(`Mật khẩu mới của ${user.username}: ${password}`);
    return true;
  }
  if (flag !== '--yes') {
    console.log(
      `Sẽ xoá ${user.username} cùng toàn bộ lịch trên máy chủ, không lấy lại ` +
        'được. Chắc thì gõ lại lệnh và thêm --yes',
    );
    return false;
  }
  await deleteUser(db, user);
  console.log(`Đã xoá ${user.username}`);
  return true;
}

const db = await openDb(databaseUrl());
try {
  if (!(await run(db, process.argv.slice(2)))) process.exitCode = 1;
} catch (error) {
  if (!(error instanceof AccountError)) throw error;
  console.log(messages[error.code] ?? error.code);
  process.exitCode = 1;
} finally {
  await db.end();
}
