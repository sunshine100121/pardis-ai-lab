import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../knowledge/folder_library.dart';
import 'zim_content_batches.dart';
import 'zim_content_index.dart';
import 'zim_index_storage.dart';

enum ZimIndexStage { notStarted, paused, completed, changed, error }

/// Persisted ZIM *text* index progress; not the lightweight folder listing.
class ZimIndexOverviewItem {
  const ZimIndexOverviewItem(
    this.stage, {
    this.cursor = 0,
    this.total = 0,
    this.skipped = 0,
  });
  final ZimIndexStage stage;
  final int cursor, total, skipped;
  int get percent => total <= 0 ? 0 : ((cursor * 100) ~/ total).clamp(0, 100);
  bool get completed => stage == ZimIndexStage.completed;

  String get label => switch (stage) {
    ZimIndexStage.notStarted => 'شروع نشده',
    ZimIndexStage.paused => 'ناتمام؛ قابل ادامه',
    ZimIndexStage.completed => 'پیمایش تکمیل شده',
    ZimIndexStage.changed => 'فایل تغییر کرده؛ نیازمند بررسی',
    ZimIndexStage.error => 'وضعیت نمایه قابل بررسی نیست',
  };
}

abstract final class ZimIndexOverview {
  static const notStarted = ZimIndexOverviewItem(ZimIndexStage.notStarted);

  /// Read a snapshot of the owner-enabled sources; never trust a stale
  /// SQLite cursor unless live SAF metadata and the archive identity agree.
  /// Do not open an archive without any saved index progress.
  static Future<Map<String, ZimIndexOverviewItem>> read(
    FolderLibrary library,
    ZimIndexStorage? storage,
  ) async {
    final saved = await library.state();
    final rows = (saved['files'] as List? ?? const [])
        .whereType<Map>()
        .where(
          (r) =>
              r['uri'] is String &&
              r['name'] is String &&
              (r['name'] as String).toLowerCase().endsWith('.zim'),
        )
        .toList();
    final result = <String, ZimIndexOverviewItem>{
      for (final row in rows)
        FolderLibrary.sourceId(row['uri'] as String): notStarted,
    };
    if (rows.isEmpty ||
        storage == null ||
        !await File(storage.indexPath).exists())
      return result;
    Database? db;
    try {
      db = sqlite3.open(storage.indexPath, mode: OpenMode.readOnly);
      final records = db.select(
        'SELECT source_id,fingerprint,cursor,total,skipped '
        'FROM zim_index_sources',
      );
      final indexed = <String, Row>{
        for (final row in records) row['source_id'] as String: row,
      };
      final live = await library.access.list();
      for (final row in rows) {
        final uri = row['uri'] as String;
        final id = FolderLibrary.sourceId(uri);
        final record = indexed[id];
        if (record == null) continue;
        final match = live.files.where(
          (file) =>
              file.uri == uri &&
              file.name == row['name'] &&
              file.size == row['size'] &&
              file.modified == row['modified'],
        );
        if (row['enabled'] != true || match.length != 1) {
          result[id] = const ZimIndexOverviewItem(ZimIndexStage.changed);
          continue;
        }
        ZimContentBatches? reader;
        try {
          reader = await ZimContentBatches.open(
            uri,
            allowed: () => row['enabled'] == true,
            openSource: library.access.open,
          ).timeout(const Duration(seconds: 8));
          final archive = reader.archive;
          final fingerprint = ZimContentIndex.fingerprint(
            archiveId: archive.identity,
            size: (row['size'] as num).toInt(),
            modified: (row['modified'] as num).toInt(),
          );
          if (record['fingerprint'] != fingerprint ||
              record['total'] != archive.entryCount) {
            result[id] = const ZimIndexOverviewItem(ZimIndexStage.changed);
            continue;
          }
          final cursor = record['cursor'] as int,
              total = record['total'] as int,
              skipped = record['skipped'] as int;
          if (total <= 0 || cursor < 0 || cursor > total || skipped < 0) {
            result[id] = const ZimIndexOverviewItem(ZimIndexStage.error);
          } else {
            result[id] = ZimIndexOverviewItem(
              cursor == total ? ZimIndexStage.completed : ZimIndexStage.paused,
              cursor: cursor,
              total: total,
              skipped: skipped,
            );
          }
        } catch (_) {
          result[id] = const ZimIndexOverviewItem(ZimIndexStage.error);
        } finally {
          await reader?.close();
        }
      }
    } catch (_) {
      // An unreadable index cannot be described as absent or completed.
      for (final row in rows) {
        result[FolderLibrary.sourceId(row['uri'] as String)] =
            const ZimIndexOverviewItem(ZimIndexStage.error);
      }
    } finally {
      db?.close();
    }
    return result;
  }
}
