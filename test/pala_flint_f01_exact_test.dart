import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ondevice_llm/features/knowledge/folder_library.dart';
import 'package:ondevice_llm/features/knowledge/scenario_section.dart';
import 'offline_folder_library_test.dart' show TestFolder;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('exact heading beats F14/F15 and survives the old 24-passage limit', () async {
    final intro = List.filled(1200, 'Ordinary help and networking context. ').join();
    final content = '''
# Offline rescue
$intro
## F14 — Wrong instruction
آزمون ۱: دستور مخصوص F14 است.
## F15 — Wrong instruction
آزمون ۱: دستور مخصوص F15 است.
## F01 — اینترنت قطع است
آزمون ۱: تبلت را به Main فلینت وصل کن. اینترنت موبایل و VPN را خاموش کن؛ Wi-Fi روشن بماند.
## F02 — Next
آزمون ۱: دستور مخصوص F02 است.
''';
    expect(FolderLibrary.passages(content), hasLength(24));
    expect(
      FolderLibrary.passages(content).any(
        (p) => (p['text'] as String).contains('آزمون ۱: تبلت را'),
      ),
      isFalse,
    );
    final bytes = Uint8List.fromList(utf8.encode(content));
    final folder = TestFolder()..add('01_Rescue_FA.md', bytes);
    final library = FolderLibrary(access: folder);
    await library.refresh();
    final selected = {FolderLibrary.sourceId('01_Rescue_FA.md')};
    final report = await library.searchDetailed(
      'اینترنت باغ قطع شده است؛ طبق F01 اولین آزمایش چیست؟',
      sourceIds: selected,
    );
    expect(report.sources, hasLength(1));
    expect(report.sources.single.url, endsWith('?section=F01'));
    expect(report.sources.single.pageText, contains('تبلت را به Main'));
    expect(report.sources.single.pageText, isNot(contains('مخصوص F14')));
    expect(report.sources.single.pageText, isNot(contains('مخصوص F15')));
    expect(report.checks.any((c) => c['code'] == 'scenario_found'), isTrue);
    expect(folder.bytes['01_Rescue_FA.md'], bytes);
  });

  test('explicit file scope and Persian digits cannot cross to unrelated source', () async {
    final good = Uint8List.fromList(utf8.encode(
      '## F01 — قطعی WAN\nآزمون ۱: فقط پنل محلی فلینت را بررسی کن.\n'
      '## F14 — Misc\nآزمون ۱: دستور F14',
    ));
    final bad = Uint8List.fromList(utf8.encode(
      '## F01 — misleading\nآزمون ۱: دستگاه را ریست کن!',
    ));
    final folder = TestFolder()
      ..add('01_Rescue_FA.md', good)
      ..add('other.md', bad);
    final library = FolderLibrary(access: folder);
    await library.refresh();
    final scoped = {FolderLibrary.sourceId('01_Rescue_FA.md')};
    final before = folder.opens;
    final result = await library.searchDetailed(
      'در فایل 01_Rescue_FA.md، بند F۰۱ را پیدا کن',
      sourceIds: scoped,
    );
    expect(result.sources, hasLength(1));
    expect(result.sources.single.pageText, contains('پنل محلی'));
    expect(result.sources.single.pageText, isNot(contains('ریست کن')));
    expect(folder.opens, before + 1);
    expect(ScenarioSection.requestedId('F٠١'), 'F01');
    expect(ScenarioSection.requestedId('F01 و F14'), isNull);
    expect(ScenarioSection.requestedId('F012'), isNull);
    expect(ScenarioSection.requestedId('BF01'), isNull);

    await library.setEnabled('01_Rescue_FA.md', false);
    final disabled = await library.searchDetailed('F01', sourceIds: scoped);
    expect(disabled.sources, isEmpty);
  });

  test('a passing mention of F01 is not a real F01 heading', () {
    final doc = '''
## B00 — Status
سند به F01 اشاره می‌کند ولی دستور اصلی اینجا نیست.
## F14 — Other
این فقط راهنمای F14 است.
''';
    expect(ScenarioSection.passage(doc, 'F01'), isNull);
    expect(ScenarioSection.passage(doc, 'F14'), contains('راهنمای F14'));
  });
}
