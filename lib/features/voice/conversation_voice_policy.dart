/// Prevent overlapping microphone recording, Qwen generation, and TTS.
/// This pure policy never starts any native audio engine.
abstract final class ConversationVoicePolicy {
  static bool canStartMicrophone({
    required bool closed,
    required bool away,
    required bool muted,
    required bool naturalMode,
    required bool isListening,
    required bool isSpeaking,
    required bool isThinking,
    required bool chatGenerating,
  }) =>
      !closed &&
      !away &&
      !muted &&
      !naturalMode &&
      !isListening &&
      !isSpeaking &&
      !isThinking &&
      !chatGenerating;

  /// Called after TTS has actually finished, not when Qwen first saves
  /// its text. A stale/cancelled utterance must never reopen the microphone.
  static bool canResumeAfterSpeech({
    required bool closed,
    required bool away,
    required bool muted,
    required bool naturalMode,
    required bool turnActive,
    required bool chatGenerating,
    required bool speaking,
    required bool playbackFailed,
    required bool cancelled,
  }) =>
      !closed &&
      !away &&
      !muted &&
      !naturalMode &&
      !turnActive &&
      !chatGenerating &&
      !speaking &&
      !playbackFailed &&
      !cancelled;
}


/// One native microphone session produces at most one accepted final question.
/// Older/delayed callbacks from Vosk or Android cannot create duplicate turns.
class ConversationFinalGate {
  int _epoch = 0;
  bool _delivered = false;

  int begin() {
    _delivered = false;
    return ++_epoch;
  }

  void cancel() {
    _epoch++;
    _delivered = true;
  }

  bool get delivered => _delivered;
  bool isCurrent(int epoch) => epoch == _epoch;

  bool accept(int epoch, String transcript) {
    if (!isCurrent(epoch) || _delivered) return false;
    // Even an empty final is terminal: the UI can show a retry message.
    _delivered = true;
    return true;
  }
}
