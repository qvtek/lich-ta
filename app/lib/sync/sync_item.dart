import 'dart:convert';

import 'package:drift/drift.dart';

import '../data/database.dart';
import '../data/occurrence.dart';

/// Các loại mục, đúng tên máy chủ dùng. Thứ tự là thứ tự ghi vào database: mục
/// được trỏ tới phải có trước.
enum SyncKind { calendar, event, exception, task, reminder }

typedef SyncKey = (SyncKind, String);

/// Giờ của app có phần triệu giây, máy chủ chỉ giữ tới phần nghìn.
DateTime _trim(DateTime time) => DateTime.fromMillisecondsSinceEpoch(
  time.millisecondsSinceEpoch,
  isUtc: true,
);

class _UtcSerializer extends ValueSerializer {
  const _UtcSerializer();

  static const _base = ValueSerializer.defaults(
    serializeDateTimeValuesAsString: true,
  );

  @override
  T fromJson<T>(dynamic json) => _base.fromJson<T>(json);

  @override
  dynamic toJson<T>(T value) => value is DateTime
      ? value.toUtc().toIso8601String()
      : _base.toJson<T>(value);
}

const _serializer = _UtcSerializer();

/// Một mục của lịch, ở dạng gửi đi và nhận về.
class SyncItem {
  SyncItem({
    required this.kind,
    required this.id,
    required DateTime updatedAt,
    required DateTime? deletedAt,
    required this.data,
  }) : updatedAt = _trim(updatedAt),
       deletedAt = deletedAt == null ? null : _trim(deletedAt);

  /// Từ một dòng trong database của app.
  factory SyncItem.ofRow(DataClass row) {
    final data = row.toJson(serializer: _serializer);
    final updatedAt = DateTime.parse(data.remove('updatedAt') as String);
    final deletedAt = data.remove('deletedAt') as String?;
    return SyncItem(
      kind: switch (row) {
        Calendar() => SyncKind.calendar,
        Event() => SyncKind.event,
        EventException() => SyncKind.exception,
        Task() => SyncKind.task,
        Reminder() => SyncKind.reminder,
        _ => throw ArgumentError.value(row),
      },
      id: switch (row) {
        EventException(:final eventId, :final originalDate) =>
          '$eventId/${originalDate.toUtc().toIso8601String()}',
        _ => data['id'] as String,
      },
      updatedAt: updatedAt,
      deletedAt: deletedAt == null ? null : DateTime.parse(deletedAt),
      data: data,
    );
  }

  factory SyncItem.fromJson(Map<String, dynamic> json) => SyncItem(
    kind: SyncKind.values.byName(json['kind'] as String),
    id: json['id'] as String,
    updatedAt: DateTime.parse(json['updatedAt'] as String),
    deletedAt: switch (json['deletedAt']) {
      null => null,
      final value => DateTime.parse(value as String),
    },
    data: json['data'] as Map<String, dynamic>,
  );

  final SyncKind kind;
  final String id;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  /// Các cột còn lại của dòng.
  final Map<String, dynamic> data;

  SyncKey get key => (kind, id);

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'id': id,
    'updatedAt': updatedAt.toIso8601String(),
    'deletedAt': deletedAt?.toIso8601String(),
    'data': data,
  };

  /// Để so hai bản. Chỉ đúng khi cả hai cùng lấy từ database của app, vì máy
  /// chủ không giữ thứ tự các cột.
  late final String content = jsonEncode(toJson());

  SyncItem at(DateTime updatedAt, {DateTime? deletedAt}) => SyncItem(
    kind: kind,
    id: id,
    updatedAt: updatedAt,
    deletedAt: deletedAt ?? this.deletedAt,
    data: data,
  );

  /// Dòng để ghi vào database. Ném lỗi nếu dữ liệu không đọc được, vì một quy
  /// tắc lặp hỏng sẽ làm cả lịch không mở được.
  DataClass toRow() {
    final json = {
      ...data,
      'updatedAt': updatedAt.toIso8601String(),
      'deletedAt': deletedAt?.toIso8601String(),
    };
    switch (kind) {
      case SyncKind.calendar:
        return Calendar.fromJson(json, serializer: _serializer);
      case SyncKind.event:
        final event = Event.fromJson(json, serializer: _serializer);
        expandEvent(event, const [], event.startAt, event.startAt);
        return event;
      case SyncKind.exception:
        return EventException.fromJson(json, serializer: _serializer);
      case SyncKind.task:
        return Task.fromJson(json, serializer: _serializer);
      case SyncKind.reminder:
        return Reminder.fromJson(json, serializer: _serializer);
    }
  }
}
