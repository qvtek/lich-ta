import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/data/database.dart';

import 'generated/schema.dart';

void main() {
  test('Nâng database từ bản 1 lên bản mới, giữ dữ liệu', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final verifier = SchemaVerifier(GeneratedHelper());
    final schema = await verifier.schemaAt(1);
    schema.rawDatabase
      ..execute(
        "INSERT INTO calendars (id, name, color, updated_at) "
        "VALUES ('default', '', 1, '2026-12-25T00:00:00.000Z')",
      )
      ..execute(
        'INSERT INTO events (id, title, start_at, end_at, all_day, timezone, '
        "calendar_id, created_at, updated_at) VALUES ('a', 'Cũ', "
        "'2026-12-25T00:00:00.000Z', '2026-12-26T00:00:00.000Z', 1, "
        "'Asia/Ho_Chi_Minh', 'default', '2026-12-25T00:00:00.000Z', "
        "'2026-12-25T00:00:00.000Z')",
      );
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 3);
    final event = await db.select(db.events).getSingle();
    expect(event.title, 'Cũ');
    expect(event.lunarUntil, isNull);
    await db.close();
  });
}
