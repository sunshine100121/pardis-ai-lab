import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'package:ondevice_llm/features/zim/zim_caption_cache.dart';
import 'package:ondevice_llm/features/zim/zim_subtitles.dart';
import 'package:ondevice_llm/features/zim/zim_video_runtime.dart';

import 'offline_pdf_native_test.dart' show PdfTestPaths;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('R15 translation preserves cue timecodes and source; missing cue blocks entire batch', () async {
    final originals = [
      ZimSubtitleCue(const Duration(seconds: 1), const Duration(seconds: 3), 'hello'),
      ZimSubtitleCue(const Duration(seconds: 4), const Duration(seconds: 7), 'world'),
    ];
    final converted = await ZimVideoRuntime.translateCueBatch(
      originals,
      (text) async => text == 'hello' ? 'سلام' : 'دنیا',
    );
    expect(converted.map((c) => c.text).toList(), ['سلام', 'دنیا']);
    expect(converted[0].start, originals[0].start);
    expect(converted[1].end, originals[1].end);
    expect(originals[0].text, 'hello');
    await expectLater(
      ZimVideoRuntime.translateCueBatch(
        originals, (text) async => text == 'hello' ? 'سلام' : null),
      throwsStateError,
    );
  });

  test('R15 Persian speech bypasses Qwen only when script is credible', () {
    expect(ZimVideoRuntime.isPersianTranscript('سلام به خانه', 'fa'), true);
    expect(ZimVideoRuntime.isPersianTranscript('سلام به خانه', ''), true);
    expect(ZimVideoRuntime.isPersianTranscript('hello world', ''), false);
    expect(ZimVideoRuntime.isPersianTranscript('سلام', 'en'), false);
    expect(ZimVideoRuntime.isPersianTranscript('', 'fa'), false);
  });

  test('R15 ASR route uses local Persian directly, requires translator for foreign', () async {
    var calls = 0;
    final persian = await ZimVideoRuntime.captionFromRecognition(
      'سلام، این فیلم درباره باغ است', 'fa',
      translateForeign: (_) async {
        calls++;
        return 'نباید استفاده شود';
      },
    );
    expect(persian, contains('باغ'));
    expect(calls, 0);
    await expectLater(
      ZimVideoRuntime.captionFromRecognition('This is a garden', 'en'),
      throwsStateError,
    );
    final translated = await ZimVideoRuntime.captionFromRecognition(
      'This is a garden', 'en',
      translateForeign: (_) async {
        calls++;
        return 'این یک باغ است';
      },
    );
    expect(translated, 'این یک باغ است');
    expect(calls, 1);
    await expectLater(
      ZimVideoRuntime.captionFromRecognition(
        'This is a garden', 'en',
        translateForeign: (_) async => 'English, not Persian',
      ), throwsStateError,
    );
  });

  test('R15 cancellation before/after translation never produces partial captions', () async {
    final lines = [
      ZimSubtitleCue(Duration.zero, const Duration(seconds: 1), 'one'),
      ZimSubtitleCue(const Duration(seconds: 1), const Duration(seconds: 2), 'two'),
    ];
    var stop = false;
    var completed = 0;
    await expectLater(
      ZimVideoRuntime.translateCueBatch(lines, (text) async {
        if (text == 'one') stop = true;
        return 'فارسی';
      }, cancelled: () => stop, progress: (_, __) => completed++),
      throwsStateError,
    );
    expect(completed, 0);
    await expectLater(
      ZimVideoRuntime.translateCueBatch(lines, (_) async => 'فارسی',
          cancelled: () => true),
      throwsStateError,
    );
  });

  test('R15 atomic subtitle cache preserves prior text on cancel and isolates archive revision', () async {
    final folder = await Directory.systemTemp.createTemp('pala-r15-caption-');
    final previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance = PdfTestPaths(folder.path);
    addTearDown(() async {
      PathProviderPlatform.instance = previous;
      await folder.delete(recursive: true);
    });
    const id = 'archive|source|rev1|movie';
    final original = [
      ZimSubtitleCue(Duration.zero, const Duration(seconds: 2), 'سلام'),
    ];
    final revision2 = [
      ZimSubtitleCue(Duration.zero, const Duration(seconds: 2), 'درود'),
    ];
    await ZimCaptionCache.saveAtomic(id, original);
    expect((await ZimCaptionCache.read(id)).single.text, 'سلام');
    await expectLater(
      ZimCaptionCache.saveAtomic(id, revision2, cancelled: () => true),
      throwsStateError,
    );
    expect((await ZimCaptionCache.read(id)).single.text, 'سلام');
    var checks = 0;
    await expectLater(
      ZimCaptionCache.saveAtomic(id, revision2,
        cancelled: () => ++checks >= 2),
      throwsStateError,
    );
    expect(checks, 2);
    expect((await ZimCaptionCache.read(id)).single.text, 'سلام');
    expect((await ZimCaptionCache.read('$id|rev2')), isEmpty);
    final active = await ZimCaptionCache.fileFor(id);
    expect(await File('${active.path}.pending').exists(), false);
    expect(await active.exists(), true);
    expect((await folder.list(recursive: true).where((e) =>
        e is File && e.path.endsWith('.pending')).toList()), isEmpty);
  });
}
