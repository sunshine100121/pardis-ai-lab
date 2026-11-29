import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/design/app_design.dart';
import 'vosk_official_download.dart';
import '../settings/presentation/widgets/settings_widgets.dart';
import '../../core/l10n/l10n.dart';
import '../settings/presentation/providers/settings_provider.dart';
import 'conversation_model.dart';
import 'voice_models.dart';
import 'voice_models_provider.dart';
import 'voice_pipeline.dart';
import 'voice_service.dart';
import 'offline_dictation.dart';
import 'voice_engine_catalog.dart';
import 'persian_stt_policy.dart';
import 'persian_stt_quality.dart';
import 'voice_choice_storage.dart';
import 'voice_engine_selection.dart';
import 'vosk_local_models.dart';
import 'persian_sherpa_models.dart';
import '../../core/platform/form_factor.dart';

/// An existing official ZIP may be activated without re-downloading or
/// deleting it. Only file presence is shown; digest is checked at install.
final _existingOfficialVoskZip = FutureProvider<bool>((ref) async {
  try {
    return await (await VoskOfficialDownload.resolve(
      VoiceModels.voskPersian.files.single.fileName)).exists();
  } catch (_) {
    return false;
  }
});

final _userVoskModelsProvider = FutureProvider<List<VoskLocalModel>>(
  (ref) => VoskLocalModels.installed(),
);
final _userSttChoiceProvider = FutureProvider<String?>(
  (ref) => VoiceChoiceStorage.current(VoiceSelectionKind.stt),
);
/// Read-only status of the owner's chosen system voice. Never switch TTS
/// while drawing the settings hub.
final _activeAndroidTtsProvider = FutureProvider<(String?, String?)>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  return (prefs.getString('pala_voice_android_tts_engine_v1'),
          prefs.getString('pala_voice_android_tts_voice_v1'));
});

final _userTtsChoiceProvider = FutureProvider<String?>(
  (ref) => VoiceChoiceStorage.current(VoiceSelectionKind.tts),
);
final _shenavaProvider = FutureProvider<List<PersianSherpaModel>>(
  (ref) => PersianSherpaModels.installed(PersianSherpaKind.stt),
);
final _piperProvider = FutureProvider<List<PersianSherpaModel>>(
  (ref) => PersianSherpaModels.installed(PersianSherpaKind.tts),
);

final _androidPersianSttStatusProvider = FutureProvider<Map<String, dynamic>>((
  ref,
) async {
  try {
    return await OfflineDictation.capabilities();
  } catch (_) {
    return <String, dynamic>{};
  }
});

/// Settings › Voice: the on-device voice switch, its two downloads
/// (Whisper listening, Kokoro speaking) and the Kokoro speaker.
/// R20: a shallow, accessible voice hub. There is no migration or
/// mutation on entry: saved STT, Gyro, model and chat preferences remain.
class NaturalVoiceSettings extends ConsumerStatefulWidget {
  const NaturalVoiceSettings({super.key});

  @override
  ConsumerState<NaturalVoiceSettings> createState() =>
      _NaturalVoiceSettingsState();
}

enum _VoiceSubview { home, stt, tts, conversation, advanced }

class _NaturalVoiceSettingsState extends ConsumerState<NaturalVoiceSettings> {
  _VoiceSubview _page = _VoiceSubview.home;

  void _go(_VoiceSubview next) => setState(() => _page = next);

