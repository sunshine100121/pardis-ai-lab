import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ondevice_llm/data/network/web_search/search_models.dart';
import 'package:ondevice_llm/features/chat/domain/conversation_workspace.dart';
import 'package:ondevice_llm/features/chat/domain/project_evidence_scope.dart';
import 'package:ondevice_llm/features/knowledge/folder_library.dart';

import 'offline_folder_library_test.dart' show TestFolder;
import 'offline_pdf_native_test.dart' show PdfTestPaths;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const question = 'Walnut irrigation in winter';
  final garden = FolderLibrary.sourceId('Gardening.zim');
  final wiki = FolderLibrary.sourceId('Wikipedia.zim');
  final pdf = FolderLibrary.sourceId('Other.pdf');
  const projectName = 'باغبانی آزمایشی';

  SearchResult hit(String title, String url, String source) => SearchResult(
    title: title, url: url, snippet: 'Walnut irrigation in winter',
    source: source, rank: 1, pageText: 'Walnut irrigation in winter',
  );

  test('R10 Gardening-only project rejects Wikipedia, unapproved PDF, wrong memory collection', () {
    final project = ChatProject(
      'garden', projectName,
      sourceIds: [garden],
      collection: 'gardening',
    );
    final state = <String, dynamic>{'files': [
      {'name': 'Gardening.zim', 'uri': 'Gardening.zim', 'enabled': true},
      {'name': 'Wikipedia.zim', 'uri': 'Wikipedia.zim', 'enabled': true},
      {'name': 'Other.pdf', 'uri': 'Other.pdf', 'enabled': true},
    ]};
    final hits = [
      hit('Walnut care', 'zim://aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/Walnut?entry=2&source=$garden', 'Gardening.zim'),
      hit('Unrelated encyclopedia', 'zim://bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb/Walnut?entry=2&source=$wiki', 'Wikipedia.zim'),
      hit('Other PDF', 'pala-knowledge://$pdf?page=2', 'پوشه AI Knowledge'),
      hit('Approved private collection', 'knowledge://gardening/1', 'Knowledge · gardening'),
      hit('Unrelated memory', 'knowledge://personal/2', 'Knowledge · personal'),
      hit('Public result', 'https://example.org/walnut', 'Web'),
    ];
    final only = ProjectEvidenceScope.verify(
      project: project, candidates: hits, libraryState: state,
    );
    expect(only.sources.map((e) => e.title),
        ['Walnut care', 'Approved private collection']);
    expect(only.local, 2);
    expect(only.public, 0);
    expect(only.rejected, 4);
    final web = ProjectEvidenceScope.verify(
      project: project, candidates: hits, libraryState: state,
      allowPublicWeb: true,
    );
    expect(web.sources.last.title, 'Public result');
    expect(web.public, 1);
    expect(web.rejected, 3);
    expect(ProjectEvidenceScope.verify(
      project: project, candidates: hits,
      libraryState: {'files': []},
    ).sources.map((e) => e.title), ['Approved private collection']);
  });

  test('R10 old direct ZIM citation needs unique enabled approved archive', () {
    final project = ChatProject('garden', projectName, sourceIds: [garden]);
    final legacy = hit('Gardening article', 'zim://aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/Walnut', 'Gardening.zim');
    final files = <Map<String, Object>>[
      {'name': 'Gardening.zim', 'uri': 'Gardening.zim', 'enabled': true},
      {'name': 'Wikipedia.zim', 'uri': 'Wikipedia.zim', 'enabled': true},
    ];
    expect(ProjectEvidenceScope.verify(project: project,
      candidates: [legacy], libraryState: {'files': files},
    ).sources, hasLength(1));
    files.add({'name': 'Gardening.zim', 'uri': 'copy/Gardening.zim', 'enabled': true});
    expect(ProjectEvidenceScope.verify(project: project,
      candidates: [legacy], libraryState: {'files': files},
    ).sources, isEmpty);
  });

  test('R10 same-question project vs general PDF path: measured duration and read count', () async {
    SharedPreferences.setMockInitialValues({});
    final dir = await Directory.systemTemp.createTemp('pala-r10-speed-');
    final previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance = PdfTestPaths(dir.path);
    addTearDown(() async {
      PathProviderPlatform.instance = previous;
      await dir.delete(recursive: true);
    });
    final gardenDoc = pw.Document()
      ..addPage(pw.Page(build: (_) => pw.Text(
          'Walnut irrigation in winter needs careful planning.')));
    final unrelatedDoc = pw.Document()
      ..addPage(pw.Page(build: (_) => pw.Text(
          'Wikipedia text about walnut irrigation in winter.')));
    final folder = TestFolder()
      ..add('Gardening.pdf', Uint8List.fromList(await gardenDoc.save()))
      ..add('Wikipedia.pdf', Uint8List.fromList(await unrelatedDoc.save()));
    final library = FolderLibrary(access: folder);
    await library.refresh();
    Future<({int ms, int opens, List<String> titles})> search(
        Set<String>? authorized) async {
      final before = folder.opens;
      final clock = Stopwatch()..start();
      final report = await library.searchDetailed(
        question, sourceIds: authorized,
      );
      clock.stop();
      return (
        ms: clock.elapsedMilliseconds,
        opens: folder.opens - before,
        titles: report.sources.map((s) => s.title).toList(),
      );
    }
    final scoped = await search({FolderLibrary.sourceId('Gardening.pdf')});
    final general = await search(null);
    expect(scoped.opens, 1);
    expect(general.opens, 2);
    expect(scoped.titles, isNotEmpty);
    expect(scoped.titles.every((s) => s.contains('Gardening.pdf')), isTrue);
    expect(general.titles.any((s) => s.contains('Wikipedia.pdf')), isTrue);
    // Time is OBSERVED, not asserted to improve on a shared CI runner.
    // This prints only timing/counts, never any question or private document.
    // ignore: avoid_print
    print('R10 synthetic fixed-query project: ${scoped.ms}ms, ${scoped.opens} file read; '
        'general: ${general.ms}ms, ${general.opens} file reads.');
  });
}
