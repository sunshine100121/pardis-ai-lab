import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ondevice_llm/features/settings/domain/entities/inference_settings.dart';
import 'package:ondevice_llm/features/settings/presentation/providers/settings_provider.dart';
import 'package:ondevice_llm/features/voice/voice_service.dart';

class _PersianSettings extends SettingsNotifier {
  @override
  InferenceSettings build() {
    ready = Future.value();
    return const InferenceSettings(localeCode: 'fa', listeningModel: 'vosk-fa');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter_tts');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    SharedPreferences.setMockInitialValues({
      'pala_voice_android_tts_engine_v1': 'com.hayaitts.gyro',
      'pala_voice_android_tts_voice_v1': 'Gyro',
    });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('R17 a Persian Qwen answer uses the selected offline Gyro engine once',
      () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'getVoices') {
        return <Map<String, String>>[
          {'name': 'Gyro', 'locale': 'fa-IR', 'network_required': '0'},
        ];
      }
      if (call.method == 'getDefaultVoice') return null;
      return 1;
    });
    final container = ProviderContainer(
      overrides: [settingsProvider.overrideWith(_PersianSettings.new)],
    );
    addTearDown(container.dispose);
    await container.read(voiceProvider.notifier).speak(
        'دمای باغ امروز بیست درجه است.', id: 'qwen-answer-1');
    expect(calls.where((s) => s == 'setEngine').length, 1);
    expect(calls.where((s) => s == 'setVoice').length, 1);
    expect(calls.where((s) => s == 'speak').length, 1);
    expect(container.read(voiceProvider).speaking, false);
    expect(container.read(voiceProvider).error, isNull);
  });

  test('R17 unavailable Gyro never silently switches to another voice',
      () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'getVoices') {
        return <Map<String, String>>[
          {'name': 'Another voice', 'locale': 'fa-IR',
              'network_required': '0'},
        ];
      }
      if (call.method == 'getDefaultVoice') return null;
      return 1;
    });
    final container = ProviderContainer(
      overrides: [settingsProvider.overrideWith(_PersianSettings.new)],
    );
    addTearDown(container.dispose);
    await container.read(voiceProvider.notifier).speak(
        'پاسخ فارسی از Qwen', id: 'qwen-answer-2');
    expect(calls.where((s) => s == 'speak'), isEmpty);
    expect(container.read(voiceProvider).error, isNotNull);
  });
}