  Widget _entry(String key, IconData icon, String title, String subtitle,
      _VoiceSubview to) {
    return ListTile(
      key: Key(key),
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_left),
      onTap: () => _go(to),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final persian = voiceLanguage(s.localeCode) == 'fa';
    final ttsSaved = ref.watch(_activeAndroidTtsProvider).asData?.value;
    final ttsName = ttsSaved?.$1 == null ? 'موتور پیش‌فرض' :
        VoiceEngineCatalog.androidEngineName(ttsSaved!.$1!);
    final voiceName = ttsSaved?.$2;
    final ttsStatus = voiceName == null ? ttsName : '$ttsName · $voiceName';
    final chosen = ref.watch(_userSttChoiceProvider).asData?.value;
    final vosk = ref.watch(voiceModelsProvider)
        .of(VoiceModels.voskPersian).status == VoicePackStatus.ready;
    final stt = chosen ?? s.listeningModel;
    final sttLabel = stt.startsWith('stt:') ? 'مدل واردشده' :
        stt == 'vosk-fa' ? 'Vosk فارسی' :
        stt == 'whisper-fa' ? 'Whisper' :
        stt == 'android-local' ? 'Android آفلاین' :
        stt.isEmpty ? 'هنوز انتخاب نشده' : stt;
    final androidReady = ref.watch(_androidPersianSttStatusProvider)
            .asData?.value['androidOfflineAvailable'] == true;
    final whisper = ref.watch(voiceModelsProvider)
        .of(VoiceModels.listening).status == VoicePackStatus.ready;
    final sttReady = chosen != null
        ? ((ref.watch(_userVoskModelsProvider).asData?.value ??
                const <VoskLocalModel>[]).any((m) => m.selectionId == chosen) ||
            (ref.watch(_shenavaProvider).asData?.value ??
                const <PersianSherpaModel>[]).any((m) => m.selectionId == chosen))
        : PersianSttPolicy.ready(setting: s.listeningModel,
            androidReady: androidReady, whisperReady: whisper,
            voskReady: vosk);
    final title = switch (_page) {
      _VoiceSubview.home => 'صدا و گفتار',
      _VoiceSubview.stt => 'شنیدن صدای من',
      _VoiceSubview.tts => 'صدای پاسخ',
      _VoiceSubview.conversation => 'مکالمه صوتی',
      _VoiceSubview.advanced => 'پیشرفته',
    };

    return Directionality(
      textDirection: persian ? TextDirection.rtl :
          Directionality.of(context),
      child: Column(
        key: const Key('r20-voice-root'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            if (_page != _VoiceSubview.home)
              IconButton(
                key: const Key('r20-voice-back'),
                tooltip: 'بازگشت به صدا و گفتار',
                icon: const Icon(Icons.arrow_forward),
                onPressed: () => _go(_VoiceSubview.home),
              ),
            Expanded(child: Text(title,
                style: Theme.of(context).textTheme.titleLarge)),
          ]),
          if (_page == _VoiceSubview.home) ...[
            _entry('r20-open-stt', Icons.mic_outlined, 'شنیدن صدای من',
                '$sttLabel · ${sttReady ? "آماده" : "نیازمند بررسی"}',
                _VoiceSubview.stt),
            _entry('r20-open-tts', Icons.record_voice_over_outlined,
                'صدای پاسخ', ttsStatus,
                _VoiceSubview.tts),
            _entry('r20-open-conversation', Icons.forum_outlined,
                'مکالمه صوتی', 'یک لمس، پایان خودکار گفتار و پاسخ صوتی',
                _VoiceSubview.conversation),
            const Divider(),
            _entry('r20-open-advanced', Icons.tune_outlined,
                'پیشرفته', 'مدل‌ها، دانلود، آزمایش دقیق و عیب‌یابی',
                _VoiceSubview.advanced),
          ],
          if (_page == _VoiceSubview.stt) ...[
            if (persian) ...[
              _PersianEngines(showDiagnosticTest: false),
              if (!sttReady)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('موتور انتخاب‌شده آماده نیست. برای نصب یا بررسی '
                      'فایل مدل، بخش پیشرفته را باز کنید.'),
                ),
              const _PersianSttTest(advanced: false),
            ] else ...[
              const _ListeningModelTile(),
            ],
          ],
          if (_page == _VoiceSubview.tts) ...[
            if (persian) const _PersianTtsEngines()
            else ...[
              const _ReadingVoiceTile(),
              if (s.naturalVoice && naturalVoiceSpeaks(voiceLanguage(s.localeCode)) &&
                  ref.watch(voiceModelsProvider).canSpeakWith(s.readingVoice))
                const _VoicePicker(),
            ],
            const _ReadingSpeedTile(),
          ],
          if (_page == _VoiceSubview.conversation) ...[
            const ConversationModelTile(),
            const _SpokenLengthTile(),
            SettingsSwitchRow(
              key: const Key('natural-voice'),
              secondary: const Icon(Icons.graphic_eq),
              title: Text(context.l10n.naturalVoiceTitle),
              subtitle: Text(context.l10n.naturalVoiceHint),
              value: s.naturalVoice,
              onChanged: (v) => ref.read(settingsProvider.notifier)
                  .update(s.copyWith(naturalVoice: v)),
            ),
            if (s.naturalVoice)
              SettingsSwitchRow(
                key: const Key('talk-over'),
                secondary: const Icon(Icons.record_voice_over_outlined),
                title: Text(context.l10n.talkOverTitle),
                subtitle: Text(context.l10n.talkOverHint),
                value: s.talkOver,
                onChanged: (v) => ref.read(settingsProvider.notifier)
                    .update(s.copyWith(talkOver: v)),
              ),
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('در مکالمه، با یک لمس شنیدن آغاز می‌شود و پس از '
                  'پایان گفتار پاسخ به‌صورت خودکار پخش می‌شود. '
                  'برای قطع پاسخ از دکمه توقف خود مکالمه استفاده کنید.'),
            ),
          ],
          if (_page == _VoiceSubview.advanced) ...[
            const Padding(padding: EdgeInsets.all(12),
              child: Text('مدیریت تخصصی مدل‌ها و آزمایش‌های دقیق. '
                  'هیچ فایلی بدون انتخاب شما دانلود نمی‌شود.')),
            if (persian) ...[
              const _AndroidPersianSttModel(),
              const _VoskDownloadRow(),
              const _UserVoskModelsTile(),
              const _ImportedSherpaModels(PersianSherpaKind.stt),
              const _ImportedSherpaModels(PersianSherpaKind.tts),
              const _VoiceDownloadRow(),
              const _PersianSttTest(advanced: true),
            ] else ...[
              const _VoiceDownloadRow(),
              const _ListeningModelTile(),
            ],
          ],
        ],
      ),
    );
  }
}

class _PersianEngines extends ConsumerWidget {
  const _PersianEngines({this.showDiagnosticTest = true});
  final bool showDiagnosticTest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final packs = ref.watch(voiceModelsProvider);
    final userChoice = ref.watch(_userSttChoiceProvider).asData?.value;
    final ready =
        packs.of(VoiceModels.listening).status == VoicePackStatus.ready;
    final voskReady =
        packs.of(VoiceModels.voskPersian).status == VoicePackStatus.ready;
    final androidReady =
        ref
            .watch(_androidPersianSttStatusProvider)
            .asData
            ?.value['androidOfflineAvailable'] ==
        true;
    return SettingsRow(
      key: const Key('persian-voice-engines'),
      leading: const Icon(Icons.hearing_outlined),
      title: const Text('موتورهای صدا'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('شنیدن'),
          Wrap(
            spacing: AppDesign.xs,
            children: [
              ChoiceChip(
                key: const Key('persian-stt-android'),
                label: Text(
                  androidReady ? 'Android · آماده' : 'Android · آفلاین ناموجود',
                ),
                selected:
                    userChoice == null &&
                    PersianSttPolicy.selected(settings.listeningModel) ==
                        PersianSttPolicy.android &&
                    androidReady,
                onSelected: androidReady
                    ? (_) async {
                        await VoiceChoiceStorage.clear(VoiceSelectionKind.stt);
                        ref.invalidate(_userSttChoiceProvider);
                        await ref
                            .read(settingsProvider.notifier)
                            .update(
                              settings.copyWith(
                                listeningModel: 'android-local',
                              ),
                            );
                      }
                    : null,
              ),
              ChoiceChip(
                key: const Key('persian-stt-whisper'),
                label: Text(ready ? 'Whisper · آماده' : 'Whisper · نصب نشده'),
                selected:
                    userChoice == null &&
                    settings.listeningModel == 'whisper-fa' &&
                    ready,
                onSelected: ready
                    ? (_) async {
                        await VoiceChoiceStorage.clear(VoiceSelectionKind.stt);
                        ref.invalidate(_userSttChoiceProvider);
                        await ref
                            .read(settingsProvider.notifier)
                            .update(
                              settings.copyWith(listeningModel: 'whisper-fa'),
                            );
                      }
                    : null,
              ),
              ChoiceChip(
                key: const Key('persian-stt-vosk'),
                label: Text(
                  voskReady ? 'Vosk فارسی · آماده' : 'Vosk فارسی · نصب نشده',
                ),
                selected:
                    userChoice == null &&
                    settings.listeningModel == 'vosk-fa' &&
                    voskReady,
                onSelected: voskReady
                    ? (_) async {
                        await VoiceChoiceStorage.clear(VoiceSelectionKind.stt);
                        ref.invalidate(_userSttChoiceProvider);
                        await ref
                            .read(settingsProvider.notifier)
                            .update(
                              settings.copyWith(listeningModel: 'vosk-fa'),
                            );
                      }
                    : null,
              ),
            ],
          ),
          const Text('شنیدن و خواندن گفتار، انتخاب‌ها و موتورهای مستقل دارند.'),
          if (showDiagnosticTest) const _PersianSttTest(advanced: true),
        ],
      ),
    );
  }
}

