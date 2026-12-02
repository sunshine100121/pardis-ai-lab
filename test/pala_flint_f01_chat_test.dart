import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ondevice_llm/core/providers/shared_providers.dart';
import 'package:ondevice_llm/data/local/database/app_database.dart';
import 'package:ondevice_llm/features/chat/domain/conversation_workspace.dart';
import 'package:ondevice_llm/features/chat/presentation/providers/chat_provider.dart';
import 'package:ondevice_llm/features/knowledge/folder_library.dart';
import 'package:ondevice_llm/features/knowledge/offline_knowledge.dart';
import 'package:ondevice_llm/features/models/presentation/providers/model_manager_provider.dart';
import 'package:ondevice_llm/features/settings/presentation/providers/settings_provider.dart';
import 'package:ondevice_llm/data/network/web_search/duckduckgo_scraper.dart';
import 'package:ondevice_llm/data/network/web_search/wikipedia_client.dart';

import 'chat_test.dart' show TestEngine, TestModels, TestSearch, FakeWikipedia;
import 'offline_zim_chat_test.dart' show ProjectTestSettings;
import 'offline_folder_library_test.dart' show TestFolder;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('offline Flint F01 is supplied to a local model and never searches web', () async {
    SharedPreferences.setMockInitialValues({});
    final bytes = Uint8List.fromList(utf8.encode('''
# Offline Flint guide
## F14 — unrelated
آزمون ۱: مربوط به F14 است.
## F15 — unrelated
آزمون ۱: مربوط به F15 است.
## F01 — قطعی WAN
آزمون ۱: تبلت را به Main فلینت وصل کن، اینترنت موبایل و VPN را موقتاً خاموش کن و Wi-Fi را روشن نگه دار.
## F02 — other
آزمون ۱: مربوط به F02 است.
'''));
    final folder = TestFolder()..add('01_Rescue_FA.md', bytes);
    final library = FolderLibrary(access: folder);
    await library.refresh();
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final engine = TestEngine();
    final web = TestSearch();
    final wiki = FakeWikipedia();
    final container = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(db),
      llamaEngineProvider.overrideWithValue(engine),
      settingsProvider.overrideWith(ProjectTestSettings.new),
      modelManagerProvider.overrideWith(TestModels.new),
      offlineKnowledgeProvider.overrideWithValue(OfflineKnowledge(library)),
      duckDuckGoScraperProvider.overrideWithValue(web),
      wikipediaClientProvider.overrideWithValue(wiki),
    ]);
    try {
      final workspace = container.read(conversationWorkspaceProvider.notifier);
      await workspace.ready;
      await workspace.saveProject(
        name: 'پروژه آفلاین فلینت',
        sourceIds: [FolderLibrary.sourceId('01_Rescue_FA.md')],
      );
      final id = container.read(conversationWorkspaceProvider).projects.single.id;
      final chat = container.read(chatProvider.notifier);
      chat.newChat(projectId: id);
      expect(
        await chat.send('قطعی اینترنت را بررسی کن؛ طبق F01 اولین آزمایش چیست؟'),
        isTrue,
      );
      expect(web.calls, 0);
      expect(wiki.asked, isEmpty);
      expect(engine.receivedMessages, isNotNull,
          reason: 'Actual selected F01 text must survive to local Qwen input');
      final supplied = engine.receivedMessages!.last['content'].toString();
      expect(supplied, contains('تبلت را به Main فلینت وصل کن'));
      expect(supplied, isNot(contains('مربوط به F14')));
      expect(supplied, isNot(contains('مربوط به F15')));
      final answer = container.read(chatProvider).messages.last;
      final sources = (jsonDecode(answer.sourcesJson) as List).cast<Map>();
      expect(sources, hasLength(1));
      expect(Uri.parse(sources.single['url'] as String).queryParameters['section'], 'F01');
      expect(folder.bytes['01_Rescue_FA.md'], bytes);
    } finally {
      container.dispose();
      await db.close();
    }
  });
}
