import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ondevice_llm/features/voice/voice_choice_storage.dart';
import 'package:ondevice_llm/features/voice/voice_engine_selection.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('separate custom STT/TTS selections survive persistence', () async {
    SharedPreferences.setMockInitialValues({});
    await VoiceChoiceStorage.choose(
      VoiceSelectionKind.stt,
      'stt:vosk:persian-large',
    );
    await VoiceChoiceStorage.choose(
      VoiceSelectionKind.tts,
      'tts:piper:fa_ir-custom',
    );
    expect(
      await VoiceChoiceStorage.current(VoiceSelectionKind.stt),
      'stt:vosk:persian-large',
    );
    expect(
      await VoiceChoiceStorage.current(VoiceSelectionKind.tts),
      'tts:piper:fa_ir-custom',
    );
    await expectLater(
      VoiceChoiceStorage.choose(
        VoiceSelectionKind.tts,
        'stt:vosk:persian-large',
      ),
      throwsFormatException,
    );
    await VoiceChoiceStorage.clear(VoiceSelectionKind.stt);
    expect(await VoiceChoiceStorage.current(VoiceSelectionKind.stt), isNull);
    expect(
      await VoiceChoiceStorage.current(VoiceSelectionKind.tts),
      'tts:piper:fa_ir-custom',
    );
  });

  test('model identities are separate for STT and TTS', () {
    final stt = VoiceEngineSelection.parse('stt:vosk:persian-large');
    final tts = VoiceEngineSelection.parse('tts:piper:fa_ir-custom');
    expect(stt?.kind, VoiceSelectionKind.stt);
    expect(stt?.adapter, 'vosk');
    expect(stt?.id, 'stt:vosk:persian-large');
    expect(tts?.kind, VoiceSelectionKind.tts);
    expect(tts?.model, 'fa_ir-custom');
    expect(tts?.id, 'tts:piper:fa_ir-custom');
  });

  test('R16 accepts a digit-leading SHA-derived Vosk id and preserves choices', () async {
    const id = 'stt:vosk:3a85d02fce4b70a1';
    final parsed = VoiceEngineSelection.parse(id);
    expect(parsed?.kind, VoiceSelectionKind.stt);
    expect(parsed?.model, '3a85d02fce4b70a1');
    SharedPreferences.setMockInitialValues({
      VoiceChoiceStorage.sttKey: id,
      VoiceChoiceStorage.ttsKey: 'tts:piper:fa_ir-custom',
    });
    expect(await VoiceChoiceStorage.current(VoiceSelectionKind.stt), id);
    expect(await VoiceChoiceStorage.current(VoiceSelectionKind.tts),
        'tts:piper:fa_ir-custom');
    await VoiceChoiceStorage.choose(VoiceSelectionKind.stt, id);
    expect(await VoiceChoiceStorage.current(VoiceSelectionKind.stt), id);
  });

  test('invalid and unsafe model identities are not accepted', () {
    for (final candidate in [
      'stt:vosk:../private',
      'tts:piper:../private',
      'stt:vosk:my model',
      'stt:vosk:my/model',
      'https://example.net/file',
      'tts:piper:',
      'stt:vosk:\\..\\file',
    ]) {
      expect(VoiceEngineSelection.parse(candidate), isNull);
    }
  });
}
