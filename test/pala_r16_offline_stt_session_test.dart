import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ondevice_llm/features/voice/offline_dictation.dart';
import 'package:ondevice_llm/features/voice/persian_stt_policy.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('R16 local Vosk session emits interim and one final Persian result', () async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    int? token;
    String? model;
    String? engine;
    messenger.setMockMethodCallHandler(OfflineDictation.channel, (call) async {
      if (call.method == 'listen') {
        final data = Map<dynamic, dynamic>.from(call.arguments as Map);
        token = data['session'] as int;
        model = data['modelPath'] as String?;
        engine = data['engine'] as String?;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(OfflineDictation.channel, null));
    final dictation = OfflineDictation();
    addTearDown(dictation.dispose);
    final interim = <String>[];
    final finalTexts = <String>[];
    await dictation.listen(
      engine: 'vosk-fa',
      modelPath: '/app-private/models/pala-vosk-3a85d02fce4b70a1',
      localeId: 'fa-IR',
      onResult: (text, isFinal) {
        if (isFinal) {
          final result = PersianSttPolicy.finalPrompt(text);
          if (result != null) finalTexts.add(result);
        } else {
          interim.add(text);
        }
      },
      onError: (_) => fail('No error expected'),
    );
    expect(engine, 'vosk-fa');
    expect(model, contains('pala-vosk-'));
    expect(token, isNotNull);
    Future<void> nativeEvent(String text, bool isFinal, int session) async {
      final bytes = const StandardMethodCodec().encodeMethodCall(MethodCall('result', {
        'session': session, 'text': text, 'final': isFinal,
      }));
      await messenger.handlePlatformMessage(
        OfflineDictation.channel.name, bytes, (_) {},
      );
    }
    await nativeEvent('دمای', false, token!);
    await nativeEvent('دمای باغ چقدره', true, token!);
    await nativeEvent('تکرار دیرهنگام', true, token!);
    expect(interim, ['دمای']);
    expect(finalTexts, ['دمای باغ چقدره']);
  });

  test('R16 a cancelled session ignores a stale final callback', () async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    int? session;
    messenger.setMockMethodCallHandler(OfflineDictation.channel, (call) async {
      if (call.method == 'listen') {
        session = (call.arguments as Map)['session'] as int;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(OfflineDictation.channel, null));
    final dictation = OfflineDictation();
    addTearDown(dictation.dispose);
    final collected = <String>[];
    await dictation.listen(
      engine: 'vosk-fa', modelPath: '/app-private/models/vosk',
      onResult: (text, finalResult) {
        if (finalResult) collected.add(text);
      },
      onError: (_) {},
    );
    await dictation.cancel();
    final bytes = const StandardMethodCodec().encodeMethodCall(MethodCall(
      'result', {'session': session, 'text': 'نباید وارد شود', 'final': true},
    ));
    await messenger.handlePlatformMessage(
      OfflineDictation.channel.name, bytes, (_) {},
    );
    expect(collected, isEmpty);
  });
}