class _PersianSttTest extends ConsumerStatefulWidget {
  const _PersianSttTest({this.advanced = true});
  final bool advanced;

  @override
  ConsumerState<_PersianSttTest> createState() => _PersianSttTestState();
}

class _PersianSttTestState extends ConsumerState<_PersianSttTest> {
  late final VoiceNotifier _voice = ref.read(voiceProvider.notifier);
  bool _started = false;
  String _lastFinal = '';
  bool _ownsSession = false;
  bool _startFailed = false;
  final _reference = TextEditingController(
    text: PersianSttQuality.benchmarkUtterances.first,
  );
  DateTime? _startedAt;
  Duration? _recognitionDelay;

  @override
  void dispose() {
    _reference.dispose();
    if (_ownsSession) unawaited(_voice.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final voice = ref.watch(voiceProvider);
    final settings = ref.watch(settingsProvider);
    final packs = ref.watch(voiceModelsProvider);
    final androidReady =
        ref
            .watch(_androidPersianSttStatusProvider)
            .asData
            ?.value['androidOfflineAvailable'] ==
        true;
    final whisperReady =
        packs.of(VoiceModels.listening).status == VoicePackStatus.ready;
    final voskReady =
        packs.of(VoiceModels.voskPersian).status == VoicePackStatus.ready;
    final selectedImport = ref.watch(_userSttChoiceProvider).asData?.value;
    final imported =
        ref.watch(_userVoskModelsProvider).asData?.value ??
        const <VoskLocalModel>[];
    final shenava =
        ref.watch(_shenavaProvider).asData?.value ??
        const <PersianSherpaModel>[];
    final ready = selectedImport == null
        ? PersianSttPolicy.ready(
            setting: settings.listeningModel,
            androidReady: androidReady,
            whisperReady: whisperReady,
            voskReady: voskReady,
          )
        : imported.any((model) => model.selectionId == selectedImport) ||
              shenava.any((model) => model.selectionId == selectedImport);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.advanced
            ? 'آزمون دقت فارسی — جمله مرجع را بگویید؛ متن به Qwen ارسال نمی‌شود.'
            : 'آزمایش شنیدن: جمله‌ای بگویید و متن تشخیص‌داده‌شده را ببینید.'),
        if (widget.advanced) TextField(
          key: const Key('persian-stt-reference'),
          controller: _reference,
          decoration: const InputDecoration(
            labelText: 'جمله مرجع برای مقایسه با تشخیص',
          ),
          onChanged: (_) => setState(() {}),
        ),
        TextButton.icon(
          key: const Key('persian-stt-try'),
          onPressed:
              (!ready && !(voice.listening && _ownsSession)) ||
                  (voice.listening && !_ownsSession)
              ? null
              : () async {
                  if (_ownsSession && voice.listening) {
                    _ownsSession = false;
                    await _voice.stop();
                    return;
                  }
                  setState(() {
                    _started = true;
                    _startFailed = false;
                    _ownsSession = true;
                    _lastFinal = '';
                    _startedAt = DateTime.now();
                    _recognitionDelay = null;
                  });
                  try {
                    await _voice.listen(
                      onText: (_) {},
                      onFinal: (text) {
                        if (!mounted) return;
                        setState(() {
                          _lastFinal = PersianSttPolicy.finalPrompt(text) ?? '';
                          final began = _startedAt;
                          _recognitionDelay = began == null
                              ? null
                              : DateTime.now().difference(began);
                          _ownsSession = false;
                        });
                      },
                    );
                    if (mounted && !ref.read(voiceProvider).listening) {
                      setState(() => _ownsSession = false);
                    }
                  } catch (_) {
                    _ownsSession = false;
                    if (mounted) setState(() => _startFailed = true);
                  }
                },
          icon: Icon(voice.listening && _ownsSession ? Icons.stop : Icons.mic),
          label: Text(
            voice.listening && _ownsSession ? 'پایان آزمایش' : 'آزمایش شنیدن',
          ),
        ),
        TextButton.icon(
          key: const Key('persian-stt-refresh'),
          onPressed: voice.listening
              ? null
              : () => ref.invalidate(_androidPersianSttStatusProvider),
          icon: const Icon(Icons.refresh),
          label: const Text('بررسی دوباره آمادگی موتور'),
        ),
        if (!ready)
          Text(
            selectedImport == null
                ? PersianSttPolicy.unavailable(
                    setting: settings.listeningModel,
                    androidReady: androidReady,
                    whisperReady: whisperReady,
                    voskReady: voskReady,
                  )
                : 'مدل STT انتخابی آماده نیست؛ فایل و آداپتور را بررسی کنید.',
            key: const Key('persian-stt-fallback'),
          ),
        if (_started && voice.partial.isNotEmpty) Text(voice.partial),
        if (_lastFinal.isNotEmpty)
          SelectableText(
            'متن نهایی شناسایی‌شده: $_lastFinal',
            key: const Key('persian-stt-final'),
          ),
        if (widget.advanced && _lastFinal.isNotEmpty && _reference.text.trim().isNotEmpty)
          Text(
            'خطای واژه‌ای (WER): '
            '${(100 * (PersianSttQuality.wordErrorRate(_reference.text, _lastFinal) ?? 0)).toStringAsFixed(1)}٪'
            '${_recognitionDelay == null ? '' : ' · زمان تا نتیجه: ${_recognitionDelay!.inMilliseconds} میلی‌ثانیه'}',
            key: const Key('persian-stt-wer'),
          ),
        if (_started && voice.error != null) Text(voice.error!),
        if (_startFailed) const Text('آزمایش شنیدن شروع نشد.'),
        const Text(
          'این دکمه فقط تشخیص را می‌آزماید؛ برای ارسال متن نهایی '
          'به Qwen، گفت‌وگوی صوتی پالا را باز کنید. '
          'آزمون واقعی با اینترنت خاموش روی تبلت لازم است.',
        ),
      ],
    );
  }
}

