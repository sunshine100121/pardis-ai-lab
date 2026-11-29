import 'package:flutter_test/flutter_test.dart';
import 'package:ondevice_llm/features/chat/domain/turn_latency.dart';

void main() {
  test(
    'R01 keeps stage durations and first model delta without user content',
    () async {
      final tracker = TurnLatency();
      final value = await tracker.measure('routingMs', () async => 'ok');
      expect(value, 'ok');
      tracker.add('generationMs', 5);
      tracker.add('generationMs', 7);
      tracker.firstModelDelta();
      tracker.firstModelDelta();
      final report = tracker.snapshot();
      expect(report['routingMs'], isA<int>());
      expect(report['generationMs'], 12);
      expect(report['firstModelDeltaMs'], isA<int>());
      expect(report['untilReportMs'], isA<int>());
      expect(report.toString(), isNot(contains('question')));
    },
  );

  test('R01 records failed stage and rethrows without losing timing', () async {
    final tracker = TurnLatency();
    await expectLater(
      tracker.measure<void>('indexedSearchMs', () async {
        throw StateError('source failed');
      }),
      throwsStateError,
    );
    expect(tracker.snapshot()['indexedSearchMs'], isA<int>());
  });

  test('R01 splits ZIM and PDF check timings without file identifiers', () {
    final tracker = TurnLatency();
    tracker.fromOfflineChecks([
      {'file': 'private-garden.zim', 'elapsedMs': 75},
      {'file': 'private-home.pdf', 'elapsedMs': 125},
      {'file': 'private-book.pdf', 'elapsedMs': 30},
      {'file': 'نمایه متن دانشنامه', 'code': 'index_partial'},
    ]);
    final report = tracker.snapshot();
    expect(report['zimLookupReportedMs'], 75);
    expect(report['pdfReadReportedMs'], 155);
    expect(report['zimLookupCount'], 1);
    expect(report['pdfReadCount'], 2);
    expect(report.toString(), isNot(contains('private')));
  });

  test('R01 rejects unknown stages and negative durations', () async {
    final tracker = TurnLatency();
    tracker.add('routingMs', -1);
    expect(tracker.snapshot().containsKey('routingMs'), isFalse);
    await expectLater(
      tracker.measure<void>('userPrompt', () async {}),
      throwsArgumentError,
    );
  });
}
