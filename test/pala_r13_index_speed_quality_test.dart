import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:ondevice_llm/features/knowledge/folder_library.dart';
import 'package:ondevice_llm/features/zim/zim_content_batches.dart';
import 'package:ondevice_llm/features/zim/zim_content_index.dart';
import 'package:ondevice_llm/features/zim/zim_index_service.dart';
import 'package:ondevice_llm/features/zim/zim_index_step.dart';
import 'package:ondevice_llm/features/zim/zim_index_storage.dart';
import 'package:ondevice_llm/features/zim/zim_source.dart';

import 'offline_zim_reliability_test.dart' show FixtureFolder;
import 'support/persian_zim_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('R13 one reader per indexing run; resume, metadata and scope unchanged', () async {
    final dir = await Directory.systemTemp.createTemp('pala-r13-reader-');
    addTearDown(() => dir.delete(recursive: true));
    final source = persianZim(englishGarden: true);
    final folder = FixtureFolder({'garden.zim': source});
    var count = 0;
    final handles = <SparseZimSource>[];
    folder.overrideOpen = (_) async {
      count++;
      final fresh = source.fresh();
      handles.add(fresh);
      return fresh;
    };
    final library = FolderLibrary(access: folder);
    await library.refresh();
    final storage = ZimIndexStorage(
      directory: dir,
      maxDatabaseBytes: 2 * 1024 * 1024,
      reserveBytes: 1,
      availableBytes: () async => 16 * 1024 * 1024,
    );
    final service = ZimIndexService(library, storage);
    Map<String, int>? diagnostics;
    final optimizedTimer = Stopwatch()..start();
    final first = await service.run(
      uri: 'garden.zim',
      allowed: () => true,
      entriesPerBatch: 1,
      onDiagnostics: (report) => diagnostics = report,
    );
    optimizedTimer.stop();
    // ignore: avoid_print
    print('R13 OPTIMIZED INDEX BUILD: ${optimizedTimer.elapsedMilliseconds}ms, SAF opens=$count');
    expect(first.cancelled, false);
    expect(first.cursor, first.total);
    expect(diagnostics, isNotNull);
    expect(diagnostics!['sourceOpens'], 1);
    expect(diagnostics!['batches'], greaterThan(1));
    expect(diagnostics!['readerExtractUs'], greaterThanOrEqualTo(0));
    expect(diagnostics!['revalidateCommitUs'], greaterThanOrEqualTo(0));
    expect(diagnostics!['preflightUs'], greaterThanOrEqualTo(0));
    expect(diagnostics!['totalElapsedUs'], greaterThan(0));
    expect(diagnostics!['rssMaxObservedBytes'],
        greaterThanOrEqualTo(diagnostics!['rssStartBytes']!));
    expect(diagnostics!.keys, isNot(contains('question')));
    expect(diagnostics!.keys, isNot(contains('uri')));
    expect(count, 1, reason: 'One SAF open for entire owner-started run');
    expect(handles.every((s) => s.closed), true);
    final db = sqlite3.open(storage.indexPath);
    addTearDown(db.close);
    final idx = ZimContentIndex(db);
    final id = FolderLibrary.sourceId('garden.zim');
    final fingerprint = ZimContentIndex.fingerprint(
      archiveId: '01000000000000000000000000000000',
      size: source.size,
      modified: 1,
    );
    final hits = idx.search('walnut irrigation', {id: fingerprint});
    expect(hits, isNotEmpty);
    expect(hits.first.text, contains('soil drainage'));
    final second = await service.run(
      uri: 'garden.zim',
      allowed: () => true,
      entriesPerBatch: 1,
    );
    expect(second.cursor, first.cursor);
    expect(count, 2, reason: 'Resume opens a new verified descriptor');
    expect(handles.every((s) => s.closed), true);
  });

  test('R13 same-query with-index vs no-index baseline: citations stay genuine', () async {
    final source = persianZim(englishGarden: true);
    const question = 'walnut irrigation';
    final id = FolderLibrary.sourceId('garden.zim');
    final fingerprint = ZimContentIndex.fingerprint(
      archiveId: '01000000000000000000000000000000',
      size: source.size,
      modified: 1,
    );
    // No index: direct read of the *same* permitted archive, without
    // deleting or mutating any index. Both paths use genuine ZIM article text.
    final directReader = await ZimContentBatches.open(
      'garden.zim',
      allowed: () => true,
      openSource: (_) async => source.fresh(),
    );
    final directTimer = Stopwatch()..start();
    final directHits = <({int entry, String title, String text})>[];
    var cursor = 0;
    try {
      do {
        final batch = await directReader.read(cursor: cursor, limit: 1);
        directHits.addAll(batch.articles.where((a) =>
            a.text.toLowerCase().contains('walnut') &&
            a.text.toLowerCase().contains('irrigation')));
        cursor = batch.next;
      } while (cursor < directReader.archive.entryCount);
    } finally {
      directTimer.stop();
      await directReader.close();
    }
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    final index = ZimContentIndex(db);
    final oldStyle = ZimIndexStep(index);
    var batchCursor = 0;
    var total = 1;
    var legacyOpens = 0;
    final legacyWatch = Stopwatch()..start();
    while (batchCursor < total) {
      final result = await oldStyle.run(
        uri: 'garden.zim',
        size: source.size,
        modified: 1,
        allowed: () => true,
        sourceUnchanged: () async => true,
        hasStorageHeadroom: () async => true,
        openSource: (_) async {
          legacyOpens++;
          return source.fresh();
        },
        limit: 1,
      );
      batchCursor = result.cursor;
      total = result.total;
    }
    legacyWatch.stop();
    final indexWatch = Stopwatch()..start();
    final indexed = index.search(question, {id: fingerprint});
    indexWatch.stop();
    expect(directHits, isNotEmpty);
    expect(indexed, isNotEmpty);
    expect(indexed.first.title, directHits.first.title);
    expect(indexed.first.text, directHits.first.text);
    expect(indexed.first.sourceId, id);
    expect(legacyOpens, greaterThan(1));
    // Only prints synthetic timing. CI time is noisy; no fabricated speedup.
    // ignore: avoid_print
    print('R13 BENCHMARK FIXED QUESTION: index-search=${indexWatch.elapsedMicroseconds}us '
        'no-index-direct-scan=${directTimer.elapsedMicroseconds}us '
        'legacy-steps-build=${legacyWatch.elapsedMilliseconds}ms '
        'legacy-opens=$legacyOpens citations-match=true');
  });

  test('R13 stopped run closes only reader and leaves committed cursor', () async {
    final dir = await Directory.systemTemp.createTemp('pala-r13-stop-');
    addTearDown(() => dir.delete(recursive: true));
    final source = persianZim(englishGarden: true);
    final handles = <SparseZimSource>[];
    final folder = FixtureFolder({'garden.zim': source});
    folder.overrideOpen = (_) async {
      final h = source.fresh();
      handles.add(h);
      return h;
    };
    final library = FolderLibrary(access: folder);
    await library.refresh();
    final storage = ZimIndexStorage(
      directory: dir, maxDatabaseBytes: 2 * 1024 * 1024,
      reserveBytes: 1, availableBytes: () async => 16 * 1024 * 1024,
    );
    final service = ZimIndexService(library, storage);
    final stopped = await service.run(
      uri: 'garden.zim', allowed: () => true, entriesPerBatch: 1,
      onProgress: (_, __, ___) => service.stop(),
    );
    expect(stopped.cancelled, true);
    expect(stopped.cursor, greaterThan(0));
    expect(handles, hasLength(1));
    expect(handles.single.closed, true);
    final resumed = await service.run(
      uri: 'garden.zim', allowed: () => true, entriesPerBatch: 1,
    );
    expect(resumed.cursor, resumed.total);
    expect(handles, hasLength(2));
    expect(handles.every((h) => h.closed), true);
  });
}
