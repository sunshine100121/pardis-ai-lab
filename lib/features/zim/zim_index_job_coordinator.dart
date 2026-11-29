import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../knowledge/folder_library.dart';
import 'zim_index_service.dart';
import 'zim_index_storage.dart';

/// R12: this provider belongs to the app-level ProviderScope, not to an
/// individual knowledge screen. Leaving that screen does not stop work.
/// Android may still stop the whole process; the SQLite cursor survives.
final zimIndexJobProvider = Provider<ZimIndexJobCoordinator>((ref) {
  final job = ZimIndexJobCoordinator(ref.read(folderLibraryProvider));
  ref.onDispose(job.dispose);
  return job;
});

class ZimIndexJobCoordinator extends ChangeNotifier {
  ZimIndexJobCoordinator(this.library);

  final FolderLibrary library;
  ZimIndexService? _service;
  Future<void>? _finished;
  bool _disposed = false;
  bool running = false;
  String? uri, message;
  int cursor = 0, total = 0, skipped = 0;
  /// R13: counts/timings only; never a file URI, query or article body.
  Map<String, int>? lastDiagnostics;
  Future<void> get finished => _finished ?? Future<void>.value();

  void start({
    required String sourceUri,
    required ZimIndexStorage storage,
    required int databaseLimit,
    int entriesPerBatch = 16,
  }) {
    if (_disposed) throw StateError('مدیر نمایه‌سازی غیرفعال است');
    if (running) throw StateError('نمایه‌سازی دیگری در حال انجام است');
    if (databaseLimit <= 0) throw ArgumentError.value(databaseLimit);
    running = true;
    uri = sourceUri;
    cursor = total = skipped = 0;
    lastDiagnostics = null;
    message = 'نمایه‌سازی شروع شد؛ خروج از این صفحه آن را متوقف نمی‌کند.';
    _service = ZimIndexService(
      library,
      storage.withDatabaseLimit(databaseLimit),
    );
    notifyListeners();
    _finished = _run(sourceUri, _service!, entriesPerBatch);
  }

  Future<void> _run(
    String sourceUri,
    ZimIndexService service,
    int entriesPerBatch,
  ) async {
    try {
      final result = await service.run(
        uri: sourceUri,
        allowed: () => !_disposed,
        entriesPerBatch: entriesPerBatch,
        onDiagnostics: (snapshot) {
          if (!_disposed) lastDiagnostics = snapshot;
        },
        onProgress: (next, count, rejected) {
          if (_disposed) return;
          cursor = next;
          total = count;
          skipped = rejected;
          message = 'نمایه‌سازی: $cursor از $total مدخل؛ ردشده: $skipped';
          notifyListeners();
        },
      );
      if (_disposed) return;
      cursor = result.cursor;
      total = result.total;
      skipped = result.skipped;
      message = result.cancelled
          ? 'نمایه‌سازی متوقف شد؛ برای ادامه دوباره روی همان دانشنامه بزنید.'
          : 'پیمایش دانشنامه تکمیل شد؛ ردشده: $skipped.';
      final timing = lastDiagnostics;
      if (timing != null) {
        final elapsed = ((timing['totalElapsedUs'] ?? 0) / 1000000)
            .toStringAsFixed(1);
        final opens = timing['sourceOpens'] ?? 0;
        message = '$message زمان: $elapsed ثانیه؛ بازکردن فایل: $opens بار.';
      }
    } catch (error) {
      if (!_disposed) {
        message = error is StateError
            ? 'نمایه‌سازی متوقف شد: ${error.message}'
            : 'نمایه‌سازی کامل نشد؛ فضا، فایل و مجوز را بررسی کنید.';
      }
    } finally {
      if (!_disposed) {
        running = false;
        _service = null;
        notifyListeners();
      }
    }
  }

  /// Stop is *explicit*, never called because a screen navigated away.
  void stop() {
    if (!running || _disposed) return;
    _service?.stop();
    message = 'درخواست توقف ثبت شد؛ پس از پایان دسته جاری متوقف می‌شود.';
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _service?.stop(); // App ProviderScope itself is closing.
    super.dispose();
  }
}
