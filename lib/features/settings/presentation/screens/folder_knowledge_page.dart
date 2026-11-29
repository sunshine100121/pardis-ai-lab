import 'dart:convert';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../knowledge/folder_library.dart';
import '../../../knowledge/pdf_index_service.dart';
import '../../../knowledge/pdf_ocr_models.dart';
import '../../../knowledge/ha_read_client.dart';
import '../../../knowledge/offline_knowledge.dart';
import '../../../knowledge/knowledge_read_status.dart';
import '../../../zim/zim_index_service.dart';
import '../../../zim/zim_index_storage.dart';
import '../../../zim/zim_index_overview.dart';
import '../../../zim/zim_index_job_coordinator.dart';
import '../../../zim/zim_library_reader_page.dart';
import '../../../zim/zim_bookshelf_page.dart';

class FolderKnowledgePage extends ConsumerStatefulWidget {
  const FolderKnowledgePage({super.key});
  @override
  ConsumerState<FolderKnowledgePage> createState() =>
      _FolderKnowledgePageState();
}

class _FolderKnowledgePageState extends ConsumerState<FolderKnowledgePage> {
  Map<String, dynamic> _data = {'files': <dynamic>[]};
  int _bytes = 0;
  int _zimTextBytes = 0;
  Map<String, ZimIndexOverviewItem> _overview = {};
  String? _indexingUri;
  ZimIndexOverviewItem? _workingProgress;
  bool _busy = false;
  String? _error;
  String? _indexMessage;
  late final ZimIndexJobCoordinator _indexJob;
  PdfIndexService? _pdfIndexService;
  bool _ocrReady = false;
  final _probe = TextEditingController(text: 'مریخ');
  List<dynamic> _checks = [];
  @override
  void dispose() {
    _indexJob.removeListener(_onIndexJobChanged);
    // Leaving this screen must never stop ZIM indexing.
    _pdfIndexService?.stop();
    _probe.dispose();
    super.dispose();
  }

  void _onIndexJobChanged() {
    if (!mounted) return;
    final wasRunning = _indexingUri != null;
    setState(() {
      _indexMessage = _indexJob.message;
      _indexingUri = _indexJob.running ? _indexJob.uri : null;
      _workingProgress = _indexJob.running && _indexJob.total > 0
          ? ZimIndexOverviewItem(
              ZimIndexStage.paused,
              cursor: _indexJob.cursor,
              total: _indexJob.total,
              skipped: _indexJob.skipped,
            )
          : null;
    });
    if (wasRunning && !_indexJob.running) unawaited(_load());
  }

