import 'dart:typed_data';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'package:ondevice_llm/features/knowledge/folder_library.dart';
import 'package:ondevice_llm/features/zim/zim_multilingual_source_route.dart';

import 'offline_folder_library_test.dart' show TestFolder;
import 'offline_pdf_native_test.dart' show PdfTestPaths;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('R07 excerpt contains evidence late on an indexed page, not unrelated introduction', () {
    final page = '${List.filled(2200, 'x').join()} بازگشت دریمی به شارژ در این بخش ثبت شده است.';
    final excerpt = FolderLibrary.pdfEvidenceExcerpt(page, 'بازگشت دریمی شارژ');
    expect(excerpt, contains('بازگشت دریمی به شارژ'));
    expect(excerpt.length, lessThanOrEqualTo(1500));
    expect(excerpt, isNot(equals(page.substring(0, 1500))));
  });

  test('R07 exact Dreame PDF returns real numbered page, no other PDF read', () async {
    SharedPreferences.setMockInitialValues({});
    final directory = await Directory.systemTemp.createTemp('pala-r07-pdf-');
    final oldPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = PdfTestPaths(directory.path);
    addTearDown(() async {
      PathProviderPlatform.instance = oldPaths;
      await directory.delete(recursive: true);
    });
    final named = 'Dreame_X50_Pardis_Home_Assistant_Complete_FA_2026.pdf';
    final doc = pw.Document()
      ..addPage(pw.Page(build: (_) => pw.Text('Unrelated introduction chapter.')))
      ..addPage(pw.Page(build: (_) => pw.Text(
          'Dreame return to charging station: بازگشت دریمی به شارژ.')));
    final unrelated = pw.Document()
      ..addPage(pw.Page(build: (_) => pw.Text('Other document says Dreame.')));
    final folder = TestFolder()
      ..add(named, Uint8List.fromList(await doc.save()))
      ..add('Other_Manual.pdf', Uint8List.fromList(await unrelated.save()));
    final library = FolderLibrary(access: folder);
    await library.refresh();
    final route = ZimMultilingualSourceRoute.choose(
      'فقط از فایل $named درباره بازگشت دریمی به شارژ پاسخ بده. '
      'از دانشنامه استفاده نکن.',
      await library.state(),
    );
    expect(route.exclusive, isTrue);
    expect(route.sourceIds, {FolderLibrary.sourceId(named)});
    final before = folder.opens;
    final report = await library.searchDetailed(
      route.pdfQuery!, sourceIds: route.sourceIds,
    );
    expect(report.sources, isNotEmpty);
    expect(report.sources.first.title, contains('صفحه 2'));
    expect(report.sources.first.pageText, contains('بازگشت دریمی به شارژ'));
    expect(report.sources.first.url,
        'pala-knowledge://${FolderLibrary.sourceId(named)}?page=2');
    expect(folder.opens - before, 1);
    expect(folder.bytes[named], isNotEmpty);
  });

  test('R07 image-only PDF cannot generate a false page citation', () async {
    SharedPreferences.setMockInitialValues({});
    final directory = await Directory.systemTemp.createTemp('pala-r07-image-');
    final oldPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = PdfTestPaths(directory.path);
    addTearDown(() async {
      PathProviderPlatform.instance = oldPaths;
      await directory.delete(recursive: true);
    });
    final doc = pw.Document()
      ..addPage(pw.Page(build: (_) => pw.Container(width: 40, height: 40)));
    final folder = TestFolder()
      ..add('Picture_Only.pdf', Uint8List.fromList(await doc.save()));
    final library = FolderLibrary(access: folder);
    await library.refresh();
    final result = await library.searchDetailed(
      'Dreame return charging',
      sourceIds: {FolderLibrary.sourceId('Picture_Only.pdf')},
    );
    expect(result.sources, isEmpty);
    expect(result.checks.single['code'], 'pdf_no_text');
  });
}
