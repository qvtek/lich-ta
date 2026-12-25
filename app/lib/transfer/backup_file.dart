import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show ValueSerializer;

import '../data/database.dart';
import '../data/occurrence.dart';
import '../data/planner_data.dart';

/// Tăng lên khi bản cũ của app không đọc được file mới nữa.
const _format = 1;
const _serializer = ValueSerializer.defaults(
  serializeDateTimeValuesAsString: true,
);

/// File do bản app mới hơn tạo ra.
class NewerBackupException implements Exception {}

/// File người dùng chọn, đã nhận ra loại.
sealed class OpenedFile {}

class BackupFile extends OpenedFile {
  BackupFile(this.data, this.createdAt);

  final PlannerData data;
  final DateTime createdAt;
}

class IcsFiles extends OpenedFile {
  IcsFiles(this.texts);

  final List<String> texts;
}

Uint8List encodeBackup(PlannerData data, DateTime now) {
  List<Object?> rows(List<dynamic> list) => [
    for (final row in list) row.toJson(serializer: _serializer),
  ];
  return utf8.encode(
    jsonEncode({
      'app': 'lichta',
      'format': _format,
      'createdAt': now.toUtc().toIso8601String(),
      'calendars': rows(data.calendars),
      'events': rows(data.events),
      'exceptions': rows(data.exceptions),
      'tasks': rows(data.tasks),
      'reminders': rows(data.reminders),
    }),
  );
}

/// Nhận ra bản sao lưu, file .ics, hoặc .zip chứa .ics như Google Lịch xuất.
///
/// Ném [FormatException] hoặc [NewerBackupException] nếu không đọc được.
OpenedFile openFile(Uint8List bytes) {
  if (bytes.length > 3 && bytes[0] == 0x50 && bytes[1] == 0x4b) {
    final texts = [
      for (final file in ZipDecoder().decodeBytes(bytes))
        if (file.isFile && file.name.toLowerCase().endsWith('.ics'))
          _text(file.readBytes() ?? Uint8List(0)),
    ];
    if (texts.isEmpty) throw const FormatException('zip không có .ics');
    return IcsFiles(texts);
  }
  final text = _text(bytes);
  if (text.startsWith('{')) return _decodeBackup(text);
  if (text.toUpperCase().contains('BEGIN:VCALENDAR')) return IcsFiles([text]);
  throw const FormatException('không phải file lịch');
}

String _text(Uint8List bytes) =>
    utf8.decode(bytes, allowMalformed: true).replaceFirst('\uFEFF', '').trim();

BackupFile _decodeBackup(String text) {
  final json = jsonDecode(text);
  if (json is! Map<String, dynamic> || json['app'] != 'lichta') {
    throw const FormatException('không phải bản sao lưu của Lịch Ta');
  }
  final format = json['format'];
  if (format is! int) throw const FormatException('thiếu số phiên bản');
  if (format > _format) throw NewerBackupException();
  // File bị sửa tay có thể sai kiểu ở bất cứ đâu, gom hết về một loại lỗi.
  try {
    List<T> rows<T>(
      String key,
      T Function(Map<String, dynamic> json, {ValueSerializer? serializer}) read,
    ) => [
      for (final row in json[key] as List)
        read(row as Map<String, dynamic>, serializer: _serializer),
    ];
    final data = PlannerData(
      calendars: rows('calendars', Calendar.fromJson),
      events: rows('events', Event.fromJson),
      exceptions: rows('exceptions', EventException.fromJson),
      tasks: rows('tasks', Task.fromJson),
      reminders: rows('reminders', Reminder.fromJson),
    );
    // Quy tắc lặp hỏng sẽ làm lịch không mở được, nên thử trước khi ghi.
    for (final event in data.events) {
      expandEvent(event, const [], event.startAt, event.startAt);
    }
    return BackupFile(data, DateTime.parse(json['createdAt'] as String));
  } catch (error) {
    throw FormatException('bản sao lưu bị hỏng: $error');
  }
}
