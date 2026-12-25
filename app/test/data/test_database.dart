import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:lichta/data/database.dart';

/// Database trong bộ nhớ, mỗi test một cái riêng.
AppDatabase testDatabase() => AppDatabase(
  DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
);
