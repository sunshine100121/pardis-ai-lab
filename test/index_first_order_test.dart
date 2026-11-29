import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ondevice_llm/features/knowledge/folder_library.dart';
import 'package:ondevice_llm/features/knowledge/index_first_policy.dart';
import 'package:ondevice_llm/features/settings/domain/entities/inference_settings.dart';
import 'package:ondevice_llm/features/zim/zim_index_service.dart';
import 'package:ondevice_llm/features/zim/zim_index_storage.dart';
import 'package:ondevice_llm/features/zim/zim_indexed_project_search.dart';

import 'offline_zim_reliability_test.dart' show FixtureFolder;
import 'support/persian_zim_fixture.dart';
import 'zim_query_translation_test.dart' show FakeLocalQueryEngine;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'R04 indexed evidence is read first, and avoids a second ZIM title scan',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'pala-r04-index-first-',
      );
      addTearDown(() => dir.delete(recursive: true));
      final folder = FixtureFolder({
        'garden.zim': persianZim(
          englishGarden: true,
          duplicateGardenTitle: true,
          archive: 'Gardening fixture',
        ),
        'medical.zim': persianZim(
          englishGarden: true,
          archive: 'Private medical fixture',
        ),
      });
      final opened = <String>[];
      folder.overrideOpen = (uri) async {
        opened.add(uri);
        return folder.files[uri]!.fresh();
      };
      final library = FolderLibrary(access: folder);
      await library.refresh();
      final storage = ZimIndexStorage(
        directory: dir,
        maxDatabaseBytes: 2 * 1024 * 1024,
        reserveBytes: 1,
        availableBytes: () async => 16 * 1024 * 1024,
      );
      await ZimIndexService(
        library,
        storage,
      ).run(uri: 'garden.zim', allowed: () => true);
      // The medical archive is intentionally NOT indexed and NOT authorized.
      opened.clear();

      const question = 'آبیاری درخت گردو چگونه است؟';
      final id = FolderLibrary.sourceId('garden.zim');
      final found = await ZimIndexedProjectSearch(library, storage).search(
        question: question,
        sourceIds: {id},
        allowed: (source) => source == id,
        cancelled: () => false,
        engine: FakeLocalQueryEngine(['walnut tree watering irrigation']),
        settings: const InferenceSettings(),
        fallbackTemplate: '',
      );
      expect(found.sources, isNotEmpty);
      expect(found.sources.single.pageText, contains('walnut'));
      expect(opened, ['garden.zim']); // validation-only indexed read

      final useIndex = IndexFirstPolicy.useIndexedOnly(
        question: question,
        indexed: found.sources,
        scopeValid: true,
        cancelled: false,
      );
      expect(useIndex, isTrue);
      if (!useIndex) {
        await library.searchDetailed(question, sourceIds: {id});
      }
      // No title-only lookup after index validation.
      expect(opened, ['garden.zim']);
      expect(opened, isNot(contains('medical.zim')));

      // Missing index hit: retain safe, scoped fallback, without broadening
      // access to the private/unselected archive.
      final fallback = IndexFirstPolicy.useIndexedOnly(
        question: 'مقاله «مریخ» را پیدا کن',
        indexed: const [],
        scopeValid: true,
        cancelled: false,
      );
      expect(fallback, isFalse);
      if (!fallback) {
        await library.searchDetailed(
          'مقاله «مریخ» را پیدا کن',
          sourceIds: {id},
        );
      }
      expect(opened.where((uri) => uri == 'garden.zim').length, greaterThan(1));
      expect(opened, isNot(contains('medical.zim')));
    },
  );
}
