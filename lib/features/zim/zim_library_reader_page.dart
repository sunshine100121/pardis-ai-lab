import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:html/parser.dart' as html;

import '../knowledge/folder_library.dart';
import 'zim_archive.dart';
import 'zim_library_reader.dart';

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

  Widget _articleContent(ZimReaderArticle page) {
    final document = html.parse(page.html);
    final paragraphs = document.querySelectorAll('h1,h2,h3,p,li,blockquote')
        .where((e) => e.text.trim().isNotEmpty).take(500).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(page.entry.title, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        for (final block in paragraphs)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SelectableText(block.text.trim(),
              textDirection: Directionality.of(context),
              style: block.localName?.startsWith('h') == true
                  ? Theme.of(context).textTheme.titleMedium
                  : Theme.of(context).textTheme.bodyLarge),
          ),
        for (final image in page.images.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Image.memory(image.value, fit: BoxFit.contain,
                errorBuilder: (_, __, ___) =>
                    const Text('این تصویر محلی قابل نمایش نیست.')),
          ),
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
