import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'zim_subtitles.dart';

/// R15: machine-translated captions are local, archive-revision-scoped,
/// and never become visible as a partial file after crash/cancel.
abstract final class ZimCaptionCache {
  static Future<File> fileFor(String identity) async {
    final digest = sha256.convert(utf8.encode(identity)).toString();
    final home = await getApplicationSupportDirectory();
    return File(p.join(home.path, 'pala-zim-captions', '$digest.srt'));
  }

  static Future<List<ZimSubtitleCue>> read(String identity) async {
    try {
      final file = await fileFor(identity);
      if (!await file.exists() ||
          await file.length() > ZimSubtitles.maxCaptionCharacters) {
        return const [];
      }
      return ZimSubtitles.parse(await file.readAsString());
    } catch (_) {
      // An invalid cache must never stop local video playback.
      return const [];
    }
  }

  static Future<void> saveAtomic(
    String identity,
    List<ZimSubtitleCue> captions, {
    bool Function()? cancelled,
  }) async {
    if (captions.isEmpty || cancelled?.call() == true) {
      throw StateError('زیرنویس ناقص یا پردازش متوقف‌شده ذخیره نشد.');
    }
    final content = ZimSubtitles.srt(captions);
    if (content.length > ZimSubtitles.maxCaptionCharacters) {
      throw StateError('زیرنویس بیش از حد بزرگ است.');
    }
    final file = await fileFor(identity);
    final temporary = File('${file.path}.pending');
    try {
      await file.parent.create(recursive: true);
      await temporary.writeAsString(content, flush: true);
      if (cancelled?.call() == true) {
        throw StateError('تبدیل متوقف شد؛ زیرنویس ناقص ذخیره نشد.');
      }
      await temporary.rename(file.path);
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
  }
}
