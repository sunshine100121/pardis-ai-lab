import '../../data/network/web_search/search_models.dart';
import 'scenario_section.dart';

/// R04: a conservative decision made *after* a verified indexed retrieval.
///
/// It never expands a project's source permissions. A relevant ZIM excerpt
/// can avoid the older title-only lookup of every archive and PDF page scan.
/// Misses, explicit PDF/HA requests and unverified/irrelevant hits must keep
/// the existing read-only direct fallback.
abstract final class IndexFirstPolicy {
  static bool useIndexedOnly({
    required String question,
    required List<SearchResult> indexed,
    required bool scopeValid,
    required bool cancelled,
  }) {
    if (!scopeValid || cancelled || indexed.isEmpty) return false;
    final q = _normalize(question);
    if (_requiresDirect(q)) return false;
    final usable = indexed.where(
      (source) =>
          source.url.startsWith('zim://') &&
          (source.pageText?.trim().length ?? 0) >= 40 &&
          source.title.trim().isNotEmpty &&
          source.archiveId?.trim().isNotEmpty == true,
    );
    if (usable.isEmpty) return false;

    // If the user names an exact article, other topic matches (such as
    // telescope articles for "مریخ") are not enough to skip direct search.
    final title = _requestedArticleTitle(q);
    if (title != null) {
      return usable.any((s) {
        final candidate = _normalize(s.title.split(' — ').first);
        return candidate == title || candidate.startsWith('$title ');
      });
    }
    return true;
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll('\u200c', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static bool _requiresDirect(String q) =>
      ScenarioSection.requestedId(q) != null || RegExp(
    // Exact offline diagnostic IDs must reach their verified Markdown file,
    // even when an unrelated ZIM index returns a high-scored hit.
    // Never skip an explicitly requested PDF/document or historical/HA
    // evidence. The underlying existing HA allow-list remains authoritative.
    r'\.pdf\b|پی دی اف|پی‌دی‌اف|pdf\b|'
    r'از فایل|در فایل|در سند|صفحه\s+[0-9۰-۹]+|'
    r'home assistant|هوم اسیستنت|حسگر|سنسور|'
    r'آلودگی|الودگی|pm2\.?5|pm25|ذرات معلق|'
    r'مقدار واقعی|گزارش حسگر',
    caseSensitive: false,
  ).hasMatch(q);

  static String? _requestedArticleTitle(String question) {
    final quoted = RegExp(r'مقاله\s*[«"]([^»"]{2,100})[»"]')
        .firstMatch(question);
    if (quoted != null) return _normalize(quoted.group(1)!);
    final unquoted = RegExp(
      r'مقاله\s+(.{2,100}?)\s+(?:را|رو)\s+(?:پیدا|باز|بخوان|جست)',
    ).firstMatch(question);
    if (unquoted != null) return _normalize(unquoted.group(1)!);
    return null;
  }
}
