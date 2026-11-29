import 'dart:async';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../../data/network/web_search/search_models.dart';
import '../../inference/engine/llama_engine.dart';
import '../knowledge/folder_library.dart';
import '../settings/domain/entities/inference_settings.dart';
import 'zim_content_index.dart';
import 'zim_index_citations.dart';
import 'zim_index_storage.dart';
import 'zim_query_translation.dart';
import 'zim_wikipedia.dart';

/// Project-only retrieval from an existing derived index. The caller owns the
/// local inference engine and supplies live project authorization.
class ZimIndexedProjectSearch {
  final FolderLibrary library;
  final ZimIndexStorage storage;
  static int _pendingClose = 0;
  ZimIndexedProjectSearch(this.library, this.storage);

  Future<
    ({List<SearchResult> sources, int incomplete, int skipped, int errors})
  >
  search({
    required String question,
    required Set<String> sourceIds,
    required bool Function(String sourceId) allowed,
    required bool Function() cancelled,
    required LlamaEngine engine,
    required InferenceSettings settings,
    required String fallbackTemplate,
    Duration timeout = const Duration(seconds: 8),
    void Function(int milliseconds)? onTranslationElapsed,
  }) async {
    const empty = (
      sources: <SearchResult>[],
      incomplete: 0,
      skipped: 0,
      errors: 0,
    );
    // Invalid questions must not open project archives or wake local Qwen.
    if (question.trim().isEmpty ||
        question.length > 2000 ||
        sourceIds.isEmpty ||
        cancelled() ||
        !await File(storage.indexPath).exists())
      return empty;
    final db = sqlite3.open(storage.indexPath, mode: OpenMode.readWrite);
    try {
      final index = ZimContentIndex(
        db,
        maxDatabaseBytes: storage.maxDatabaseBytes,
      );
      final data = await library.state();
      final live = await library.access.list();
      final files = {for (final f in live.files) f.uri: f};
      final authorized = <String, ZimIndexedSource>{};
      final expected =
          <String, ({String uri, int size, int modified, String name})>{};
      var incomplete = 0, skipped = 0, errors = 0;
      for (final row in (data['files'] as List).whereType<Map>()) {
        final uri = row['uri'];
        if (uri is! String || row['name'] is! String || row['enabled'] != true)
          continue;
        final id = FolderLibrary.sourceId(uri);
        if (!sourceIds.contains(id) ||
            !allowed(id) ||
            cancelled() ||
            !index.containsSource(id))
          continue;
        final file = files[uri];
        if (file == null ||
            file.name != row['name'] ||
            file.size != row['size'] ||
            file.modified != row['modified'] ||
            !file.name.toLowerCase().endsWith('.zim')) {
          errors++;
          continue;
        }
        if (_pendingClose >= 2) {
          errors++;
          continue;
        }
        final wiki = ZimWikipedia(
          uri,
          openSource: (path) {
            if (!allowed(id) || cancelled())
              throw StateError('محدوده پروژه تغییر کرد');
            return library.access.open(path);
          },
        );
        var timedOut = false;
        try {
          final info = await (() async => (
            id: await wiki.archiveIdentity(),
            name: await wiki.name(),
            date: await wiki.archiveMetadata('Date'),
            language: await wiki.archiveMetadata('Language'),
          ))().timeout(timeout);
          if (!allowed(id) || cancelled()) continue;
          final fingerprint = ZimContentIndex.fingerprint(
            archiveId: info.id,
            size: file.size,
            modified: file.modified,
          );
          final progress = index.progress(id, fingerprint);
          if (progress == null) continue;
          if (progress.cursor < progress.total) incomplete++;
          skipped += progress.skipped;
          authorized[id] = (
            fingerprint: fingerprint,
            archiveId: info.id,
            name: info.name,
            date: info.date,
            language: info.language,
          );
          expected[id] = (
            uri: uri,
            size: file.size,
            modified: file.modified,
            name: file.name,
          );
        } on TimeoutException {
          timedOut = true;
          errors++;
        } catch (_) {
          errors++;
        } finally {
          if (timedOut) {
            _pendingClose++;
            unawaited(wiki.close().whenComplete(() => _pendingClose--));
          } else {
            await wiki.close();
          }
        }
      }
      if (authorized.isEmpty || cancelled()) {
        return (
          sources: <SearchResult>[],
          incomplete: incomplete,
          skipped: skipped,
          errors: errors,
        );
      }
      final onlyPersianArchives = authorized.values.every((source) {
        final code = source.language?.toLowerCase().trim() ?? '';
        return const {'fa', 'fas', 'per', 'pes'}.contains(code);
      });
      final nativePersianEvidence =
          onlyPersianArchives &&
          RegExp(r'[\u0600-\u06ff]').hasMatch(question) &&
          ZimIndexCitations(index)
              .search(ZimWikipedia.subjectQuery(question), authorized)
              .isNotEmpty;
      // Avoid waking Qwen just to translate an already-answered Persian
      // query. English or mixed project archives still use local translation.
      final fastQuery = ZimQueryTranslation.fastSpecialistTerms(question);
      final query = nativePersianEvidence
          ? null
          : fastQuery ??
                await (() async {
                  final translationClock = Stopwatch()..start();
                  try {
                    return await ZimQueryTranslation.englishTerms(
                      question,
                      engine: engine,
                      settings: settings,
                      fallbackTemplate: fallbackTemplate,
                      cancelled: cancelled,
                    );
                  } finally {
                    onTranslationElapsed?.call(
                      translationClock.elapsedMilliseconds,
                    );
                  }
                })();
      if (query == null && !nativePersianEvidence) errors++;
      if (cancelled())
        return (
          sources: <SearchResult>[],
          incomplete: incomplete,
          skipped: skipped,
          errors: errors,
        );
      final latest = await library.state();
      final current = await library.access.list();
      for (final id in authorized.keys.toList()) {
        final wanted = expected[id]!;
        final rowCount = (latest['files'] as List)
            .whereType<Map>()
            .where(
              (r) =>
                  r['uri'] == wanted.uri &&
                  r['enabled'] == true &&
                  r['size'] == wanted.size &&
                  r['modified'] == wanted.modified &&
                  r['name'] == wanted.name,
            )
            .length;
        final liveCount = current.files
            .where(
              (f) =>
                  f.uri == wanted.uri &&
                  f.size == wanted.size &&
                  f.modified == wanted.modified &&
                  f.name == wanted.name,
            )
            .length;
        if (!allowed(id) || cancelled() || rowCount != 1 || liveCount != 1) {
          authorized.remove(id);
          errors++;
        }
      }
      if (cancelled())
        return (
          sources: <SearchResult>[],
          incomplete: incomplete,
          skipped: skipped,
          errors: errors,
        );
      final citations = ZimIndexCitations(index);
      final original = citations.search(
        ZimWikipedia.subjectQuery(question),
        authorized,
        limit: 8,
      );
      final translated = query != null && query.trim() != question.trim()
          ? citations.search(query, authorized, limit: 8)
          : <SearchResult>[];
      // Rank only genuine retrieved excerpts. Prefer passages that cover
      // several question terms; a specialist archive wins a tie, but cannot
      // defeat stronger evidence just because its name looks relevant.
      // Compare coverage within each archive's language. Counting Persian
      // and English query words together makes both appear artificially
      // weak; English specialist evidence can then lose to a generic
      // Persian title. Never infer article truth from this lexical score.
      Set<String> terms(String value) => RegExp(
        r'[\p{L}\p{N}]{3,}',
        unicode: true,
      ).allMatches(value.toLowerCase()).map((m) => m.group(0)!).toSet();
      final persianWords = terms(ZimWikipedia.subjectQuery(question));
      final englishWords = terms(query ?? question);
      final gardenQuestion = RegExp(
        r'باغ|درخت|گردو|بادام|سرما|یخبندان|آبیاری|گیاه|horticultur|garden|walnut|almond|frost|cold hardiness|irrigat',
        caseSensitive: false,
      ).hasMatch(question + ' ' + (query ?? ''));
      final travelQuestion = RegExp(
        r'گردشگر|سفر|جاذبه|travel|touris|sightsee',
        caseSensitive: false,
      ).hasMatch(question + ' ' + (query ?? ''));
      // R06: an incidental shared word in a tag or unrelated article is
      // not evidence for the specifically named subject.
      final subject = ZimWikipedia.normalize(question).toLowerCase();
      final anchors = <String>{};
      void anchor(RegExp pattern, List<String> words) {
        if (pattern.hasMatch(subject)) anchors.addAll(words);
      }
      anchor(RegExp(r'شمعدانی|\\bgeranium\\b|\\bpelargonium\\b'), ['شمعدانی', 'geranium', 'pelargonium']);
      anchor(RegExp(r'انجیر|\\bfig\\b'), ['انجیر', 'fig', 'figs']);
      anchor(RegExp(r'مریخ|\\bmars\\b'), ['مریخ', 'mars']);
      anchor(RegExp(r'گردو|\\bwalnut\\b'), ['گردو', 'walnut']);
      anchor(RegExp(r'بادام|\\balmond\\b'), ['بادام', 'almond']);
      final seen = <String>{};
      final candidates = <({SearchResult source, int coverage, int field, bool subjectMatch, bool exactTitle})>[];
      for (final result in [...original, ...translated]) {
        if (!seen.add(result.url)) continue;
        final text = (result.title + ' ' + (result.pageText ?? ''))
            .toLowerCase();
        final language = result.archiveLanguage?.toLowerCase().trim() ?? '';
        final relevantWords =
            const {'eng', 'en'}.contains(language) && englishWords.isNotEmpty
            ? englishWords
            : persianWords;
        final count = relevantWords.isEmpty
            ? 0
            : (100 * relevantWords.where(text.contains).length) ~/
                  relevantWords.length;
        final archive = result.source?.toLowerCase() ?? '';
        final specialist =
            (gardenQuestion && archive.contains('garden')) ||
            (travelQuestion && archive.contains('voyage'));
        final title = result.title.split(' — ').first.toLowerCase().trim();
        final words = terms(text);
        final match = anchors.isEmpty || anchors.any(words.contains);
        final requestedTitle = ZimWikipedia.subjectQuery(question).toLowerCase().trim();
        candidates.add((
          source: result,
          coverage: count,
          field: specialist ? 1 : 0,
          subjectMatch: match,
          exactTitle: title == requestedTitle,
        ));
      }
      // A specialist receives a modest bonus only after genuine lexical
      // evidence exists; unrelated archive names never count as proof.
      // Mixed Persian/English coverage is measured against the source
      // language, so translated English excerpts are not penalized.
      candidates.sort((a, b) {
        if (a.exactTitle != b.exactTitle) return a.exactTitle ? -1 : 1;
        final aScore = a.coverage + (a.coverage > 0 && a.field == 1 ? 20 : 0);
        final bScore = b.coverage + (b.coverage > 0 && b.field == 1 ? 20 : 0);
        final relevance = bScore.compareTo(aScore);
        return relevance != 0 ? relevance : b.coverage.compareTo(a.coverage);
      });
      final combined = candidates
          .where((hit) => hit.coverage > 0 && hit.subjectMatch)
          .take(4)
          .map((hit) => hit.source)
          .toList();
      return (
        sources: combined,
        incomplete: incomplete,
        skipped: skipped,
        errors: errors,
      );
    } finally {
      db.close();
    }
  }
}
