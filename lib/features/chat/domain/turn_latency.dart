import 'dart:async';

/// R01: per-turn timing only. No prompt text, document names, paths,
/// credentials or model content are collected.
class TurnLatency {
  final Stopwatch _whole = Stopwatch()..start();
  final Map<String, int> _durations = <String, int>{};
  int? _firstModelDeltaMs;

  static const allowedSteps = <String>{
    'prepareMs',
    'modelLoadMs',
    'routingMs',
    'webLookupMs',
    'promptAssemblyMs',
    'sourceRoutingMs',
    'directSourceSearchMs',
    'indexedSearchMs',
    'translationMs',
    'startAnswerMs',
    'generationAndToolsMs',
    'generationMs',
    'zimLookupReportedMs',
    'pdfReadReportedMs',
    'zimLookupCount',
    'pdfReadCount',
  };

  Future<T> measure<T>(String name, Future<T> Function() work) async {
    if (!allowedSteps.contains(name)) {
      throw ArgumentError.value(name, 'name', 'Unknown timing step');
    }
    final watch = Stopwatch()..start();
    try {
      return await work();
    } finally {
      add(name, watch.elapsedMilliseconds);
    }
  }

  /// Accumulate repeated generation rounds and per-file check timings.
  void add(String name, int milliseconds) {
    if (!allowedSteps.contains(name) || milliseconds < 0) return;
    _durations[name] = (_durations[name] ?? 0) + milliseconds;
  }

  void firstModelDelta() {
    _firstModelDeltaMs ??= _whole.elapsedMilliseconds;
  }

  /// The ZIM/PDF timings are sums of the separate per-file check reports.
  /// They may overlap with directSourceSearchMs and MUST NOT be added to it.
  void fromOfflineChecks(Iterable<Map<String, dynamic>> checks) {
    for (final check in checks) {
      final file = check['file'];
      if (file is! String) continue;
      final name = file.toLowerCase();
      final elapsed = check['elapsedMs'];
      if (name.endsWith('.zim')) {
        add('zimLookupCount', 1);
        if (elapsed is num && elapsed >= 0) {
          add('zimLookupReportedMs', elapsed.round());
        }
      } else if (name.endsWith('.pdf')) {
        add('pdfReadCount', 1);
        if (elapsed is num && elapsed >= 0) {
          add('pdfReadReportedMs', elapsed.round());
        }
      }
    }
  }

  /// This snapshot is taken before saving the answer. It intentionally does
  /// not pretend to include DB writes, post-answer memory or UI rendering.
  Map<String, int> snapshot() => {
    ..._durations,
    'untilReportMs': _whole.elapsedMilliseconds,
    if (_firstModelDeltaMs case final first?) 'firstModelDeltaMs': first,
  };
}
