import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Đưa giấy phép của hai font đi kèm vào trang "Xem giấy phép".
void registerFontLicenses() => LicenseRegistry.addLicense(() async* {
  for (final name in ['BeVietnamPro', 'PlayfairDisplay', 'NotoEmoji']) {
    final text = await rootBundle.loadString('fonts/$name-OFL.txt');
    yield LicenseEntryWithLineBreaks([name], text);
  }
});
