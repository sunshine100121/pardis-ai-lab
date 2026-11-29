import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:html/parser.dart' as html;

import '../knowledge/folder_library.dart';
import 'zim_archive.dart';
import 'zim_library_reader.dart';
import 'zim_video_page.dart';
import 'zim_video_selection.dart';

/// R14: owner-opened encyclopedia reading, never asks or starts Qwen.
/// Text/links/images always come from the same permitted local SAF archive.
class ZimLibraryReaderPage extends ConsumerStatefulWidget {
  const ZimLibraryReaderPage({
    super.key,
    required this.sourceUri,
    required this.sourceName,
  });
  final String sourceUri, sourceName;

  @override
  ConsumerState<ZimLibraryReaderPage> createState() =>
      _ZimLibraryReaderPageState();
}

class _ZimLibraryReaderPageState
    extends ConsumerState<ZimLibraryReaderPage> {
  ZimLibraryReader? _reader;
  String? _identity, _problem, _last;
  String? _sourceVersion;
  ZimReaderArticle? _article;
  List<ZimEntry> _titles = [];
  List<String> _bookmarks = [];
  final _history = <int>[];
  int _nextOffset = 0;
  bool _hasMore = false, _working = true, _searching = false;
  double _fontScale = 1.0;
  bool _showImages = true;
  bool _findInArticle = false;
  String _findText = '';
  final _sectionKeys = <int, GlobalKey>{};
  final _query = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _openLibrary();
  }

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    final reader = _reader;
    if (reader != null) { reader.close(); }
    super.dispose();
  }

  Future<bool> _authorized() async {
    final library = ref.read(folderLibraryProvider);
    final state = await library.state();
    final rows = (state['files'] as List).whereType<Map>().where(
      (f) => f['uri'] == widget.sourceUri &&
          f['enabled'] == true &&
          f['name'] == widget.sourceName &&
          widget.sourceName.toLowerCase().endsWith('.zim'),
    ).toList();
    if (rows.length != 1) return false;
    final row = rows.single;
    final version = '${row['size']}:${row['modified']}';
    if (_sourceVersion != null && version != _sourceVersion) return false;
    final live = await library.access.list();
    final matches = live.files.where((f) =>
        f.uri == widget.sourceUri &&
        f.name == widget.sourceName &&
        f.size == row['size'] &&
        f.modified == row['modified']).toList();
    if (matches.length != 1) return false;
    _sourceVersion ??= version;
    return true;
  }

  Future<void> _openLibrary() async {
    try {
      if (!await _authorized()) throw StateError('منبع در پوشه دانش فعال یا معتبر نیست.');
      final reader = ZimLibraryReader(widget.sourceUri,
          openSource: ref.read(folderLibraryProvider).access.open);
      final archive = await reader.archive;
      if (!await _authorized()) {
        await reader.close();
        throw StateError('منبع تغییر کرده است.');
      }
      final progress = await ZimReaderProgress.read(
          widget.sourceUri, archive.identity);
      final page = await reader.titles();
      if (!mounted) { await reader.close(); return; }
      setState(() {
        _reader = reader;
        _identity = archive.identity;
        _bookmarks = progress.bookmarks;
        _last = progress.last;
        _titles = page.entries;
        _nextOffset = page.next;
        _hasMore = page.hasMore;
        _working = false;
      });
    } catch (_) {
      if (mounted) setState(() {
        _problem = 'دانشنامه باز نشد. دسترسی پوشه یا سالم‌بودن فایل را بررسی کنید.';
        _working = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_working || !_hasMore || _reader == null) return;
    setState(() => _working = true);
    try {
      if (!await _authorized()) throw StateError('Source changed');
      final page = await _reader!.titles(offset: _nextOffset);
      if (!mounted) return;
      setState(() {
        _titles = [..._titles, ...page.entries];
        _nextOffset = page.next;
        _hasMore = page.hasMore;
      });
    } catch (_) {
      if (mounted) setState(() => _problem = 'منبع تغییر کرده یا خوانده نشد.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _search() async {
    if (_reader == null || _working) return;
    setState(() => _working = true);
    try {
      if (!await _authorized()) throw StateError('Source changed');
      final query = _query.text.trim();
      final matches = query.isEmpty
          ? await _reader!.titles()
          : (entries: await _reader!.searchTitles(query), next: 0,
              hasMore: false);
      if (!mounted) return;
      setState(() {
        _titles = matches.entries;
        _nextOffset = matches.next;
        _hasMore = matches.hasMore;
        _searching = query.isNotEmpty;
      });
    } catch (_) {
      if (mounted) setState(() => _problem = 'جست‌وجوی محلی انجام نشد.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _openEntry(ZimEntry entry, {bool push = true}) async {
    if (_reader == null || _working) return;
    setState(() => _working = true);
    try {
      if (!await _authorized()) throw StateError('Source changed');
      final page = await _reader!.openEntry(entry);
      if (!await _authorized()) throw StateError('Source changed');
      if (!mounted || page == null) {
        if (mounted) setState(() => _problem = 'این مدخل مقاله قابل‌مطالعه‌ای ندارد.');
        return;
      }
      final previous = _article;
      setState(() {
        if (push && previous != null) {
          _history.add(previous.entry.index);
          if (_history.length > 30) _history.removeAt(0);
        }
        _article = page;
        _findText = '';
        _sectionKeys.clear();
        _problem = null;
        _last = page.entry.title;
      });
      await _saveProgress();
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } catch (_) {
      if (mounted) setState(() => _problem = 'مقاله یا مجوز دانشنامه تغییر کرده است.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _follow(String href) async {
    final from = _article;
    if (_reader == null || from == null || _working) return;
    setState(() => _working = true);
    try {
      if (!await _authorized()) throw StateError('Source changed');
      final next = await _reader!.follow(from.entry, href);
      if (!await _authorized()) throw StateError('Source changed');
      if (!mounted || next == null) {
        if (mounted) setState(() => _problem = 'این پیوند مقاله محلی قابل‌بازیابی ندارد.');
        return;
      }
      setState(() {
        _history.add(from.entry.index);
        if (_history.length > 30) _history.removeAt(0);
        _article = next;
        _findText = '';
        _sectionKeys.clear();
        _last = next.entry.title;
        _problem = null;
      });
      await _saveProgress();
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } catch (_) {
      if (mounted) setState(() => _problem = 'پیوند محلی خوانده نشد.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _backArticle() async {
    if (_working) return;
    if (_history.isNotEmpty) {
      final last = _history.removeLast();
      final entry = await (await _reader!.archive).entry(last);
      await _openEntry(entry, push: false);
    } else {
      setState(() => _article = null);
    }
  }

  Future<void> _saveProgress() async {
    final id = _identity;
    if (id != null) {
      await ZimReaderProgress.save(widget.sourceUri, id,
          bookmarks: _bookmarks, last: _last);
    }
  }

  Future<void> _toggleBookmark() async {
    final title = _article?.entry.title;
    if (title == null) return;
    setState(() {
      if (_bookmarks.contains(title)) {
        _bookmarks.remove(title);
      } else {
        _bookmarks.add(title);
      }
    });
    await _saveProgress();
  }

  Future<void> _playLocalMovie(
    ZimReaderArticle page,
    ZimVideoCandidate candidate,
  ) async {
    if (_reader == null || _working) return;
    setState(() => _working = true);
    var transferred = false;
    // The chosen video is copied only after a deliberate tap, and deleted
    // when the player exits or if authorization changes during extraction.
    try {
      if (!await _authorized()) throw StateError('Source changed');
      final video = await _reader!.openVideo(page, candidate,
          cancelled: () => !mounted);
      if (video == null) {
        if (mounted) setState(() => _problem =
            'این فیلم داخل دانشنامه پیدا نشد یا حجم آن پشتیبانی نمی‌شود.');
        return;
      }
      try {
        if (!mounted || !await _authorized()) {
          throw StateError('Source changed');
        }
        transferred = true;
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => ZimMovieScreen(
            video: video,
            title: candidate.caption,
            identity: '${_identity ?? ''}|${page.entry.index}|'
                '${candidate.reference}|${video.revision}',
          )),
        );
      } finally {
        if (!transferred && await video.file.exists()) {
          await video.file.delete();
        }
      }
    } catch (_) {
      if (mounted) setState(() => _problem =
          'پخش فیلم محلی ممکن نشد. مجوز فایل یا قالب ویدئو را بررسی کنید.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Widget _articleContent(ZimReaderArticle page) {
    final document = html.parse(page.html);
    final paragraphs = document.querySelectorAll('h1,h2,h3,p,li,blockquote')
        .where((e) => e.text.trim().isNotEmpty).take(500).toList();
    final sections = <({int index, String title})>[
      for (var i = 0; i < paragraphs.length; i++)
        if (paragraphs[i].localName?.startsWith('h') == true)
          (index: i, title: paragraphs[i].text.trim()),
    ];
    final needle = _findText.trim().toLowerCase();
    final matchCount = needle.isEmpty
        ? 0
        : paragraphs.where(
            (block) => block.text.toLowerCase().contains(needle),
          ).length;
    final highlightColor = Theme.of(context).colorScheme.tertiaryContainer;
    Widget highlighted(String content, TextStyle? style) {
      if (needle.isEmpty) {
        return SelectableText(content,
            textDirection: Directionality.of(context), style: style);
      }
      final spans = <TextSpan>[];
      var from = 0;
      final lower = content.toLowerCase();
      while (from < content.length) {
        final at = lower.indexOf(needle, from);
        if (at < 0) {
          spans.add(TextSpan(text: content.substring(from)));
          break;
        }
        if (at > from) {
          spans.add(TextSpan(text: content.substring(from, at)));
        }
        spans.add(TextSpan(text: content.substring(at, at + needle.length),
          style: TextStyle(backgroundColor: highlightColor)));
        from = at + needle.length;
      }
      return SelectableText.rich(TextSpan(children: spans),
          textDirection: Directionality.of(context), style: style);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(page.entry.title, style: Theme.of(context).textTheme.headlineSmall),
        if (_findInArticle) ...[
          TextField(
            key: const ValueKey('reader-find-in-article'),
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'یافتن در متن مقاله', prefixIcon: Icon(Icons.search)),
            onChanged: (value) => setState(() => _findText = value),
          ),
          Text(needle.isEmpty ? 'عبارت موردنظر را وارد کنید.'
              : '$matchCount بخش دارای این عبارت است.'),
        ],
        if (sections.length > 1)
          ExpansionTile(
            key: const ValueKey('reader-contents'),
            title: const Text('فهرست بخش‌های مقاله'),
            children: [
              for (final section in sections.take(60))
                ListTile(
                  dense: true,
                  title: Text(section.title, maxLines: 2),
                  onTap: () {
                    final ctx = _sectionKeys[section.index]?.currentContext;
                    if (ctx != null) {
                      Scrollable.ensureVisible(ctx,
                        duration: const Duration(milliseconds: 250),
                        alignment: 0.08);
                    }
                  },
                ),
            ],
          ),
        const SizedBox(height: 12),
        for (var i = 0; i < paragraphs.length; i++)
          Padding(
            key: paragraphs[i].localName?.startsWith('h') == true
                ? _sectionKeys.putIfAbsent(i, () => GlobalKey())
                : null,
            padding: const EdgeInsets.only(bottom: 10),
            child: highlighted(paragraphs[i].text.trim(),
              (paragraphs[i].localName?.startsWith('h') == true
                  ? Theme.of(context).textTheme.titleMedium
                  : Theme.of(context).textTheme.bodyLarge)
                ?.copyWith(fontSize: (paragraphs[i].localName?.startsWith('h') == true
                    ? 19.0 : 16.0) * _fontScale,
                  height: 1.7)),
          ),
        if (_showImages) for (final image in page.images.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Image.memory(image.value, fit: BoxFit.contain,
                errorBuilder: (_, __, ___) =>
                    const Text('این تصویر محلی قابل نمایش نیست.')),
          ),
        if (page.videos.isNotEmpty) ...[
          const Divider(),
          Text('فیلم‌های داخل این دانشنامه',
              style: Theme.of(context).textTheme.titleMedium),
          const Text('ویدئو از همین ZIM خوانده می‌شود و نیازی به اینترنت ندارد.'),
          for (final video in page.videos)
            ListTile(
              key: ValueKey('local-movie-${video.reference}'),
              leading: const Icon(Icons.play_circle_outline),
              title: Text(video.caption),
              subtitle: Text(video.subtitleReference == null
                  ? 'زیرنویس آماده ندارد'
                  : 'دارای مسیر زیرنویس محلی (اعتبار هنگام پخش بررسی می‌شود)'),
              onTap: _working ? null : () => _playLocalMovie(page, video),
            ),
        ] else if (page.referencedVideoCount > 0) ...[
          const Divider(),
          const Text('در این مقاله پیوند ویدئو دیده شد، اما فیلم داخلی '
              'قابل‌تأییدی در ZIM پیدا نشد؛ ممکن است فقط لینک آنلاین باشد.'),
        ],
        if (page.onlineVideoCount > 0) ...[
          const Divider(),
          Text('فیلم اینترنتی: ${page.onlineVideoCount} پیوند',
            style: Theme.of(context).textTheme.titleMedium),
          const Text('این پیوندها به فایل ویدئویی داخل دانشنامه '
              'اشاره نمی‌کنند؛ بدون اینترنت قابل پخش نیستند. '
              'PALA هیچ دانلود خودکاری انجام نمی‌دهد.'),
        ],
        if (page.links.isNotEmpty) ...[
          const Divider(),
          Text('پیوندهای داخل دانشنامه',
              style: Theme.of(context).textTheme.titleMedium),
          for (final link in page.links)
            ListTile(
              dense: true,
              leading: const Icon(Icons.link),
              title: Text(link.label, maxLines: 2,
                  overflow: TextOverflow.ellipsis),
              onTap: _working ? null : () => _follow(link.href),
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final article = _article;
    return PopScope(
      canPop: article == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _article != null) _backArticle();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(article?.entry.title ?? widget.sourceName),
          leading: article == null ? null : IconButton(
            tooltip: 'بازگشت',
            icon: const Icon(Icons.arrow_back),
            onPressed: _backArticle,
          ),
          actions: [
            if (article != null) ...[
              IconButton(
                tooltip: _findInArticle
                    ? 'بستن جست‌وجوی مقاله' : 'جست‌وجو در مقاله',
                icon: const Icon(Icons.find_in_page_outlined),
                onPressed: () => setState(() {
                  _findInArticle = !_findInArticle;
                  if (!_findInArticle) _findText = '';
                }),
              ),
              IconButton(
                tooltip: _showImages ? 'پنهان‌کردن تصاویر' : 'نمایش تصاویر',
                icon: Icon(_showImages
                    ? Icons.image_outlined : Icons.hide_image_outlined),
                onPressed: () => setState(() => _showImages = !_showImages),
              ),
              PopupMenuButton<double>(
                tooltip: 'اندازه نوشته',
                icon: const Icon(Icons.text_fields),
                onSelected: (scale) => setState(() => _fontScale = scale),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 0.9, child: Text('نوشته کوچک')),
                  PopupMenuItem(value: 1.0, child: Text('نوشته معمولی')),
                  PopupMenuItem(value: 1.2, child: Text('نوشته بزرگ')),
                  PopupMenuItem(value: 1.4, child: Text('نوشته خیلی بزرگ')),
                ],
              ),
            ],
            if (article != null)
              IconButton(
                tooltip: 'نشانک',
                icon: Icon(_bookmarks.contains(article.entry.title)
                    ? Icons.bookmark : Icons.bookmark_border),
                onPressed: _toggleBookmark,
              ),
          ],
        ),
        body: Column(children: [
          if (_problem != null)
            Padding(padding: const EdgeInsets.all(12),
                child: Text(_problem!, key: const ValueKey('reader-error'))),
          if (_working) const LinearProgressIndicator(),
          Expanded(child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.all(16),
            children: article != null ? [_articleContent(article)] : [
              const Text('مطالعه مستقیم و کاملاً آفلاین؛ بدون استفاده از Qwen'),
              const SizedBox(height: 12),
              TextField(
                controller: _query,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  labelText: 'جست‌وجوی عنوان مقاله',
                  suffixIcon: IconButton(
                    tooltip: 'جست‌وجو',
                    icon: const Icon(Icons.search), onPressed: _search),
                ),
                onSubmitted: (_) => _search(),
              ),
              if (_last != null)
                ListTile(
                  key: const ValueKey('reader-resume'),
                  leading: const Icon(Icons.history),
                  title: Text('ادامه مطالعه: $_last'),
                  onTap: () async {
                    final e = await _reader?.find(_last!);
                    if (e != null) await _openEntry(e);
                  },
                ),
              if (_bookmarks.isNotEmpty) ...[
                const Text('نشانک‌ها'),
                for (final title in _bookmarks)
                  ListTile(
                    leading: const Icon(Icons.bookmark),
                    title: Text(title),
                    onTap: () async {
                      final e = await _reader?.find(title);
                      if (e != null) await _openEntry(e);
                    },
                  ),
              ],
              const Divider(),
              Text(_searching ? 'نتایج جست‌وجوی عنوان' : 'فهرست مقاله‌ها'),
              for (final entry in _titles)
                ListTile(
                  key: ValueKey('article-${entry.index}'),
                  title: Text(entry.title),
                  onTap: () => _openEntry(entry),
                ),
              if (_titles.isEmpty && !_working)
                const Text('مقاله‌ای با این عنوان پیدا نشد.'),
              if (_hasMore)
                TextButton(
                  onPressed: _working ? null : _loadMore,
                  child: const Text('نمایش مقاله‌های بیشتر'),
                ),
            ],
          )),
        ]),
      ),
    );
  }
}
