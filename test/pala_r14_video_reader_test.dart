import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ondevice_llm/features/knowledge/folder_library.dart';
import 'package:ondevice_llm/features/zim/zim_library_reader.dart';
import 'package:ondevice_llm/features/zim/zim_library_reader_page.dart';

import 'offline_pdf_native_test.dart' show PdfTestPaths;
import 'offline_zim_reliability_test.dart' show FixtureFolder;
import 'support/persian_zim_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('R14/R15 real embedded ZIM movie verified, bounded copy and Persian VTT', () async {
    final folder = await Directory.systemTemp.createTemp('pala-zim-video-');
    final previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance = PdfTestPaths(folder.path);
    addTearDown(() async {
      PathProviderPlatform.instance = previous;
      await folder.delete(recursive: true);
    });
    final fixture = persianZim(embeddedMovie: true);
    final reader = ZimLibraryReader('garden.zim',
        openSource: (_) async => fixture.fresh());
    addTearDown(reader.close);
    final article = await reader.openTitle('بهبهان');
    expect(article, isNotNull);
    expect(article!.referencedVideoCount, 1);
    expect(article.videos, hasLength(1));
    expect(article.videos.single.reference, '/I/demo.mp4');
    expect(article.videos.single.subtitleLanguage, 'fa');
    expect(article.videos.any((v) => v.reference.contains('example.org')), false);
    final movie = await reader.openVideo(article, article.videos.single);
    expect(movie, isNotNull);
    expect(await movie!.file.exists(), true);
    expect(await movie.file.readAsBytes(), [
      0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70, 0x69, 0x73, 0x6f, 0x6d,
      0, 0, 2, 0, 0x69, 0x73, 0x6f, 0x6d, 0x6d, 0x70, 0x34, 0x32,
    ]);
    expect(movie.cues, hasLength(1));
    expect(movie.cues.single.text, 'سلام');
    expect(movie.subtitleLanguage, 'fa');
    await movie.file.delete();
    expect(await movie.file.exists(), false);
    // These synthetic container bytes are NOT an Android-decodable movie:
    // decoding / performance can only be certified on real tablet in R19.
  });

  test('R14/R15 no archived video and invalid/remote references are not playable', () async {
    final plain = ZimLibraryReader('plain.zim',
        openSource: (_) async => persianZim().fresh());
    addTearDown(plain.close);
    final article = await plain.openTitle('بهبهان');
    expect(article!.videos, isEmpty);
    expect(article.referencedVideoCount, 0);

    final fixture = persianZim(embeddedMovie: true);
    final reader = ZimLibraryReader('garden.zim',
        openSource: (_) async => fixture.fresh());
    addTearDown(reader.close);
    final real = await reader.openTitle('بهبهان');
    expect(real, isNotNull);
    final invalid = [
      'https://example.org/fake.mp4',
      '//example.org/fake.mp4',
      'file:///tmp/fake.mp4',
      'javascript:alert(1)',
    ];
    for (final path in invalid) {
      final archive = await reader.archive;
      expect(await archive.hasLocalVideo(real!.entry, path), false);
    }
  });

  testWidgets('R14 professional reader exposes verified offline movies and reading controls',
      (tester) async {
    final access = FixtureFolder({
      'movie.zim': persianZim(embeddedMovie: true, richSections: true),
    });
    final library = FolderLibrary(access: access);
    await library.refresh();
    await tester.pumpWidget(ProviderScope(
      overrides: [folderLibraryProvider.overrideWithValue(library)],
      child: const MaterialApp(home: ZimLibraryReaderPage(
        sourceUri: 'movie.zim',
        sourceName: 'movie.zim',
      )),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بهبهان').first);
    await tester.pumpAndSettle();
    expect(find.text('فیلم‌های داخل این دانشنامه'), findsOneWidget);
    expect(find.byKey(const ValueKey('local-movie-/I/demo.mp4')),
        findsOneWidget);
    expect(find.byTooltip('اندازه نوشته'), findsOneWidget);
    expect(find.byTooltip('پنهان‌کردن تصاویر'), findsOneWidget);
    await tester.tap(find.byTooltip('اندازه نوشته'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نوشته بزرگ'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-contents')), findsOneWidget);
    await tester.tap(find.byTooltip('جست‌وجو در مقاله'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('reader-find-in-article')), 'آب');
    await tester.pumpAndSettle();
    expect(find.textContaining('بخش دارای این عبارت'), findsOneWidget);
    // Deliberately do not launch native Android player with a synthetic
    // MP4 header: that is not evidence that video decoding works.
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pumpAndSettle();
  });
}