  Future<void> _indexArchive(String uri) async {
    if (_indexJob.running) return;
    setState(() {
      _busy = true;
      _error = null;
      _indexMessage = null;
    });
    try {
      final storage = await ref.read(zimIndexStorageProvider.future);
      if (!mounted) return;
      if (storage == null) {
        setState(
          () => _indexMessage = 'فضای مناسب برای نمایه‌سازی در دسترس نیست.',
        );
        return;
      }
      final limit = await showDialog<int>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('سقف فضای نمایه'),
          content: const Text(
            'برای فایل نمایه سقف انتخاب کنید. برنامه پیش از هر دسته فضای آزاد کافی برای پایگاه، فایل موقت و ذخیره احتیاطی را بررسی می‌کند. فایل اصلی کپی نمی‌شود.',
          ),
          actions: [
            for (final item in [
              (256, '۲۵۶ MiB'),
              (1024, '۱ GiB'),
              (4096, '۴ GiB'),
              (16384, '۱۶ GiB'),
            ])
              TextButton(
                onPressed: () => Navigator.pop(dialog, item.$1 * 1024 * 1024),
                child: Text(item.$2),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('انصراف'),
            ),
          ],
        ),
      );
      if (!mounted || limit == null) return;
      _indexJob.start(sourceUri: uri, storage: storage, databaseLimit: limit);
    } on StateError catch (e) {
      if (mounted) setState(() => _indexMessage = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _indexMessage =
            'نمایه‌سازی شروع نشد؛ منابع و فضای ذخیره را بررسی کنید.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _indexPdf(String uri) async {
    setState(() {
      _busy = true;
      _error = null;
      _indexMessage = 'نمایه PDF آماده می‌شود؛ فایل اصلی تغییر نمی‌کند.';
    });
    try {
      final storage = await ref.read(zimIndexStorageProvider.future);
      if (!mounted) return;
      if (storage == null) {
        setState(() => _indexMessage = 'فضای امن ذخیره نمایه در دسترس نیست.');
        return;
      }
      final service = PdfIndexService(
        ref.read(folderLibraryProvider),
        storage.withDatabaseLimit(256 * 1024 * 1024),
      );
      setState(() => _pdfIndexService = service);
      final result = await service.run(
        uri: uri,
        allowed: () => mounted,
        enableOcr: _ocrReady,
        onProgress: (page, total) {
          if (mounted) {
            setState(() => _indexMessage = 'نمایه PDF: $page از $total صفحه');
          }
        },
      );
      if (mounted) {
        setState(
          () => _indexMessage = result.cancelled
              ? 'نمایه متوقف شد؛ ادامه از صفحه ${result.scanned + 1} ممکن است.'
              : 'نمایه PDF آماده شد: ${result.total} صفحه. '
                    '${result.needsOcr} صفحه بدون متن، نیازمند OCR است.',
        );
      }
    } on StateError catch (error) {
      if (mounted) setState(() => _indexMessage = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _indexMessage =
              'نمایه PDF کامل نشد؛ دسترسی، فایل و فضای حافظه را بررسی کنید.',
        );
      }
    } finally {
      _pdfIndexService = null;
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _prepareOcr() async {
    setState(() {
      _busy = true;
      _indexMessage = 'آماده‌سازی یک‌باره OCR فارسی و انگلیسی...';
    });
    try {
      var lastShown = 0;
      await PdfOcrModels.prepare(
        onProgress: (lang, received, total) {
          if (!mounted ||
              received - lastShown < 256 * 1024 && received != total)
            return;
          lastShown = received;
          setState(
            () => _indexMessage =
                'دریافت مدل OCR $lang: $received از $total بایت',
          );
        },
      );
      if (mounted) {
        setState(() {
          _ocrReady = true;
          _indexMessage = 'OCR آفلاین آماده شد؛ با آیکون هر PDF صفحات اسکن‌شده را نمایه کنید.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _indexMessage = 'آماده‌سازی OCR تأیید نشد؛ اینترنت یا یکپارچگی مدل را بررسی کنید.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _indexJob = ref.read(zimIndexJobProvider);
    _indexingUri = _indexJob.running ? _indexJob.uri : null;
    _indexMessage = _indexJob.message;
    if (_indexJob.running && _indexJob.total > 0) {
      _workingProgress = ZimIndexOverviewItem(
        ZimIndexStage.paused,
        cursor: _indexJob.cursor,
        total: _indexJob.total,
        skipped: _indexJob.skipped,
      );
    }
    _indexJob.addListener(_onIndexJobChanged);
    _load();
    // OCR is optional. An unavailable storage plugin or OCR directory must
    // not break the knowledge page or conceal the ZIM index status.
    PdfOcrModels.ready().then((ready) {
      if (mounted) setState(() => _ocrReady = ready);
    }).catchError((Object _) {
      if (mounted) setState(() => _ocrReady = false);
    });
  }

  Future<void> _load() async {
    final library = ref.read(folderLibraryProvider);
    final value = await library.state();
    final bytes = await library.indexBytes();
    final storage = await ref.read(zimIndexStorageProvider.future);
    var textBytes = 0;
    try {
      if (storage != null && await File(storage.indexPath).exists()) {
        textBytes = await File(storage.indexPath).length();
      }
    } catch (_) { /* Show unknown as zero until storage becomes readable. */ }
    final overview = await ZimIndexOverview.read(library, storage);
    final raw = (await SharedPreferences.getInstance()).getString(
      FolderLibrary.diagnosticsKey,
    );
    if (mounted)
      setState(() {
        _data = value;
        _bytes = bytes;
        _zimTextBytes = textBytes;
        _overview = overview;
        _checks = raw == null ? [] : jsonDecode(raw) as List;
      });
  }

  Future<void> _checkArticle() async {
    if (_probe.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final report = await ref
          .read(folderLibraryProvider)
          .searchDetailed(_probe.text.trim());
      if (mounted) setState(() => _checks = report.checks);
    } catch (_) {
      if (mounted)
        setState(
          () => _checks = [
            {'file': 'پوشه دانش', 'stage': 'access', 'code': 'access'},
          ],
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh(bool pick) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(folderLibraryProvider).refresh(pick: pick);
      await _load();
    } catch (_) {
      if (mounted)
        setState(
          () => _error = 'پوشه خوانده نشد؛ دسترسی یا محدودیت حجم/تعداد منابع را بررسی کنید.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _sourceStatus(
    Map<dynamic, dynamic> file,
    Map<(Object?, Object?, Object?), int> counts,
    Set<(Object?, Object?, Object?)> verified,
  ) {
    final key = (file['name'], file['size'], file['modified']);
    if (file['enabled'] == true && counts[key] == 1 && verified.contains(key)) {
      return 'آخرین آزمایش، بازیابی مقاله را تأیید کرد';
    }
    return '${file['status']}';
  }

  @override
  Widget build(BuildContext context) {
    final files = (_data['files'] as List).whereType<Map>().toList();
    final counts = <(Object?, Object?, Object?), int>{};
    for (final file in files) {
      final key = (file['name'], file['size'], file['modified']);
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final verified = <(Object?, Object?, Object?)>{
      for (final check in _checks.whereType<Map>())
        if (check['code'] == 'found')
          (check['file'], check['fileSize'], check['fileModified']),
    };
    return Scaffold(
      appBar: AppBar(title: const Text('پوشه دانش')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'پوشه موجود AI Knowledge را یک‌بار انتخاب کنید. مدل GGUF وارد نمایه نمی‌شود و فایل اصلی تغییر نمی‌کند.',
          ),
          FilledButton.icon(
            key: const ValueKey('open-encyclopedia-bookshelf'),
            icon: const Icon(Icons.menu_book),
            label: const Text('کتابخانه دانشنامه‌ها'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ZimBookshelfPage(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            children: [
              FilledButton(
                onPressed: _busy || _indexJob.running ? null : () => _refresh(true),
                child: const Text('انتخاب پوشه دانش'),
              ),
              OutlinedButton(
                onPressed: _busy || _indexJob.running ? null : () => _refresh(false),
                child: const Text('بازخوانی منابع'),
              ),
              OutlinedButton(
                onPressed: _busy || _ocrReady ? null : _prepareOcr,
                child: Text(
                  _ocrReady
                      ? 'OCR آفلاین آماده است'
                      : 'آماده‌سازی OCR فارسی (یک‌بار با اینترنت)',
                ),
              ),
            ],
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) Text(_error!),
          if (_indexMessage != null) Text(_indexMessage!),
          if (_indexJob.running || _pdfIndexService != null)
            TextButton(
              onPressed: () {
                _indexJob.stop();
                _pdfIndexService?.stop();
              },
              child: const Text('توقف نمایه‌سازی'),
            ),
          Text(
            'حجم نمایه سبکِ پوشه: $_bytes بایت از ${FolderLibrary.maxIndexBytes}',
          ),
          Text('حجم نمایه متن دانشنامه‌ها: $_zimTextBytes بایت'),
          const Text(
            'کنار هر PDF آیکون نمایه را بزنید. نمایه‌سازی قابل توقف و ادامه است. '
            'برای خواندن صفحه‌های اسکن‌شده، OCR فارسی را یک‌بار آماده کنید؛ '
            'سپس همان آیکون PDF را مجدداً بزنید تا صفحه‌های تصویری خوانده شوند.',
          ),
          const Text(
            'نمایه‌سازی متن دانشنامه با انتخاب شما انجام می‌شود و فایل اصلی را کپی نمی‌کند. سقف فضای پایگاه انتخابی است؛ ممکن است نمایه ناتمام بماند یا برخی مقاله‌ها رد شوند.',
          ),
          for (final f in files)
            Builder(
              builder: (context) {
                final isZim = (f['name'] as String).toLowerCase().endsWith(
                  '.zim',
                );
                final id = FolderLibrary.sourceId(f['uri'] as String);
                final progress =
                    _indexingUri == f['uri'] && _workingProgress != null
                    ? _workingProgress!
                    : _overview[id] ?? ZimIndexOverview.notStarted;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      title: Text(f['name'] as String),
                      secondary:
                          (f['name'] as String).toLowerCase().endsWith('.zim')
                          ? IconButton(
                              key: ValueKey(
                                'index-${FolderLibrary.sourceId(f['uri'] as String)}',
                              ),
                              tooltip: 'نمایه‌سازی متن دانشنامه',
                              icon: const Icon(Icons.manage_search),
                              onPressed: _busy || _indexJob.running || f['enabled'] != true
                                  ? null
                                  : () => _indexArchive(f['uri'] as String),
                            )
                          : (f['name'] as String).toLowerCase().endsWith('.pdf')
                          ? IconButton(
                              key: ValueKey(
                                'pdf-index-${FolderLibrary.sourceId(f['uri'] as String)}',
                              ),
                              tooltip: 'نمایه‌سازی همه صفحات PDF',
                              icon: const Icon(Icons.text_snippet_outlined),
                              onPressed: _busy || _indexJob.running || f['enabled'] != true
                                  ? null
                                  : () => _indexPdf(f['uri'] as String),
                            )
                          : null,
                      subtitle: Text(
                        '${_sourceStatus(f, counts, verified)} · ${f['size']} بایت',
                      ),
                      value: f['enabled'] == true,
                      onChanged: _busy || _indexJob.running
                          ? null
                          : (v) async {
                              await ref
                                  .read(folderLibraryProvider)
                                  .setEnabled(f['uri'] as String, v);
                              await _load();
                            },
                    ),
                    if (isZim && f['enabled'] == true)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: 16, end: 16, bottom: 8,
                        ),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: OutlinedButton.icon(
                            key: ValueKey('read-${FolderLibrary.sourceId(f['uri'] as String)}'),
                            icon: const Icon(Icons.menu_book_outlined),
                            label: const Text('مطالعه دانشنامه'),
                            onPressed: _busy ? null : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ZimLibraryReaderPage(
                                  sourceUri: f['uri'] as String,
                                  sourceName: f['name'] as String,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (isZim)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: 16,
                          end: 16,
                          bottom: 12,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (progress.completed)
                                  const Icon(
                                    Icons.check_circle,
                                    color: Colors.green,
                                    size: 20,
                                    key: ValueKey('zim-index-complete'),
                                  )
                                else if (_indexingUri == f['uri'])
                                  const Icon(Icons.sync, size: 20)
                                else
                                  const Icon(Icons.info_outline, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _indexingUri == f['uri']
                                        ? 'در حال نمایه‌سازی'
                                        : progress.label,
                                  ),
                                ),
                                Text(
                                  '${progress.percent}٪',
                                  key: ValueKey('zim-index-percent-$id'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            LinearProgressIndicator(
                              key: ValueKey('zim-index-progress-$id'),
                              value: progress.total <= 0
                                  ? 0
                                  : progress.cursor / progress.total,
                            ),
                            if (progress.total > 0)
                              Text(
                                '${progress.cursor} از ${progress.total} مدخل · '
                                'ردشده: ${progress.skipped}',
                              ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ExpansionTile(
            title: const Text('پیشرفته'),
            children: [
              const Text(
                'بررسی فقط‌خواندنی ZIM: فقط عنوان و مقالهٔ انتخاب‌شده خوانده می‌شوند؛ فایل کپی یا تغییر نمی‌کند و مدل اجرا نمی‌شود.',
              ),
              TextField(
                controller: _probe,
                decoration: const InputDecoration(
                  labelText: 'عنوان یا پرسش برای بررسی دانشنامه',
                ),
              ),
              TextButton(
                onPressed: _busy ? null : _checkArticle,
                child: const Text('بررسی خواندن مقاله'),
              ),
              KnowledgeReadStatus(
                report: {'checks': _checks},
                showSummary: false,
              ),
              SelectableText(
                _data['tree']?.toString() ?? 'هنوز پوشه انتخاب نشده است',
              ),
              const Text(
                'یک مجوز فقط‌خواندنی پوشه؛ جابه‌جایی یا تغییر فایل نیازمند بازخوانی است. سقف ۸ MiB برای منابع غیر PDF باقی است. نمایه PDF مستقل است؛ OCR تصویری هنوز فعال نشده است.',
              ),
              ListTile(
                title: const Text('Home Assistant · فقط خواندن'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const HaReadSettingsPage(),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class HaReadSettingsPage extends StatefulWidget {
  const HaReadSettingsPage({super.key});
  @override
  State<HaReadSettingsPage> createState() => _HaReadSettingsPageState();
}

class _HaReadSettingsPageState extends State<HaReadSettingsPage> {
  final _base = TextEditingController(),
      _entities = TextEditingController(),
      _token = TextEditingController();
  bool _enabled = false, _doctorEnabled = false, _ack = false, _saving = false;
  String? _status;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final raw = (await SharedPreferences.getInstance()).getString(
      OfflineKnowledge.configKey,
    );
    if (!mounted || raw == null) return;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    _base.text = data['base'] as String;
    _entities.text = (data['entities'] as Map).entries
        .map((e) => '${e.key}=${e.value}')
        .join('\n');
    setState(() {
      _enabled = data['enabled'] == true;
      _doctorEnabled = data['doctorEnabled'] == true;
    });
  }

  @override
  void dispose() {
    _base.dispose();
    _entities.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      if (!_ack)
        throw const FormatException('محدودیت اختیار توکن را تأیید کنید.');
      final map = <String, String>{};
      for (final line
          in _entities.text.split('\n').where((s) => s.trim().isNotEmpty)) {
        final at = line.indexOf('=');
        if (at < 1 || line.substring(at + 1).trim().length < 3)
          throw const FormatException(
            'هر حسگر باید نام فارسی حداقل سه‌حرفی داشته باشد.',
          );
        map[line.substring(0, at).trim()] = line.substring(at + 1).trim();
      }
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(OfflineKnowledge.configKey);
      final base = Uri.parse(_base.text.trim());
      HaReadClient.checkTokenOrigin(
        saved == null ? null : (jsonDecode(saved) as Map)['base'] as String?,
        base,
        _token.text.trim(),
      );
      final previous = await OfflineKnowledge.secure.read(
        key: OfflineKnowledge.tokenKey,
      );
      final token = _token.text.trim().isEmpty
          ? previous ?? ''
          : _token.text.trim();
      HaReadClient(base: base, token: token, entities: map.keys.toSet());
      await OfflineKnowledge.secure.write(
        key: OfflineKnowledge.tokenKey,
        value: token,
      );
      await (await SharedPreferences.getInstance()).setString(
        OfflineKnowledge.configKey,
        jsonEncode({
          'base': base.toString(),
          'entities': map,
          'enabled': _enabled,
          'doctorEnabled': _enabled && _doctorEnabled,
        }),
      );
      _token.clear();
      if (mounted)
        setState(
          () => _status =
              'ذخیره شد؛ درخواست شبکه فقط هنگام پرسش مرتبط انجام می‌شود.',
        );
    } catch (e) {
      if (mounted)
        setState(
          () => _status = e is FormatException
              ? e.message
              : 'ذخیره امن اتصال ممکن نشد.',
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Home Assistant · خواندنی')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'این برنامه فقط GET انجام می‌دهد. با فعال‌سازی HA Doctor، نسخه Core، لاگ و چند حسگر مجاز هنگام درخواست بررسی می‌شوند. توکن HA ذاتاً فقط‌خواندنی نیست؛ از حساب اختصاصی غیرمدیر با حداقل اختیار موجود استفاده کنید. توکن مدیر را وارد نکنید. HTTP محلی رمزگذاری ندارد؛ در شبکه نامطمئن از HTTPS معتبر استفاده کنید. هیچ تنظیم HA خودکار تغییر نمی‌کند.',
        ),
        TextField(
          controller: _base,
          decoration: const InputDecoration(
            labelText: 'نشانی LAN با IP ثابت؛ مانند http://192.168.1.2:8123',
          ),
        ),
        TextField(
          controller: _entities,
          maxLines: 5,
          decoration: const InputDecoration(
            labelText: 'حسگرهای مجاز؛ هر خط sensor.example=دمای باغ',
          ),
        ),
        TextField(
          controller: _token,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(
            labelText: 'توکن؛ خالی یعنی حفظ مقدار قبلی',
          ),
        ),
        SwitchListTile(
          title: const Text('خواندن هنگام پرسش'),
          value: _enabled,
          onChanged: _saving ? null : (v) => setState(() => _enabled = v),
        ),
        SwitchListTile(
          title: const Text('بررسی فقط‌خواندنی سلامت سیستم'),
          subtitle: const Text(
            'HA Doctor فقط هنگام درخواست، نسخه‌ها، سلامت پیکربندی Integrationها، منابع و بکاپ‌ها را بررسی می‌کند. فهرست وضعیت موجودیت‌ها موقتاً در تبلت پردازش می‌شود؛ اطلاعات خام خصوصی گزارش یا اینترنتی نمی‌شوند. تعمیر خودکار ندارد.',
          ),
          value: _doctorEnabled,
          onChanged: _saving ? null : (v) => setState(() => _doctorEnabled = v),
        ),
        CheckboxListTile(
          title: const Text(
            'می‌دانم محدودیت GET در برنامه، اختیار سرورِ توکن را کاهش نمی‌دهد.',
          ),
          value: _ack,
          onChanged: _saving ? null : (v) => setState(() => _ack = v == true),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('ذخیره اتصال'),
        ),
        const Text(
          'نام فارسی حسگر را در پرسش بیاورید. «تاریخچه دمای باغ» فقط یک ساعت اخیر را می‌خواند. داده پنج‌دقیقه‌ای یا دوره نگهداری Recorder مفروض نیست. HA Doctor فقط پیشنهاد می‌دهد.',
        ),
        if (_status != null) Text(_status!),
      ],
    ),
  );
}