class _VoskDownloadRow extends ConsumerWidget {
  const _VoskDownloadRow();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const pack = VoiceModels.voskPersian;
    final state = ref.watch(voiceModelsProvider).of(pack);
    final notifier = ref.read(voiceModelsProvider.notifier);
    final alreadyDownloaded =
        ref.watch(_existingOfficialVoskZip).asData?.value == true;
    final percent = (state.received * 100 / pack.sizeBytes)
        .clamp(0, 100)
        .round();
    final Widget action = switch (state.status) {
      VoicePackStatus.ready => OutlinedButton.icon(
        key: const Key('vosk-remove'),
        onPressed: () async {
          await notifier.delete(pack);
          final settings = ref.read(settingsProvider);
          if (settings.listeningModel == 'vosk-fa') {
            await ref
                .read(settingsProvider.notifier)
                .update(settings.copyWith(listeningModel: ''));
          }
        },
        icon: const Icon(Icons.delete_outline),
        label: const Text('حذف مدل'),
      ),
      VoicePackStatus.downloading => OutlinedButton.icon(
        key: const Key('vosk-pause'),
        onPressed: () => notifier.pause(pack),
        icon: const Icon(Icons.pause),
        label: Text('توقف · $percent%'),
      ),
      VoicePackStatus.unpacking => const OutlinedButton(
        onPressed: null,
        child: Text('آماده‌سازی مدل…'),
      ),
      VoicePackStatus.missing => FilledButton.tonalIcon(
        key: const Key('vosk-download'),
        onPressed: () async {
          await notifier.download(pack);
          ref.invalidate(_existingOfficialVoskZip);
        },
        icon: Icon(alreadyDownloaded
            ? Icons.check_circle_outline : Icons.download_outlined),
        label: Text(
          alreadyDownloaded
              ? 'فعال‌سازی فایل Vosk موجود'
              : state.received > 0
                  ? 'ادامه دریافت · $percent%'
                  : 'دریافت مدل Vosk · 51 MB',
        ),
      ),
    };
    return SettingsRow(
      key: const Key('vosk-model-manager'),
      leading: const Icon(Icons.download_for_offline_outlined),
      title: const Text('مدل Vosk فارسی'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('مدل موبایل رسمی · Apache 2.0 · دانلود انتخابی'),
          if (state.error != null)
            Text(state.error!, style: TextStyle(color: context.colors.warning)),
          const SizedBox(height: AppDesign.xs),
          action,
        ],
      ),
    );
  }
}

class _UserVoskModelsTile extends ConsumerStatefulWidget {
  const _UserVoskModelsTile();

  @override
  ConsumerState<_UserVoskModelsTile> createState() =>
      _UserVoskModelsTileState();
}

class _UserVoskModelsTileState extends ConsumerState<_UserVoskModelsTile> {
  bool _busy = false;
  String? _problem;

  Future<void> _import() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['zip'],
      );
      if (picked == null) return;
      final path = picked.path;
      if (path == null) {
        throw const FormatException('فایل انتخابی از حافظه در دسترس نیست.');
      }
      final model = await VoskLocalModels.importZip(
        File(path),
        displayName: picked.name,
      );
      await VoiceChoiceStorage.choose(
        VoiceSelectionKind.stt,
        model.selectionId,
      );
      ref.invalidate(_userVoskModelsProvider);
      ref.invalidate(_userSttChoiceProvider);
    } catch (error) {
      if (mounted) setState(() => _problem = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _select(VoskLocalModel model) async {
    try {
      await VoiceChoiceStorage.choose(
        VoiceSelectionKind.stt,
        model.selectionId,
      );
      ref.invalidate(_userSttChoiceProvider);
    } catch (error) {
      if (mounted) setState(() => _problem = '$error');
    }
  }

  Future<void> _delete(VoskLocalModel model) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف مدل گفتار؟'),
        content: Text('مدل «${model.name}» از حافظه پالا حذف شود؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف مدل'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final selected = await VoiceChoiceStorage.current(VoiceSelectionKind.stt);
      if (selected == model.selectionId) {
        await VoiceChoiceStorage.clear(VoiceSelectionKind.stt);
      }
      await VoskLocalModels.delete(model.id);
      ref.invalidate(_userVoskModelsProvider);
      ref.invalidate(_userSttChoiceProvider);
    } catch (error) {
      if (mounted) setState(() => _problem = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final models =
        ref.watch(_userVoskModelsProvider).asData?.value ??
        const <VoskLocalModel>[];
    final selected = ref.watch(_userSttChoiceProvider).asData?.value;
    return SettingsRow(
      key: const Key('local-vosk-library'),
      leading: const Icon(Icons.folder_open_outlined),
      title: const Text('مدل‌های Vosk دلخواه'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ورود اختیاری فایل ZIP از حافظه تبلت؛ هیچ دانلود خودکاری ندارد.',
          ),
          for (final model in models)
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    key: Key('user-vosk-${model.id}'),
                    selected: selected == model.selectionId,
                    label: Text(model.name, overflow: TextOverflow.ellipsis),
                    onSelected: _busy ? null : (_) => _select(model),
                  ),
                ),
                IconButton(
                  tooltip: 'حذف مدل',
                  onPressed: _busy ? null : () => _delete(model),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          OutlinedButton.icon(
            key: const Key('local-vosk-import'),
            onPressed: _busy ? null : _import,
            icon: const Icon(Icons.add_circle_outline),
            label: Text(_busy ? 'در حال بررسی مدل…' : 'افزودن مدل Vosk از ZIP'),
          ),
          if (_problem != null)
            Text(_problem!, style: TextStyle(color: context.colors.warning)),
        ],
      ),
    );
  }
}

