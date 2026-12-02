/// Exact scenario identifiers are document structure, not ordinary bag-of-words.
/// The scanner works on a verified, owner-selected local Markdown file only.
abstract final class ScenarioSection {
  static String _digits(String text) => String.fromCharCodes([
    for (final value in text.runes)
      if (value >= 0x6f0 && value <= 0x6f9)
        value - 0x6f0 + 0x30
      else if (value >= 0x660 && value <= 0x669)
        value - 0x660 + 0x30
      else
        value,
  ]);

  static final _request = RegExp(
    r'(^|[^a-zA-Z0-9])F([0-9]{2})(?![a-zA-Z0-9])',
    caseSensitive: false,
  );
  static final _heading = RegExp(
    r'^[ \t]*#{1,6}[ \t]+F([0-9]{2})[ \t]*(?:[—–:\-]|$)',
    multiLine: true,
    caseSensitive: false,
  );

  /// Multiple distinct IDs are ambiguous; never silently pick one.
  static String? requestedId(String question) {
    final ids = {
      for (final match in _request.allMatches(_digits(question)))
        'F${match[2]}',
    };
    return ids.length == 1 ? ids.single : null;
  }

  /// Read only a matching Markdown heading and its first instructions. A
  /// passing mention in B00, a link or another section is not a match.
  static String? passage(String document, String requestedId) {
    final headings = _heading.allMatches(_digits(document)).toList();
    for (var i = 0; i < headings.length; i++) {
      if ('F${headings[i][1]}' != requestedId) continue;
      final start = headings[i].start;
      final end = i + 1 < headings.length
          ? headings[i + 1].start
          : document.length;
      final block = document.substring(start, end).trim();
      if (block.isEmpty) return null;
      // Keep the title and the first actionable step within one model-sized
      // block. Never fabricate a step from adjacent sections.
      return block.length > 1500 ? block.substring(0, 1500).trim() : block;
    }
    return null;
  }
}
