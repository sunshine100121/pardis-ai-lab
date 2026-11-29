import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:ondevice_llm/features/knowledge/folder_library.dart';
import 'package:ondevice_llm/features/zim/zim_content_batches.dart';
import 'package:ondevice_llm/features/zim/zim_content_index.dart';
import 'package:ondevice_llm/features/zim/zim_index_step.dart';
import 'package:ondevice_llm/features/zim/zim_source.dart';

import 'support/persian_zim_fixture.dart';

/// R13: compare the SAME step, SQLite engine, archive, batch size, metadata
/// checks and query. Only Reader lifetime differs. No owner data is touched.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('R13 paired builds: same pipeline, retained vs reopened Reader', () async {
    final fixture = persianZim(englishGarden: true);

    Future<({int micros, int opens, int entries, String evidence})> build({
      required bool retain,
      required Duration simulatedSafOpen,
    }) async {
      final db = sqlite3.openInMemory();
      final index = ZimContentIndex(db);
      final step = ZimIndexStep(index);
      var opens = 0;
      final watch = Stopwatch()..start();
      Future<ZimSource> open(String _) async {
        opens++;
        if (simulatedSafOpen > Duration.zero) {
          await Future<void>.delayed(simulatedSafOpen);
        }
        return fixture.fresh();
      }

      ZimContentBatches? retained;
      try {
        if (retain) {
          retained = await ZimContentBatches.open(
            'garden.zim', allowed: () => true, openSource: open,
          );
        }
        var cursor = 0, total = 1;
        while (cursor < total) {
          final result = await step.run(
            uri: 'garden.zim',
            size: fixture.size,
            modified: 1,
            allowed: () => true,
            sourceUnchanged: () async => true,
            hasStorageHeadroom: () async => true,
            retainedReader: retained,
            openSource: open,
            limit: 1,
          );
          expect(result.cursor, greaterThan(cursor));
          cursor = result.cursor;
          total = result.total;
        }
        final id = FolderLibrary.sourceId('garden.zim');
        final fingerprint = ZimContentIndex.fingerprint(
          archiveId: '01000000000000000000000000000000',
          size: fixture.size,
          modified: 1,
        );
        final hit = index.search('walnut irrigation', {id: fingerprint});
        expect(hit, isNotEmpty);
        final progress = index.progress(id, fingerprint);
        expect(progress, isNotNull);
        expect(progress!.cursor, total);
        // Include final descriptor close in BOTH paths' timed work.
        await retained?.close();
        retained = null;
        return (
          micros: watch.elapsedMicroseconds,
          opens: opens,
          entries: total,
          evidence: '${hit.first.title}|${hit.first.text}|${hit.first.entry}',
        );
      } finally {
        watch.stop();
        await retained?.close();
        db.close();
      }
    }

    int median(List<int> values) {
      final sorted = [...values]..sort();
      return sorted[sorted.length ~/ 2];
    }

    final legacyUs = <int>[], retainedUs = <int>[];
    // Every scenario uses its own empty DB, but identical fixture/read checks.
    // Alternate order and warm both paths before recording.
    await build(retain: false, simulatedSafOpen: const Duration(milliseconds: 2));
    await build(retain: true, simulatedSafOpen: const Duration(milliseconds: 2));
    for (var i = 0; i < 7; i++) {
      final firstRetained = i.isOdd;
      final first = await build(
        retain: firstRetained,
        simulatedSafOpen: const Duration(milliseconds: 2),
      );
      final second = await build(
        retain: !firstRetained,
        simulatedSafOpen: const Duration(milliseconds: 2),
      );
      final retained = firstRetained ? first : second;
      final legacy = firstRetained ? second : first;
      expect(retained.opens, 1);
      expect(legacy.opens, greaterThan(1));
      expect(retained.entries, legacy.entries);
      expect(retained.evidence, legacy.evidence);
      retainedUs.add(retained.micros);
      legacyUs.add(legacy.micros);
    }
    final fast = median(retainedUs);
    final slow = median(legacyUs);
    // 2ms per open is a TEST-ONLY simulated SAF penalty; this assertion
    // proves fewer opens improve this *modeled* I/O scenario, not a tablet.
    expect(fast, lessThan(slow));
    // ignore: avoid_print
    print('R13 FAIR PAIR simulatedSafOpen=2ms repeats=7 '
        'retainedMedianUs=$fast legacyMedianUs=$slow '
        'retainedOpens=1 legacyOpens>1 evidenceEqual=true');

    final naturalRetainedUs = <int>[], naturalLegacyUs = <int>[];
    for (var i = 0; i < 7; i++) {
      final retainedFirst = i.isEven;
      final a = await build(
        retain: retainedFirst, simulatedSafOpen: Duration.zero,
      );
      final b = await build(
        retain: !retainedFirst, simulatedSafOpen: Duration.zero,
      );
      final optimized = retainedFirst ? a : b;
      final old = retainedFirst ? b : a;
      expect(optimized.evidence, old.evidence);
      naturalRetainedUs.add(optimized.micros);
      naturalLegacyUs.add(old.micros);
    }
    // No assertion that natural CI speed improves: these tiny samples are
    // dominated by scheduler/caches rather than real Android SAF.
    // ignore: avoid_print
    print('R13 FAIR PAIR simulatedSafOpen=0 repeats=7 '
        'retainedMedianUs=${median(naturalRetainedUs)} '
        'legacyMedianUs=${median(naturalLegacyUs)}');
  });
}