class _ImportedSherpaModels extends ConsumerStatefulWidget {
  final PersianSherpaKind kind;
  const _ImportedSherpaModels(this.kind);

  @override
  ConsumerState<_ImportedSherpaModels> createState() =>
      _ImportedSherpaModelsState();
}

class _ImportedSherpaModelsState extends ConsumerState<_ImportedSherpaModels> {
  bool _busy = false;
  String? _error;
  bool get _stt => widget.kind == PersianSherpaKind.stt;
  VoiceSelectionKind get _choice =>
      _stt ? VoiceSelectionKind.stt : VoiceSelectionKind.tts;

  void _refresh() {
    ref.invalidate(_stt ? _shenavaProvider : _piperProvider);
    ref.invalidate(_stt ? _userSttChoiceProvider : _userTtsChoiceProvider);
  }

  Future<void> _import() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['zip', 'bz2'],
      );
      if (picked == null) return;
      if (picked.path == null) {
        throw const FormatException('فایل انتخاب‌شده در دسترس نیست.');
      }
      final model = await PersianSherpaModels.importArchive(
        File(picked.path!),
        widget.kind,
        label: picked.name,
      );
      await VoiceChoiceStorage.choose(_choice, model.selectionId);
      _refresh();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _select(PersianSherpaModel model) async {
    try {
      await VoiceChoiceStorage.choose(_choice, model.selectionId);
      _refresh();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _delete(PersianSherpaModel model) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف مدل صوتی؟'),
        content: Text('مدل «${model.label}» از پالا حذف شود؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('انصراف'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(() => _busy = true);
    try {
      if (_stt) {
        await ref.read(voiceProvider.notifier).stop();
      } else {
        await ref.read(voiceProvider.notifier).stopSpeaking();
      }
      if (await VoiceChoiceStorage.current(_choice) == model.selectionId) {
        await VoiceChoiceStorage.clear(_choice);
      }
      await PersianSherpaModels.delete(widget.kind, model.id);
      _refresh();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final models =
        ref.watch(_stt ? _shenavaProvider : _piperProvider).asData?.value ??
        const <PersianSherpaModel>[];
    final selected = ref
        .watch(_stt ? _userSttChoiceProvider : _userTtsChoiceProvider)
        .asData
        ?.value;
    return SettingsRow(
      key: Key(_stt ? 'shenava-importer' : 'piper-importer'),
      leading: Icon(_stt ? Icons.hearing : Icons.record_voice_over),
      title: Text(_stt ? 'موتور شنوا (Shenava)' : 'موتور Piper فارسی'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _stt
                ? 'مدل ONNX فارسی + tokens.txt'
                : 'صدای ONNX + tokens.txt + espeak-ng-data',
          ),
          for (final model in models)
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    key: Key('sherpa-choice-${model.id}'),
                    selected: selected == model.selectionId,
                    label: Text(model.label, overflow: TextOverflow.ellipsis),
                    onSelected: _busy ? null : (_) => _select(model),
                  ),
                ),
                IconButton(
                  tooltip: 'حذف',
                  onPressed: _busy ? null : () => _delete(model),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          if (!_stt && models.any((m) => m.selectionId == selected))
            TextButton.icon(
              key: const Key('piper-test'),
              onPressed: _busy
                  ? null
                  : () => ref
                        .read(voiceProvider.notifier)
                        .speak(
                          'سلام، این یک آزمایش صدای فارسی پایپر است.',
                          id: 'piper-sample',
                        ),
              icon: const Icon(Icons.play_arrow),
              label: const Text('آزمایش صدای Piper'),
            ),
          OutlinedButton.icon(
            key: Key(_stt ? 'shenava-add' : 'piper-add'),
            onPressed: _busy ? null : _import,
            icon: const Icon(Icons.folder_open_outlined),
            label: Text(
              _busy ? 'در حال بررسی فایل…' : 'افزودن اختیاری ZIP یا TAR.BZ2',
            ),
          ),
          if (_error != null)
            Text(_error!, style: TextStyle(color: context.colors.warning)),
          const Text('مدل باید روی تبلت و بدون اینترنت آزمایش شود.'),
        ],
      ),
    );
  }
}

class _AndroidPersianSttModel extends ConsumerStatefulWidget {
  const _AndroidPersianSttModel();
  @override
  ConsumerState<_AndroidPersianSttModel> createState() =>
      _AndroidPersianSttModelState();
}

