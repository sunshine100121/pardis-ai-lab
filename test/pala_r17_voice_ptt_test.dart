import 'package:flutter_test/flutter_test.dart';
import 'package:ondevice_llm/features/voice/conversation_voice_policy.dart';
import 'package:ondevice_llm/features/voice/persian_stt_policy.dart';
import 'package:ondevice_llm/features/voice/voice_pipeline.dart';

void main() {
  test('R17 a single local Vosk session hands precisely one final to Qwen', () {
    final gate = ConversationFinalGate();
    final token = gate.begin();
    expect(gate.isCurrent(token), true);
    expect(gate.delivered, false);
    expect(gate.accept(token, 'دمای باغ چقدره؟'), true);
    expect(PersianSttPolicy.finalPrompt('دمای باغ چقدره؟'),
        'دمای باغ چقدره؟');
    expect(gate.accept(token, 'دمای باغ چقدره؟'), false);
    expect(gate.accept(token, 'جواب تأخیری'), false);
    final newToken = gate.begin();
    expect(gate.accept(token, 'از جلسه قدیمی'), false);
    expect(gate.accept(newToken, 'امروز هوا چطوره؟'), true);
  });

  test('R17 stop, mic mute and end revoke late native finals', () {
    final gate = ConversationFinalGate();
    final first = gate.begin();
    gate.cancel();
    expect(gate.accept(first, 'نباید ارسال شود'), false);
    final second = gate.begin();
    expect(gate.accept(second, ''), true);
    expect(PersianSttPolicy.finalPrompt(' '), isNull);
    expect(gate.accept(second, 'متن دیرهنگام'), false);
    gate.cancel();
    expect(gate.accept(second, 'پاسخ دیررس'), false);
  });

  test('R17 re-open microphone only after Qwen and Gyro have completed', () {
    bool resume({bool speaking = false, bool thinking = false,
      bool failed = false, bool cancelled = false, bool away = false}) =>
      ConversationVoicePolicy.canResumeAfterSpeech(
        closed: false, away: away, muted: false, naturalMode: false,
        turnActive: thinking, chatGenerating: thinking, speaking: speaking,
        playbackFailed: failed, cancelled: cancelled,
      );
    expect(resume(), true);
    expect(resume(thinking: true), false);
    expect(resume(speaking: true), false);
    expect(resume(failed: true), false);
    expect(resume(cancelled: true), false);
    expect(resume(away: true), false);
  });

  test('R17 off-line fallback does not choose an English voice for Persian', () {
    expect(voiceLanguageForText('fa', 'سلام، هوا خوبه'), 'fa');
    expect(naturalVoiceSpeaks('fa'), false);
  });
}
