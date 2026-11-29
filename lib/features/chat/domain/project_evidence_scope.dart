import '../../../data/network/web_search/search_models.dart';
import '../domain/conversation_workspace.dart';
import '../../knowledge/folder_library.dart';

/// R10: final fail-closed scope check before any project evidence is sent to
/// the local model. No user text, source URI, or private project title is
/// written into telemetry.
abstract final class ProjectEvidenceScope {
  static ({List<SearchResult> sources, int rejected, int local, int public})
      verify({
    required ChatProject project,
    required List<SearchResult> candidates,
    required Map<String, dynamic> libraryState,
    bool allowPublicWeb = false,
  }) {
    final enabled = <String, String>{};
    final uniqueNames = <String, Set<String>>{};
    for (final item in (libraryState['files'] is List
        ? libraryState['files'] as List
        : const [])) {
      if (item is! Map ||
          item['enabled'] != true ||
          item['name'] is! String ||
          item['uri'] is! String) continue;
      final id = FolderLibrary.sourceId(item['uri'] as String);
      final name = (item['name'] as String).toLowerCase();
      enabled[id] = name;
      uniqueNames.putIfAbsent(name, () => {}).add(id);
    }
    final selected = project.sourceIds.toSet().intersection(enabled.keys.toSet());
    final collections = <String>{
      if (project.collection.trim().isNotEmpty) project.collection.trim(),
      ...project.sharedCollections.where((s) => s.trim().isNotEmpty),
    };
    final accepted = <SearchResult>[];
    var local = 0, public = 0;
    for (final result in candidates) {
      if (result.sponsored) continue;
      final uri = Uri.tryParse(result.url);
      if (uri == null) continue;
      var allowed = false;
      if (uri.scheme == 'pala-knowledge') {
        allowed = selected.contains(uri.host) &&
            enabled[uri.host]!.endsWith('.pdf') ||
            selected.contains(uri.host) &&
            !enabled[uri.host]!.endsWith('.zim');
      } else if (uri.scheme == 'zim') {
        // Indexed hits carry their verified sourceId. Older direct ZIM reads
        // omit it: accept only a unique owner-enabled, selected archive name.
        final id = uri.queryParameters['source'];
        if (id != null) {
          allowed = selected.contains(id) && enabled[id]!.endsWith('.zim');
        } else {
          final name = (result.source ?? '').toLowerCase().trim();
          final matches = uniqueNames[name];
          allowed = name.endsWith('.zim') &&
              matches != null && matches.length == 1 &&
              selected.contains(matches.single);
        }
      } else if (uri.scheme == 'knowledge') {
        allowed = collections.any(
          (c) => result.source == 'Knowledge · $c',
        );
      } else if (uri.scheme == 'https' || uri.scheme == 'http') {
        allowed = allowPublicWeb && !uri.hasFragment &&
            (uri.scheme == 'https' || uri.scheme == 'http');
      }
      if (allowed) {
        accepted.add(result);
        if (uri.scheme == 'https' || uri.scheme == 'http') {
          public++;
        } else {
          local++;
        }
      }
    }
    return (
      sources: List.unmodifiable(accepted),
      rejected: candidates.length - accepted.length,
      local: local,
      public: public,
    );
  }
}