class _AndroidPersianSttModelState
    extends ConsumerState<_AndroidPersianSttModel> {
  late Future<Map<String, dynamic>> _status = _read();
  bool _busy = false;
  Future<Map<String, dynamic>> _read() =>
      OfflineDictation.capabilities().catchError((_) => <String, dynamic>{});

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: _status,
    builder: (context, snapshot) {
      final data = snapshot.data ?? const <String, dynamic>{};
      final installed = data['androidOfflineAvailable'] == true;
      final supported = data['androidOfflineSupported'] == true;
      final canRequest = data['androidOfflineCanRequest'] == true;
      final pending = data['androidOfflinePending'] == true;
      if (installed) {
        return const SettingsRow(
          key: Key('android-stt-model-status'),
          leading: Icon(Icons.check_circle_outline),
          title: Text('مدل گفتار Android'),
          subtitle: Text('زبان فارسی نصب‌شده و آفلاین است.'),
        );
      }
      if (supported || canRequest) {
        return SettingsRow(
          key: const Key('android-stt-model-status'),
          leading: const Icon(Icons.download_for_offline_outlined),
          title: const Text('مدل گفتار Android'),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pending
                    ? 'دریافت مدل فارسی در انتظار سیستم است.'
                    : supported
                    ? 'مدل فارسی هنوز نصب نیست؛ درخواست دریافت از Android انتخابی است.'
                    : 'پشتیبانی فارسی تأیید نشده؛ می‌توانید از Android درخواست کنید '
                          'و نتیجه را دوباره بررسی کنید.',
              ),
              OutlinedButton.icon(
                key: const Key('android-stt-download'),
                onPressed: _busy || pending
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        try {
                          await OfflineDictation.requestAndroidPersianModel();
                          await Future<void>.delayed(
                            const Duration(seconds: 2),
                          );
                          if (mounted) {
                            setState(() => _status = _read());
                            ref.invalidate(_androidPersianSttStatusProvider);
                          }
                        } catch (_) {
                          if (mounted)
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'سیستم اندروید دریافت مدل فارسی را نپذیرفت.',
                                ),
                              ),
                            );
                        } finally {
                          if (mounted) setState(() => _busy = false);
                        }
                      },
                icon: const Icon(Icons.download_outlined),
                label: Text(
                  _busy ? 'درخواست دریافت…' : 'درخواست دریافت مدل دستگاه',
                ),
              ),
            ],
          ),
        );
      }
      return SettingsRow(
        key: const Key('android-stt-model-status'),
        leading: const Icon(Icons.info_outline),
        title: const Text('مدل گفتار Android'),
        subtitle: Text(
          data.isEmpty
              ? 'وضعیت زبان فارسی از این نسخه Android قابل بررسی نیست.'
              : 'موتور نصب‌شده پشتیبانی آفلاین فارسی را اعلام نمی‌کند.',
        ),
      );
    },
  );
}

class _PersianTtsEngines extends ConsumerStatefulWidget {
  const _PersianTtsEngines();
  @override
  ConsumerState<_PersianTtsEngines> createState() => _PersianTtsEnginesState();
}

class _PersianTtsEnginesState extends ConsumerState<_PersianTtsEngines> {
  late Future<(List<String>, String?)> _engines = _load();
  late Future<(List<Map<String, String>>, String?)> _voices = _loadVoices();
  String? _selected;
  String? _selectedVoice;
  bool _busy = false;

  Future<(List<String>, String?)> _load() async {
    try {
      final result = await ref.read(voiceProvider.notifier).androidTtsEngines();
      _selected = result.$2;
      return result;
    } catch (_) {
      return (<String>[], null);
    }
  }

  Future<(List<Map<String, String>>, String?)> _loadVoices() async {
    try {
      final result = await ref
          .read(voiceProvider.notifier)
          .androidPersianTtsVoices();
      _selectedVoice = result.$2;
      return result;
    } catch (_) {
      return (<Map<String, String>>[], null);
    }
  }

  @override
  Widget build(BuildContext context) => SettingsRow(
    key: const Key('persian-tts-engine-manager'),
    leading: const Icon(Icons.record_voice_over_outlined),
    title: const Text('موتور گفتار فارسی'),
    subtitle: FutureBuilder<(List<String>, String?)>(
      future: _engines,
      builder: (context, snapshot) {
        final engines = snapshot.data?.$1 ?? const <String>[];
        if (engines.isEmpty)
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'موتور گفتار سیستم در دسترس نیست یا هنوز نصب نشده است.',
              ),
              TextButton.icon(
                key: const Key('open-tts-settings'),
                onPressed: () => OfflineDictation.openSystemTtsSettings(),
                icon: const Icon(Icons.settings_outlined),
                label: const Text('مدیریت موتورهای گفتار Android'),
              ),
            ],
          );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButton<String>(
              key: const Key('persian-tts-engine'),
              isExpanded: true,
              value: _selected,
              hint: const Text('موتور نصب‌شده را انتخاب کنید'),
              items: [
                for (final engine in engines)
                  DropdownMenuItem(
                    value: engine,
                    child: Text(VoiceEngineCatalog.androidEngineName(engine)),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (engine) async {
                      if (engine == null) return;
                      setState(() => _busy = true);
                      final ok = await ref
                          .read(voiceProvider.notifier)
                          .setAndroidTtsEngine(engine);
                      if (!mounted) return;
                      setState(() {
                        _busy = false;
                        if (ok) {
                          _selected = engine;
                          _selectedVoice = null;
                          ref.invalidate(_activeAndroidTtsProvider);
                          _voices = _loadVoices();
                        }
                      });
                      if (!ok)
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'انتخاب موتور ناموفق بود؛ صدای فارسی آفلاین و نصب موتور را بررسی کنید.',
                            ),
                          ),
                        );
                    },
            ),
            Text(
              _selected == null
                  ? 'موتور پیش‌فرض فعلی سیستم حفظ شده است.'
                  : 'موتور فعال: $_selected',
            ),
            FutureBuilder<(List<Map<String, String>>, String?)>(
              future: _voices,
              builder: (context, voiceSnapshot) {
                final voices =
                    voiceSnapshot.data?.$1 ?? const <Map<String, String>>[];
                if (voices.isEmpty) {
                  return const Text(
                    'هیچ صدای فارسی آفلاینِ تأییدشده‌ای از موتور فعال گزارش نشده است.',
                  );
                }
                return DropdownButton<String>(
                  key: const Key('persian-tts-voice'),
                  isExpanded: true,
                  value: voices.any((v) => v['name'] == _selectedVoice)
                      ? _selectedVoice
                      : null,
                  hint: const Text('صدای فارسی آفلاین را انتخاب کنید'),
                  items: [
                    for (final voice in voices)
                      DropdownMenuItem<String>(
                        value: voice['name'],
                        child: Text(
                          '${voice['name']} · ${voice['locale']}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (name) async {
                          if (name == null) return;
                          setState(() => _busy = true);
                          final ok = await ref
                              .read(voiceProvider.notifier)
                              .setAndroidPersianTtsVoice(name);
                          if (!mounted) return;
                          setState(() {
                            _busy = false;
                            if (ok) {
                              _selectedVoice = name;
                              ref.invalidate(_activeAndroidTtsProvider);
                            }
                          });
                          if (!ok) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'این صدای فارسی به‌صورت آفلاین آماده نیست.',
                                ),
                              ),
                            );
                          }
                        },
                );
              },
            ),
            TextButton.icon(
              key: const Key('open-tts-settings'),
              onPressed: () => OfflineDictation.openSystemTtsSettings(),
              icon: const Icon(Icons.settings_outlined),
              label: const Text('نصب یا مدیریت موتورهای Android'),
            ),
            TextButton.icon(
              key: const Key('persian-tts-refresh'),
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _engines = _load();
                      _voices = _loadVoices();
                    }),
              icon: const Icon(Icons.refresh),
              label: const Text('بازخوانی موتورهای نصب‌شده'),
            ),
            TextButton.icon(
              key: const Key('persian-tts-try'),
              onPressed: () => ref
                  .read(voiceProvider.notifier)
                  .speak(
                    'سلام، این یک آزمایش صدای فارسی است.',
                    id: 'persian-voice-sample',
                  ),
              icon: const Icon(Icons.play_arrow, size: 18),
              label: const Text('آزمایش صدا'),
            ),
          ],
        );
      },
    ),
  );
}

