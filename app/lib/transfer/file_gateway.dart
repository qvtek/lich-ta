import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Hộp chọn file của máy, thay được khi test.
abstract interface class FileGateway {
  /// Nội dung file người dùng chọn, null nếu bấm huỷ.
  Future<Uint8List?> open();

  /// Trả về false nếu người dùng bấm huỷ.
  Future<bool> save(String name, String mimeType, Uint8List bytes);
}

class DeviceFiles implements FileGateway {
  const DeviceFiles();

  // Không lọc theo đuôi: nhiều máy làm mờ luôn file .ics hợp lệ.
  @override
  Future<Uint8List?> open() async =>
      (await FilePicker.pickFile())?.readAsBytes();

  @override
  Future<bool> save(String name, String mimeType, Uint8List bytes) async =>
      await FilePicker.saveFile(
        fileName: name,
        bytes: bytes,
        mimeType: mimeType,
      ) !=
      null;
}
