import 'dart:math';

import '../data/days.dart';

const minutesPerDay = 24 * 60;

/// Khối thấp hơn mức này thì không đọc được chữ.
const minBlockMinutes = 30;

/// Phần của một mục nằm trong một ngày, tính bằng phút trên đồng hồ.
({int start, int end}) minutesOn(DateTime day, DateTime start, DateTime end) {
  int minute(DateTime time) {
    final local = time.toLocal();
    final on = dayOf(local);
    if (on.isBefore(day)) return 0;
    if (on.isAfter(day)) return minutesPerDay;
    return local.hour * 60 + local.minute;
  }

  // Mục ngắn sát nửa đêm thì đẩy lên cho khỏi lọt ra ngoài ngày.
  final from = min(minute(start), minutesPerDay - minBlockMinutes);
  return (start: from, end: max(minute(end), from + minBlockMinutes));
}

/// Mục trùng giờ thì đứng cạnh nhau: cột thứ mấy trên tổng số cột.
///
/// Kết quả cùng thứ tự với [spans].
List<({int lane, int lanes})> layoutLanes(List<({int start, int end})> spans) {
  final order = List.generate(spans.length, (i) => i)
    ..sort((a, b) {
      final byStart = spans[a].start.compareTo(spans[b].start);
      return byStart != 0 ? byStart : spans[b].end.compareTo(spans[a].end);
    });
  final result = List.filled(spans.length, (lane: 0, lanes: 1));
  var group = <int>[];
  var laneEnds = <int>[];

  void close() {
    for (final i in group) {
      result[i] = (lane: result[i].lane, lanes: laneEnds.length);
    }
    group = [];
    laneEnds = [];
  }

  for (final i in order) {
    final span = spans[i];
    if (laneEnds.isNotEmpty && laneEnds.reduce(max) <= span.start) close();
    var lane = laneEnds.indexWhere((end) => end <= span.start);
    if (lane < 0) {
      lane = laneEnds.length;
      laneEnds.add(span.end);
    } else {
      laneEnds[lane] = span.end;
    }
    result[i] = (lane: lane, lanes: 1);
    group.add(i);
  }
  close();
  return result;
}