int _mb(int bytes) => (bytes / (1024 * 1024)).round();

/// How long a spoken answer is: short (three sentences), longer (six) or
/// all of it (tester, 2026-10-19).
class _SpokenLengthTile extends ConsumerWidget {
  const _SpokenLengthTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final l10n = context.l10n;
    final choices = [
      (3, l10n.spokenLengthShort),
      (6, l10n.spokenLengthLonger),
      (0, l10n.spokenLengthFull),
    ];
    final chosen = choices.any((c) => c.$1 == s.spokenSentences)
        ? s.spokenSentences
        : 3;
    return SettingsRow(
      key: const Key('spoken-length'),
      leading: const Icon(Icons.short_text),
      title: Text(l10n.spokenLengthTitle),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.spokenLengthHint),
          const SizedBox(height: AppDesign.xs),
          Wrap(
            spacing: AppDesign.xs,
            runSpacing: AppDesign.xs,
            children: [
              for (final (most, label) in choices)
                ChoiceChip(
                  key: Key('spoken-length-$most'),
                  label: Text(label),
                  selected: chosen == most,
                  onSelected: (_) =>
                      n.update(s.copyWith(spokenSentences: most)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// How fast answers are read aloud, for Kokoro and the system voice
/// (owner, 2026-11-01); the Try button plays it at the chosen pace.
class _ReadingSpeedTile extends ConsumerWidget {
  const _ReadingSpeedTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final speed = s.readingSpeed.clamp(0.6, 1.6);
    final label = '${speed.toStringAsFixed(1)}×';
    return SettingsRow(
      key: const Key('reading-speed'),
      leading: const Icon(Icons.speed),
      title: Text(context.l10n.readingSpeedTitle),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.readingSpeedHint),
          Slider(
            key: const Key('reading-speed-slider'),
            value: speed,
            min: 0.6,
            max: 1.6,
            divisions: 10,
            label: label,
            onChanged: (v) =>
                n.update(s.copyWith(readingSpeed: (v * 10).round() / 10)),
          ),
        ],
      ),
      trailing: Text(label),
    );
  }
}

/// The user can select before downloading, so the
/// existing download row offers exactly the chosen speaking pack.
class _ReadingVoiceTile extends ConsumerWidget {
  const _ReadingVoiceTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    return SettingsRow(
      key: const Key('reading-voice'),
      leading: const Icon(Icons.record_voice_over_outlined),
      title: Text(context.l10n.readingVoiceTitle),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.readingVoiceHint),
          Wrap(
            spacing: AppDesign.xs,
            runSpacing: AppDesign.xs,
            children: [
              for (final (id, label) in [
                ('kokoro', 'Kokoro'),
                ('supertonic-2', 'Supertonic 2'),
              ])
                ChoiceChip(
                  key: Key('reading-$id'),
                  label: Text(label),
                  selected: s.readingVoice == id,
                  onSelected: (_) => ref
                      .read(settingsProvider.notifier)
                      .update(s.copyWith(readingVoice: id)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Both voice packs in one row: one download, one progress, one remove.
class _VoiceDownloadRow extends ConsumerWidget {
  const _VoiceDownloadRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final packs = ref.watch(voiceModelsProvider);
    final notifier = ref.read(voiceModelsProvider.notifier);
    final settings = ref.watch(settingsProvider);
    final persian = voiceLanguage(settings.localeCode) == 'fa';
    final selectedPacks = persian
        ? [VoiceModels.listening]
        : VoiceModels.packsFor(settings.readingVoice);
    final states = [for (final p in selectedPacks) packs.of(p)];
    final missing = [
      for (final p in selectedPacks)
        if (packs.of(p).status != VoicePackStatus.ready) p,
    ];
    final total = selectedPacks.fold(0, (a, p) => a + p.sizeBytes);
    final received = selectedPacks.fold(
      0,
      (a, p) =>
          a +
          (packs.of(p).status == VoicePackStatus.ready
              ? p.sizeBytes
              : packs.of(p).received),
    );
    final error = states.map((s) => s.error).whereType<String>().firstOrNull;
    final Widget action;
    if (states.any((s) => s.status == VoicePackStatus.unpacking)) {
      action = OutlinedButton(
        onPressed: null,
        child: Text(context.l10n.voiceUnpacking),
      );
    } else if (states.any((s) => s.status == VoicePackStatus.downloading)) {
      action = OutlinedButton.icon(
        key: const Key('voice-pause'),
        onPressed: () async {
          for (final p in selectedPacks) {
            await notifier.pause(p);
          }
        },
        icon: const Icon(Icons.pause, size: 18),
        label: Text('${(received * 100 / total).round()}%'),
      );
    } else if (missing.isEmpty) {
      action = OutlinedButton.icon(
        key: const Key('voice-remove'),
        onPressed: () async {
          for (final p in selectedPacks) {
            await notifier.delete(p);
          }
        },
        style: OutlinedButton.styleFrom(foregroundColor: c.success),
        icon: const Icon(Icons.check, size: 18),
        label: Text(context.l10n.ready),
      );
    } else {
      action = FilledButton.tonalIcon(
        key: const Key('voice-add'),
        onPressed: () async {
          // One after the other: Whisper first, so dictation works soonest.
          await notifier.downloadAll(missing);
        },
        icon: Icon(
          received > 0 || error != null
              ? Icons.refresh
              : Icons.download_outlined,
          size: 18,
        ),
        label: Text(
          context.l10n.downloadMb(
            _mb(missing.fold(0, (a, p) => a + p.sizeBytes)),
          ),
        ),
      );
    }
    return SettingsRow(
      key: const Key('voice-download'),
      leading: const Icon(Icons.download_for_offline_outlined),
      title: Text(
        persian
            ? context.l10n.voiceListeningPack
            : '${context.l10n.voiceListeningPack} · ${settings.readingVoice == VoiceModels.supertonic.id ? context.l10n.supertonicSpeakingPack : context.l10n.voiceSpeakingPack}',
      ),
      // The button sits under the title: a long label (French, large text)
      // must not squeeze the tile.
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (error != null) Text(error, style: TextStyle(color: c.warning)),
          const SizedBox(height: AppDesign.xs),
          action,
        ],
      ),
    );
  }
}

/// Whisper base (in the voice pack) or Parakeet v3 (its own download).
/// Parakeet is chosen only once it is downloaded; until then Whisper
/// listens.
class _ListeningModelTile extends ConsumerWidget {
  const _ListeningModelTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final packs = ref.watch(voiceModelsProvider);
    final notifier = ref.read(voiceModelsProvider.notifier);
    const pack = VoiceModels.parakeet;
    final state = packs.of(pack);
    final ready = state.status == VoicePackStatus.ready;
    final parakeet = ready && s.listeningModel == VoiceModels.parakeetSetting;
    final Widget action = switch (state.status) {
      VoicePackStatus.ready => TextButton.icon(
        key: const Key('parakeet-remove'),
        onPressed: () async {
          await notifier.delete(pack);
          await n.update(s.copyWith(listeningModel: ''));
        },
        icon: const Icon(Icons.delete_outline, size: 18),
        label: Text(context.l10n.remove),
      ),
      VoicePackStatus.downloading => OutlinedButton.icon(
        key: const Key('parakeet-pause'),
        onPressed: () => notifier.pause(pack),
        icon: const Icon(Icons.pause, size: 18),
        label: Text('${(state.received * 100 / pack.sizeBytes).round()}%'),
      ),
      VoicePackStatus.unpacking => OutlinedButton(
        onPressed: null,
        child: Text(context.l10n.voiceUnpacking),
      ),
      VoicePackStatus.missing => FilledButton.tonalIcon(
        key: const Key('parakeet-add'),
        onPressed: () async {
          await notifier.download(pack);
          if (ref.read(voiceModelsProvider).of(pack).status ==
              VoicePackStatus.ready) {
            await n.update(
              ref
                  .read(settingsProvider)
                  .copyWith(listeningModel: VoiceModels.parakeetSetting),
            );
          }
        },
        icon: Icon(
          state.received > 0 || state.error != null
              ? Icons.refresh
              : Icons.download_outlined,
          size: 18,
        ),
        label: Text(context.l10n.downloadMb(_mb(pack.sizeBytes))),
      ),
    };
    return SettingsRow(
      key: const Key('listening-model'),
      leading: const Icon(Icons.hearing_outlined),
      title: Text(context.l10n.listeningModelTitle),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            (context.isDesktop
                ? context.l10n.listeningModelHintPc
                : context.l10n.listeningModelHint),
          ),
          const SizedBox(height: AppDesign.xs),
          Wrap(
            spacing: AppDesign.xs,
            runSpacing: AppDesign.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                key: const Key('listening-whisper'),
                label: Text(context.l10n.listeningWhisper),
                selected: !parakeet,
                onSelected: (_) => n.update(s.copyWith(listeningModel: '')),
              ),
              ChoiceChip(
                key: const Key('listening-parakeet'),
                label: Text(context.l10n.listeningParakeet),
                selected: parakeet,
                onSelected: ready
                    ? (_) => n.update(
                        s.copyWith(listeningModel: VoiceModels.parakeetSetting),
                      )
                    : null,
              ),
              action,
            ],
          ),
          if (state.error != null)
            Text(state.error!, style: TextStyle(color: c.warning)),
        ],
      ),
    );
  }
}

