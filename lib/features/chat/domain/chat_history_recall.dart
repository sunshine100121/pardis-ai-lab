import 'entities/chat_message.dart';

/// R08: only same-conversation, still-live user turns may answer a question
/// about an earlier utterance. This is NOT persistent cross-chat memory.
abstract final class ChatHistoryRecall {
  static final _ask = RegExp(
    r'(?:عبارت|جمله|کلمه|رمز آزمایشی|متن|چه چیزی|چی|چی بود)'
    r'.{0,95}(?:قبلاً|قبلا|پیشتر|پیش از این|اول|قبل|گفتم|گفته بودم|نوشتم|یادت|به خاطر)'
    r'|(?:قبلاً|قبلا|پیشتر|قبل|گفتم|نوشتم|یادت|به خاطر)'
    r'.{0,95}(?:عبارت|جمله|کلمه|چی بود|چه بود|چی گفتم|چه گفتم)'
    r'|what (?:did i|have i) (?:say|write|tell you)'
    r'|(?:remember|recall) (?:what i|the phrase i)',
    caseSensitive: false,
    unicode: true,
  );

  static bool asksAboutThisChat(String input) {
    final q = input.toLowerCase().replaceAll('ي', 'ی')
        .replaceAll('ك', 'ک').replaceAll('\u200c', ' ').trim();
    if (q.isEmpty || q.length > 500) return false;
    return _ask.hasMatch(q);
  }

  /// A short verbatim hint can survive a user-approved summary and keep a
  /// stored user turn visible to Qwen even when its assistant was interrupted.
  /// Rows must already be limited to the current chat and project boundary.
  static String? verbatimHint(
    String question,
    Iterable<ChatMessage> scopedLiveMessages, {
    required String currentUserMessageId,
  }) {
    if (!asksAboutThisChat(question)) return null;
    final earlier = scopedLiveMessages.where((m) =>
        m.role == ChatRole.user &&
        m.id != currentUserMessageId &&
        !m.isSuperseded &&
        !m.isAlternative).toList();
    for (final m in earlier.reversed) {
      if (m.content.length > 1600) continue;
      // Only an actual quotation in a previous USER message is evidence.
      final quotes = RegExp(r'«([^»]{1,100})»|“([^”]{1,100})”')
          .allMatches(m.content).toList();
      for (final match in quotes.reversed) {
        final value = (match.group(1) ?? match.group(2) ?? '').trim();
        if (value.isNotEmpty &&
            !RegExp(r'[\r\n]').hasMatch(value) &&
            !value.contains('<')) {
          return value;
        }
      }
    }
    return null;
  }
}
