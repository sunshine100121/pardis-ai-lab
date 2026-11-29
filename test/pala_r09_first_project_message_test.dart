import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ondevice_llm/data/local/database/app_database.dart';
import 'package:ondevice_llm/core/providers/shared_providers.dart';
import 'package:ondevice_llm/features/chat/domain/conversation_workspace.dart';
import 'package:ondevice_llm/features/chat/presentation/providers/chat_provider.dart';
import 'package:ondevice_llm/features/models/presentation/providers/model_manager_provider.dart';
import 'package:ondevice_llm/features/settings/presentation/providers/settings_provider.dart';
import 'package:ondevice_llm/inference/engine/llama_engine.dart';

import 'chat_test.dart' show TestEngine, TestModels, TestSettings;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late ProviderContainer c;
  late TestEngine engine;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    engine = TestEngine();
    c = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(db),
      llamaEngineProvider.overrideWithValue(engine),
      settingsProvider.overrideWith(TestSettings.new),
      modelManagerProvider.overrideWith(TestModels.new),
    ]);
  });
  tearDown(() async {
    c.dispose();
    await db.close();
  });

  test('R09 first باغبانی آزمایشی question reaches Qwen without a transfer boundary', () async {
    final projects = c.read(conversationWorkspaceProvider.notifier);
    await projects.ready;
    await projects.saveProject(name: 'باغبانی آزمایشی');
    final id = c.read(conversationWorkspaceProvider).projects.single.id;
    final chat = c.read(chatProvider.notifier);
    chat.newChat(projectId: id);
    const question = 'از دانش خودت درباره باغبانی آزمایشی یک جمله بگو.';
    await chat.send(question);
    final current = c.read(chatProvider);
    expect(current.error, isNull);
    expect(current.chatId, isNotNull);
    expect(await db.getMessages(current.chatId!), isNotEmpty);
    final scope = c.read(conversationWorkspaceProvider);
    expect(scope.memberships[current.chatId], id);
    expect(scope.boundaryFor(current.chatId), isNull);
    final prompt = engine.receivedMessages?.toString() ?? '';
    expect(prompt, contains(question));
    expect(prompt, isNot(contains('No user query found in messages')));
    // Reopening keeps the same message eligible.
    await chat.openChat(current.chatId!);
    expect(c.read(chatProvider).messages.first.content, question);
    expect(c.read(conversationWorkspaceProvider)
        .mayUseInContext(current.chatId, c.read(chatProvider).messages.first.timestamp), isTrue);
  });

  test('R09 moving an existing chat retains rows but never supplies pre-transfer words', () async {
    final projects = c.read(conversationWorkspaceProvider.notifier);
    await projects.ready;
    await projects.saveProject(name: 'باغبانی آزمایشی');
    await projects.saveProject(name: 'خودرو');
    final gardenId = c.read(conversationWorkspaceProvider).projects.first.id;
    final carId = c.read(conversationWorkspaceProvider).projects.last.id;
    final chat = c.read(chatProvider.notifier);
    chat.newChat(projectId: gardenId);
    await chat.send('راز قبلی پروژه: عبارت محرمانه انتقال ۹۹');
    final id = c.read(chatProvider).chatId!;
    final firstMessage = c.read(chatProvider).messages.first;
    await projects.assign([id], carId);
    final moved = c.read(conversationWorkspaceProvider);
    expect(moved.boundaryFor(id), isNotNull);
    expect(moved.mayUseInContext(id, firstMessage.timestamp), isFalse);
    await chat.openChat(id);
    engine.receivedMessages = null;
    await chat.send('سلام');
    final prompt = engine.receivedMessages?.toString() ?? '';
    expect(prompt, contains('سلام'));
    expect(prompt, isNot(contains('عبارت محرمانه انتقال ۹۹')));
    expect((await db.getMessages(id)).first.content, contains('عبارت محرمانه انتقال ۹۹'));
    expect(c.read(conversationWorkspaceProvider).boundaryFor(id),
        moved.boundaryFor(id));
  });

  test('R09 fresh-enrollment cannot be misused to bypass a transfer boundary', () async {
    final projects = c.read(conversationWorkspaceProvider.notifier);
    await projects.ready;
    await projects.saveProject(name: 'باغبانی آزمایشی');
    await projects.saveProject(name: 'دیگر');
    final a = c.read(conversationWorkspaceProvider).projects.first.id;
    final b = c.read(conversationWorkspaceProvider).projects.last.id;
    await projects.enrollNewProjectChat('created', a);
    expect(c.read(conversationWorkspaceProvider).boundaryFor('created'), isNull);
    await expectLater(projects.enrollNewProjectChat('created', b), throwsStateError);
    await projects.assign(['created'], b);
    expect(c.read(conversationWorkspaceProvider).boundaryFor('created'), isNotNull);
    await expectLater(projects.enrollNewProjectChat('created', a), throwsStateError);
    expect(c.read(conversationWorkspaceProvider).memberships['created'], b);
  });
}
