import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:lichta/data/database.dart';

/// Database trong bộ nhớ, mỗi test một cái riêng.
AppDatabase testDatabase() {
  // Mỗi database ở đây có bộ nhớ riêng nên không sợ ghi đè nhau.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
}
