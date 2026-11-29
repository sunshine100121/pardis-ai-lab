import 'dart:io';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'package:ondevice_llm/data/storage/model_storage.dart';
import 'package:ondevice_llm/features/voice/voice_models.dart';
import 'package:ondevice_llm/features/voice/vosk_official_download.dart';
import 'offline_pdf_native_test.dart' show PdfTestPaths;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('R16 official pinned Vosk ZIP gets a regular model storage path; arbitrary ZIP does not', () async {
    final temp = await Directory.systemTemp.createTemp('r16-vosk-');
    final prev = PathProviderPlatform.instance;
    PathProviderPlatform.instance = PdfTestPaths(temp.path);
    addTearDown(() async {
      PathProviderPlatform.instance = prev;
      await temp.delete(recursive: true);
    });
    final official = await VoskOfficialDownload.resolve('vosk-model-small-fa-0.42.zip');
    expect(official.path, contains('vosk-model-small-fa-0.42.zip'));
    await expectLater(ModelStorage.modelFile('../evil.zip'), throwsFormatException);
    await expectLater(VoskOfficialDownload.resolve('arbitrary.zip'), throwsFormatException);
    await expectLater(ModelStorage.modelFile('vosk-model-small-fa-0.42.zip'), throwsFormatException);
    await expectLater(VoskOfficialDownload.resolve('vosk-model-small-fa-0.42.zip/../evil'),
        throwsFormatException);
    expect(VoiceModels.voskPersian.files.single.fileName, 'vosk-model-small-fa-0.42.zip');
  });

  test('R16 downloaded Vosk ZIP and .part use ZIP hash rather than GGUF magic', () async {
    final temp = await Directory.systemTemp.createTemp('r16-vosk-hash-');
    addTearDown(() async => temp.delete(recursive: true));
    final payload = ZipEncoder().encode(Archive()
      ..addFile(ArchiveFile.string('vosk-model-small-fa-0.42/am/final.mdl', 'model'))
      ..addFile(ArchiveFile.string('vosk-model-small-fa-0.42/conf/model.conf', 'conf'))
      ..addFile(ArchiveFile.string('vosk-model-small-fa-0.42/graph/HCLG.fst', 'graph')));
    final full = File('${temp.path}/vosk-model-small-fa-0.42.zip');
    final part = File('${temp.path}/vosk-model-small-fa-0.42.zip.part');
    await full.writeAsBytes(payload);
    await part.writeAsBytes(payload);
    final expected = sha256.convert(payload).toString();
    expect(await VoskOfficialDownload.validateAndHash(full.path), expected);
    expect(await VoskOfficialDownload.validateAndHash(part.path), expected);
    final fake = File('${temp.path}/pretend.gguf');
    await fake.writeAsBytes(payload);
    await expectLater(ModelStorage.validateAndHash(fake.path), throwsFormatException);
  });
}
