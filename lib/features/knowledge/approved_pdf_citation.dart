import '../zim/zim_source.dart';
import 'folder_library.dart';

/// Authorized PDF page access. Does not duplicate a PDF or persist any bytes.
/// Returned handles are caller-owned and must always be closed.
extension ApprovedPdfCitation on FolderLibrary {
  Future<({ZimSource source, int size, int modified, String title})?>
      openCitedPdfPage(
    String citationUrl, {
    bool Function(String uri)? allowSource,
  }) async {
    final parsed = Uri.tryParse(citationUrl);
    if (parsed == null ||
        parsed.scheme != 'pala-knowledge' ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(parsed.host) ||
        parsed.path.isNotEmpty ||
        parsed.hasFragment ||
        parsed.queryParametersAll.length != 1 ||
        parsed.queryParametersAll['page']?.length != 1) {
      return null;
    }
    final page = int.tryParse(parsed.queryParameters['page'] ?? '');
    if (page == null || page < 1) return null;
    final saved = await state();
    final live = await access.list();
    final approved = (saved['files'] as List).whereType<Map>().where(
      (row) =>
          row['uri'] is String &&
          row['name'] is String &&
          (row['name'] as String).toLowerCase().endsWith('.pdf') &&
          FolderLibrary.sourceId(row['uri'] as String) == parsed.host &&
          row['enabled'] == true &&
          allowSource?.call(row['uri'] as String) != false,
    ).toList();
    if (approved.length != 1) return null;
    final row = approved.single;
    final uri = row['uri'] as String;
    final matches = live.files.where(
      (f) =>
          f.uri == uri &&
          f.name == row['name'] &&
          f.size == row['size'] &&
          f.modified == row['modified'] &&
          f.size > 0,
    ).toList();
    if (matches.length != 1) return null;
    ZimSource? handle;
    try {
      handle = await access.open(uri);
      if (await handle.length() != matches.single.size ||
          allowSource?.call(uri) == false) {
        return null;
      }
      final latest = await state();
      final checked = await access.list();
      if (!(latest['files'] as List).whereType<Map>().any(
            (item) =>
                item['uri'] == uri &&
                item['enabled'] == true &&
                item['name'] == row['name'] &&
                item['size'] == row['size'] &&
                item['modified'] == row['modified'],
          ) ||
          !checked.files.any(
            (f) =>
                f.uri == uri &&
                f.name == row['name'] &&
                f.size == row['size'] &&
                f.modified == row['modified'],
          ) ||
          allowSource?.call(uri) == false) {
        return null;
      }
      final accepted = handle;
      handle = null;
      return (
        source: accepted!,
        size: matches.single.size,
        modified: matches.single.modified,
        title: matches.single.name,
      );
    } catch (_) {
      return null;
    } finally {
      await handle?.close();
    }
  }
}
