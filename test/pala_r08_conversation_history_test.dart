import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ondevice_llm/data/local/database/app_database.dart';
import 'package:ondevice_llm/features/chat/domain/chat_history_recall.dart';
import 'package:ondevice_llm/features/chat/domain/conversation_workspace.dart';
import 'package:ondevice_llm/features/chat/domain/entities/chat_message.dart';
import 'package:ondevice_llm/features/chat/domain/local_chat_routing.dart';

void main() {
  final first = DateTime.utc(2026, 11, 29, 10);
  ChatMessage user(String id, String body, int minutes) => ChatMessage(
    id: id, role: ChatRole.user, content: body,
    timestamp: first.add(Duration(minutes: minutes)),
  );
  const question = 'عبارت آزمایشی که قبلاً گفتم چه بود؟';

  test('R08 explicit same-chat follow-up is model-only without documents', () {
    expect(ChatHistoryRecall.asksAboutThisChat(question), true);
    expect(LocalChatRouting.forQuestion(question), LocalChatRoute.modelOnly);
    expect(LocalChatRouting.forQuestion('چی قبلاً در همین چت گفتم؟'),
        LocalChatRoute.modelOnly);
    expect(LocalChatRouting.forQuestion(
      'فقط در فایل Dreame_X50_Pardis_Home_Assistant_Complete_FA_2026.pdf جستجو کن',
    ), LocalChatRoute.sourceAware);
    expect(LocalChatRouting.forQuestion('مریخ چیست؟'), LocalChatRoute.sourceAware);
  });

  test('R08 prior user phrase survives interrupted assistant; current question excluded', () {
    final records = [
      user('stored', 'برای آزمایش حافظه همین گفت‌وگو، عبارت «سرو آبی ۴۲» را به خاطر بسپار.', 0),
      ChatMessage(id: 'interrupted', role: ChatRole.assistant,
          content: 'Interrupted · the app closed before the answer finished',
          status: 'interrupted', timestamp: first.add(const Duration(minutes: 1))),
      user('current', question, 2),
    ];
    expect(ChatHistoryRecall.verbatimHint(question, records,
        currentUserMessageId: 'current'), 'سرو آبی ۴۲');
    expect(ChatHistoryRecall.verbatimHint(question, records.skip(1),
        currentUserMessageId: 'current'), isNull);
    expect(ChatHistoryRecall.verbatimHint(question, [user('current', question, 2)],
        currentUserMessageId: 'current'), isNull);
  });

  test('R08 persisted same-chat messages reread by ID; other chat not supplied', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    for (final id in ['same', 'different']) {
      await db.upsertChat(ChatsCompanion.insert(
        id: id, title: id, createdAt: first, updatedAt: first,
      ));
    }
    await db.insertMessage(MessagesCompanion.insert(
      id: 'u1', chatId: 'same', role: 'user',
      content: 'یادداشت من «سرو آبی ۴۲» است.',
      timestamp: first, sequence: 0,
    ));
    await db.insertMessage(MessagesCompanion.insert(
      id: 'other', chatId: 'different', role: 'user',
      content: 'عبارت «محرمانه چت دیگر» است.',
      timestamp: first, sequence: 0,
    ));
    await db.insertMessage(MessagesCompanion.insert(
      id: 'u2', chatId: 'same', role: 'user', content: question,
      timestamp: first.add(const Duration(minutes: 2)), sequence: 2,
    ));
    // This is the same persisted-read path used when reopening a chat.
    final reloaded = await db.getMessages('same');
    final scoped = reloaded.map((r) => ChatMessage(
      id: r.id, role: ChatRole.values.byName(r.role),
      content: r.content, timestamp: r.timestamp, status: r.status,
    )).toList();
    expect(scoped.map((m) => m.id), ['u1', 'u2']);
    expect(ChatHistoryRecall.verbatimHint(question, scoped,
        currentUserMessageId: 'u2'), 'سرو آبی ۴۲');
    expect(scoped.any((m) => m.content.contains('محرمانه')), false);
  });

  test('R08 project transfer boundary excludes old quoted messages', () {
    final records = [
      user('old', 'عبارت «پیش از انتقال» است.', 0),
      user('new', 'عبارت «پس از انتقال» است.', 2),
      user('current', question, 3),
    ];
    final workspace = ConversationWorkspace(
      memberships: const {'same': 'garden'},
      scopeStarts: {
        'same': first.add(const Duration(minutes: 1)).toIso8601String(),
      },
    );
    final permitted = records.where(
      (m) => workspace.mayUseInContext('same', m.timestamp),
    );
    expect(ChatHistoryRecall.verbatimHint(question, permitted,
        currentUserMessageId: 'current'), 'پس از انتقال');
    expect(ChatHistoryRecall.verbatimHint(question, records.take(1),
        currentUserMessageId: 'current'), 'پیش از انتقال');
  });

  test('R08 retained older version never becomes a user phrase hint', () {
    final older = ChatMessage(
      id: 'old', role: ChatRole.user, content: '«منسوخ»',
      timestamp: first, status: 'superseded:old:complete',
    );
    expect(ChatHistoryRecall.verbatimHint(
      question, [older, user('current', question, 1)],
      currentUserMessageId: 'current',
    ), isNull);
  });
}
