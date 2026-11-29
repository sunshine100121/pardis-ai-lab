import 'package:flutter_test/flutter_test.dart';
import 'package:ondevice_llm/features/chat/domain/entities/turn_run.dart';

void main() {
  test('R01 only numeric known timing steps survive persisted metrics', () {
    final valid = TurnRun.safeMetrics({
      'latency': {
        'modelLoadMs': 200,
        'directSourceSearchMs': 3400,
        'indexedSearchMs': 80,
        'translationMs': 300,
        'firstModelDeltaMs': 5200,
        'untilReportMs': 6000,
        'pdfReadCount': 1,
      },
    });
    expect(valid['latency'], isA<Map>());
    expect((valid['latency'] as Map)['untilReportMs'], 6000);

    for (final invalid in [
      {'modelLoadMs': 50, 'userQuestion': 'private'},
      {'pdfReadReportedMs': 'file-name.pdf'},
      {'generationMs': -1},
      {'generationMs': 86400001},
    ]) {
      expect(
        TurnRun.safeMetrics({'latency': invalid}),
        isNot(contains('latency')),
      );
    }
  });
}