/// The Kokoro speaker for the app language, with a sample.
class _VoicePicker extends ConsumerWidget {
  const _VoicePicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final lang = voiceLanguage(s.localeCode);
    final supertonic = s.readingVoice == VoiceModels.supertonic.id;
    final voices = supertonic
        ? [
            for (var sid = 0; sid < 10; sid++)
              KokoroVoice(sid, lang, context.l10n.supertonicSpeaker(sid + 1)),
          ]
        : KokoroVoice.byLanguage[lang]!;
    final current = supertonic
        ? voices[s.supertonicSid.clamp(0, 9)]
        : KokoroVoice.forLanguage(
            lang,
            sid: s.kokoroSid < 0 ? null : s.kokoroSid,
          );
    return SettingsRow(
      key: const Key('kokoro-voice'),
      leading: const Icon(Icons.person_outline),
      title: Text(context.l10n.voicePick),
      subtitle: Wrap(
        spacing: AppDesign.xs,
        children: [
          for (final v in voices)
            ChoiceChip(
              label: Text(v.name),
              selected: v.sid == current.sid,
              onSelected: (_) => n.update(
                supertonic
                    ? s.copyWith(supertonicSid: v.sid)
                    : s.copyWith(kokoroSid: v.sid),
              ),
            ),
        ],
      ),
      trailing: TextButton.icon(
        key: const Key('kokoro-try'),
        onPressed: () => ref
            .read(voiceProvider.notifier)
            .speak(context.l10n.voiceSample, id: 'voice-sample'),
        icon: const Icon(Icons.play_arrow, size: 18),
        label: Text(context.l10n.voiceTry),
      ),
    );
  }
}
