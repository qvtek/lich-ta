import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Bảng chọn ngày của Flutter lấy ngày đầu tuần từ ngôn ngữ. Lớp này thay chỗ
/// đó bằng cài đặt của người dùng, phần chữ tiếng Việt giữ nguyên.
class WeekStartLocalizations
    extends LocalizationsDelegate<MaterialLocalizations> {
  const WeekStartLocalizations(this.weekStart);

  final int weekStart;

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'vi';

  @override
  Future<MaterialLocalizations> load(Locale locale) {
    // Nạp dữ liệu ngày tháng tiếng Việt trước khi tạo các định dạng.
    GlobalMaterialLocalizations.delegate.load(locale);
    return SynchronousFuture(_Vietnamese(weekStart));
  }

  @override
  bool shouldReload(WeekStartLocalizations old) => old.weekStart != weekStart;
}

class _Vietnamese extends MaterialLocalizationVi {
  _Vietnamese(this._weekStart)
    : super(
        fullYearFormat: DateFormat.y('vi'),
        compactDateFormat: DateFormat.yMd('vi'),
        shortDateFormat: DateFormat.yMMMd('vi'),
        mediumDateFormat: DateFormat.MMMEd('vi'),
        longDateFormat: DateFormat.yMMMMEEEEd('vi'),
        yearMonthFormat: DateFormat.yMMMM('vi'),
        shortMonthDayFormat: DateFormat.MMMd('vi'),
        decimalFormat: NumberFormat.decimalPattern('vi'),
        twoDigitZeroPaddedFormat: NumberFormat('00', 'vi'),
      );

  final int _weekStart;

  /// 0 là Chủ Nhật.
  @override
  int get firstDayOfWeekIndex => _weekStart % 7;
}
