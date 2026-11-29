import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ondevice_llm/features/knowledge/folder_library.dart';
import 'package:ondevice_llm/features/zim/zim_index_job_coordinator.dart';
import 'package:ondevice_llm/features/zim/zim_index_overview.dart';
import 'package:ondevice_llm/features/zim/zim_index_storage.dart';
import 'offline_zim_reliability_test.dart' show FixtureFolder;
import 'support/persian_zim_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('R12 job survives screen listener removal and writes complete SQLite cursor', () async {
    final dir = await Directory.systemTemp.createTemp('pala-r12-work-');
    addTearDown(() => dir.delete(recursive: true));
    final folder = FixtureFolder({'garden.zim': persianZim(englishGarden: true)});
    final library = FolderLibrary(access: folder);
    await library.refresh();
    final storage = ZimIndexStorage(
      directory: dir, maxDatabaseBytes: 2 * 1024 * 1024,
      reserveBytes: 1, availableBytes: () async => 16 * 1024 * 1024,
    );
    final job = ZimIndexJobCoordinator(library);
    addTearDown(job.dispose);
    final first = Completer<void>();
    void onChange() {
      if (job.cursor > 0 && !first.isCompleted) first.complete();
    }
    job.addListener(onChange);
    job.start(
      sourceUri: 'garden.zim', storage: storage,
      databaseLimit: 2 * 1024 * 1024, entriesPerBatch: 1,
    );
    await first.future.timeout(const Duration(seconds: 10));
    expect(job.running, isTrue);
    job.removeListener(onChange); // Simulated widget disposing its listener.
    await job.finished;
    expect(job.running, isFalse);
    expect(job.cursor, job.total);
    expect(job.total, greaterThan(0));
    expect(job.message, contains('تکمیل شد'));
    // R13: real owner-facing status contains timing, not private source text.
    expect(job.message, contains('زمان:'));
    expect(job.message, contains('بازکردن فایل: 1 بار'));
    expect(job.lastDiagnostics?['sourceOpens'], 1);
    expect(job.lastDiagnostics?['totalElapsedUs'], greaterThan(0));
    expect(job.lastDiagnostics?.keys, isNot(contains('uri')));
    final state = await ZimIndexOverview.read(library, storage);
    expect(state[FolderLibrary.sourceId('garden.zim')]!.completed, isTrue);
  });

  test('R12 explicit stop persists cursor and owner can continue without clearing', () async {
    final dir = await Directory.systemTemp.createTemp('pala-r12-pause-');
    addTearDown(() => dir.delete(recursive: true));
    final folder = FixtureFolder({'garden.zim': persianZim()});
    final library = FolderLibrary(access: folder);
    await library.refresh();
    final storage = ZimIndexStorage(
      directory: dir, maxDatabaseBytes: 2 * 1024 * 1024,
      reserveBytes: 1, availableBytes: () async => 16 * 1024 * 1024,
    );
    final job = ZimIndexJobCoordinator(library);
    addTearDown(job.dispose);
    var stopRequested = false;
    void stopAfterFirst() {
      if (!stopRequested && job.cursor >= 1 && job.running) {
        stopRequested = true;
        job.stop();
      }
    }
    job.addListener(stopAfterFirst);
    job.start(
      sourceUri: 'garden.zim', storage: storage,
      databaseLimit: 2 * 1024 * 1024, entriesPerBatch: 1,
    );
    await job.finished;
    job.removeListener(stopAfterFirst);
    expect(job.running, isFalse);
    expect(job.cursor, greaterThan(0));
    expect(job.cursor, lessThan(job.total));
    expect(job.message, contains('متوقف'));
    final first = job.cursor;
    job.start(
      sourceUri: 'garden.zim', storage: storage,
      databaseLimit: 2 * 1024 * 1024, entriesPerBatch: 2,
    );
    await job.finished;
    expect(job.cursor, greaterThan(first));
    expect(job.cursor, job.total);
    expect(job.message, contains('تکمیل شد'));
  });

  test('R12 fail-closed when storage is unavailable, without opening ZIM', () async {
    final dir = await Directory.systemTemp.createTemp('pala-r12-no-space-');
    addTearDown(() => dir.delete(recursive: true));
    final folder = FixtureFolder({'garden.zim': persianZim()});
    final library = FolderLibrary(access: folder);
    await library.refresh();
    final job = ZimIndexJobCoordinator(library);
    addTearDown(job.dispose);
    job.start(
      sourceUri: 'garden.zim',
      storage: ZimIndexStorage(
        directory: dir, maxDatabaseBytes: 2 * 1024 * 1024,
        reserveBytes: 2 * 1024 * 1024, availableBytes: () async => 0,
      ),
      databaseLimit: 2 * 1024 * 1024,
    );
    await job.finished;
    expect(job.running, isFalse);
    expect(job.message, contains('فضای کافی'));
    expect(folder.opened, isEmpty);
  });
}
