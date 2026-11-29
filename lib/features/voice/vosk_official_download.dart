import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../data/storage/model_storage.dart';
import 'voice_models.dart';

/// R16: tightly scoped path/hash policy for the one pinned Alpha Cephei ZIP.
/// The protected ModelStorage and all GGUF downloads are unchanged.
abstract final class VoskOfficialDownload {
  static const name = 'vosk-model-small-fa-0.42.zip';

  static Future<File> resolve(String fileName) async {
    if (fileName != name) {
      throw const FormatException('فقط فایل رسمی Vosk انتخاب‌شده مجاز است.');
    }
    return File(p.join((await ModelStorage.modelsDir()).path, name));
  }

  static Future<String> validateAndHash(String path) async {
    final basename = p.basename(path);
    if (basename != name && basename != '$name.part') {
      throw const FormatException('مسیر ZIP معتبر نیست.');
    }
    final file = File(path);
    final size = await file.length();
    if (size < 8 ||
        size > VoiceModels.voskPersian.files.single.sizeBytes) {
      throw const FormatException('اندازه بسته Vosk معتبر نیست.');
    }
    final input = await file.open();
    try {
      final signature = await input.read(4);
      if (signature.length != 4 || signature[0] != 0x50 ||
          signature[1] != 0x4b || signature[2] != 0x03 ||
          signature[3] != 0x04) {
        throw const FormatException('فایل انتخاب‌شده ZIP معتبر نیست.');
      }
    } finally {
      await input.close();
    }
    // The download manager compares this digest to the independently pinned
    // official SHA-256 and exact byte length, before promoting a .part.
    return (await sha256.bind(file.openRead()).first).toString();
  }
}
