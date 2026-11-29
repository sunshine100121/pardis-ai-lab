import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ondevice_llm/features/knowledge/folder_library.dart';
import 'package:ondevice_llm/features/zim/zim_library_reader.dart';
import 'package:ondevice_llm/features/zim/zim_library_reader_page.dart';
import 'package:ondevice_llm/features/zim/zim_bookshelf_page.dart';

import 'offline_zim_reliability_test.dart' show FixtureFolder;
import 'support/persian_zim_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('R14 same verified offline ZIM supports titles, prefix, article, media, and local links', () async {
    final fixture = persianZim(illustrated: true, linkedArticles: true);
    final handles = <SparseZimSource>[];
    final reader = ZimLibraryReader('garden.zim', openSource: (_) async {
      final handle = fixture.fresh();
      handles.add(handle);
      return handle;
    });
    final first = await reader.titles(count: 2);
    expect(first.entries, isNotEmpty);
    expect(first.next, greaterThan(0));
    final filtered = await reader.searchTitles('به');
    expect(filtered.any((e) => e.title == 'بهبهان'), true);
    final page = await reader.openTitle('بهبهان');
    expect(page, isNotNull);
    expect(page!.html, contains('مقاله سیاره'));
    expect(page.images, isNotEmpty);
    expect(page.links.any((link) => link.href == 'Mars'), true);
    final linked = await reader.follow(page.entry, 'Mars');
    expect(linked, isNotNull);
    expect(linked!.entry.title, 'بهرام (سیاره)');
    expect(linked.html, contains('مریخ'));
    for (final bad in ['https://example.com/', '//example.com/x',
      'javascript:alert(1)', 'file:///data/private', 'content://secret']) {
      expect(await reader.follow(page.entry, bad), isNull, reason: bad);
    }
    await reader.close();
    expect(handles, hasLength(1));
    expect(handles.single.closed, true);
    await expectLater(reader.openTitle('بهبهان'), throwsStateError);
  });

  test('R14 source-scoped bookmarks and resume survive new reader, not other archive identities', () async {
    const uri = 'garden.zim';
    const id = '01000000000000000000000000000000';
    await ZimReaderProgress.save(uri, id,
        bookmarks: ['بهبهان', 'بهرام (سیاره)'], last: 'بهبهان');
    final saved = await ZimReaderProgress.read(uri, id);
    expect(saved.bookmarks, contains('بهبهان'));
    expect(saved.last, 'بهبهان');
    expect((await ZimReaderProgress.read('other.zim', id)).bookmarks, isEmpty);
    expect((await ZimReaderProgress.read(uri,
      '02000000000000000000000000000000')).last, isNull);
    await ZimReaderProgress.save(uri, id,
        bookmarks: ['بهرام (سیاره)'], last: 'بهرام (سیاره)');
    expect((await ZimReaderProgress.read(uri, id)).bookmarks,
        isNot(contains('بهبهان')));
  });

  testWidgets('R14 bookshelf lists enabled verified ZIMs and opens reader', (tester) async {
    final access = FixtureFolder({
      'garden.zim': persianZim(englishGarden: true),
      'disabled.zim': persianZim(),
    });
    final library = FolderLibrary(access: access);
    await library.refresh();
    await library.setEnabled('disabled.zim', false);
    await tester.pumpWidget(ProviderScope(
      overrides: [folderLibraryProvider.overrideWithValue(library)],
      child: const MaterialApp(home: ZimBookshelfPage()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('garden.zim'), findsOneWidget);
    expect(find.text('disabled.zim'), findsNothing);
    await tester.tap(find.text('garden.zim'));
    await tester.pumpAndSettle();
    expect(find.text('جست‌وجوی عنوان مقاله'), findsOneWidget);
  });

  testWidgets('R14 user can read, follow local link, go back, bookmark, resume without Qwen', (tester) async {
    final fixture = persianZim(illustrated: true, linkedArticles: true);
    final access = FixtureFolder({'garden.zim': fixture});
    final library = FolderLibrary(access: access);
    await library.refresh();
    await tester.pumpWidget(ProviderScope(
      overrides: [folderLibraryProvider.overrideWithValue(library)],
      child: const MaterialApp(home: ZimLibraryReaderPage(
        sourceUri: 'garden.zim',
        sourceName: 'garden.zim',
      )),
    ));
    await tester.pumpAndSettle();
    expect(find.text('جست‌وجوی عنوان مقاله'), findsOneWidget);
    expect(find.text('بهبهان'), findsWidgets);
    await tester.tap(find.text('بهبهان').first);
    await tester.pumpAndSettle();
    expect(find.text('پیوندهای داخل دانشنامه'), findsOneWidget);
    expect(find.byType(Image), findsWidgets);
    await tester.ensureVisible(find.text('مقاله سیاره'));
    await tester.tap(find.text('مقاله سیاره'));
    await tester.pumpAndSettle();
    expect(find.text('بهرام (سیاره)'), findsWidgets);
    await tester.tap(find.byTooltip('نشانک'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('بازگشت'));
    await tester.pumpAndSettle();
    expect(find.text('بهبهان'), findsWidgets);
    await tester.tap(find.byTooltip('بازگشت'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ادامه مطالعه:'), findsOneWidget);
    expect(find.text('بهرام (سیاره)'), findsWidgets);
    expect(access.opened.every((source) => !(source as SparseZimSource).closed), true);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pumpAndSettle();
    expect(access.opened.every((source) => (source as SparseZimSource).closed), true);
  });
}
