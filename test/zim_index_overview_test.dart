import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:ondevice_llm/features/knowledge/folder_library.dart';
import 'package:ondevice_llm/features/zim/zim_index_overview.dart';
import 'package:ondevice_llm/features/zim/zim_index_service.dart';
import 'package:ondevice_llm/features/zim/zim_index_storage.dart';

import 'offline_zim_reliability_test.dart' show FixtureFolder;
import 'support/persian_zim_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'R11 status reflects persisted partial, complete and absent indexes',
    () async {
      final dir = await Directory.systemTemp.createTemp('pala-r11-');
      addTearDown(() => dir.delete(recursive: true));
      final source = persianZim(englishGarden: true);
      final folder = FixtureFolder({
        'garden.zim': source,
        'medical.zim': persianZim(),
      });
      final library = FolderLibrary(access: folder);
      await library.refresh();
      final storage = ZimIndexStorage(
        directory: dir,
        maxDatabaseBytes: 2 * 1024 * 1024,
        reserveBytes: 1,
        availableBytes: () async => 16 * 1024 * 1024,
      );
      final id = FolderLibrary.sourceId('garden.zim');
      var values = await ZimIndexOverview.read(library, storage);
      expect(values[id]!.stage, ZimIndexStage.notStarted);
      expect(values[id]!.percent, 0);
      await ZimIndexService(library, storage).run(
        uri: 'garden.zim',
        allowed: () => true,
        entriesPerBatch: 1,
      ); // fully indexes the small fixture
      values = await ZimIndexOverview.read(library, storage);
      expect(values[id]!.stage, ZimIndexStage.completed);
      expect(values[id]!.percent, 100);
      expect(values[id]!.total, greaterThan(0));
      expect(
        values[FolderLibrary.sourceId('medical.zim')]!.stage,
        ZimIndexStage.notStarted,
      );
      // Re-opening is from the same persistent database, not an in-memory bar.
      final again = await ZimIndexOverview.read(library, storage);
      expect(again[id]!.cursor, values[id]!.cursor);
      expect(again[id]!.skipped, values[id]!.skipped);
      expect(
        const ZimIndexOverviewItem(
          ZimIndexStage.paused,
          cursor: 1,
          total: 3,
        ).percent,
        33,
      );
    },
  );

  test(
    'R11 paused is never shown as green and version mismatch is not 100%',
    () async {
      final dir = await Directory.systemTemp.createTemp('pala-r11-part-');
      addTearDown(() => dir.delete(recursive: true));
      final folder = FixtureFolder({'garden.zim': persianZim()});
      final library = FolderLibrary(access: folder);
      await library.refresh();
      final storage = ZimIndexStorage(
        directory: dir,
        maxDatabaseBytes: 2 * 1024 * 1024,
        reserveBytes: 1,
        availableBytes: () async => 16 * 1024 * 1024,
      );
      final service = ZimIndexService(library, storage);
      await service.run(
        uri: 'garden.zim',
        allowed: () => true,
        entriesPerBatch: 1,
        onProgress: (cursor, total, skipped) => service.stop(),
      );
      final id = FolderLibrary.sourceId('garden.zim');
      final partial = (await ZimIndexOverview.read(library, storage))[id]!;
      expect(partial.stage, ZimIndexStage.paused);
      expect(partial.percent, lessThan(100));
      expect(partial.completed, isFalse);
      final db = sqlite3.open(storage.indexPath);
      db.execute(
        'UPDATE zim_index_sources SET fingerprint = ? WHERE source_id = ?',
        ['NaN', id],
      );
      db.close();
      final changed = (await ZimIndexOverview.read(library, storage))[id]!;
      expect(changed.stage, ZimIndexStage.changed);
      expect(changed.completed, isFalse);
    },
  );
}
