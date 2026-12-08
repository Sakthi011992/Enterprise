import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Hands a downloaded file to the user: a browser download on the web, the system
/// save sheet on Android and iOS (the same call the ledger export uses).
/// Throws on failure. Tests override [subFileSaverProvider] with a recorder.
typedef SubFileSaver = Future<void> Function(String filename, List<int> bytes);

Future<void> _save(String filename, List<int> bytes) async {
  final dot = filename.lastIndexOf('.');
  final ext = dot < 0 ? 'txt' : filename.substring(dot + 1);
  await FilePicker.platform.saveFile(
    dialogTitle: filename,
    fileName: filename,
    type: FileType.custom,
    allowedExtensions: [ext],
    bytes: Uint8List.fromList(bytes),
  );
}

final subFileSaverProvider = Provider<SubFileSaver>((ref) => _save);
