import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:html/parser.dart' as html;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../knowledge/folder_library.dart';
import 'zim_archive.dart';
import 'zim_source.dart';
import 'zim_local_video.dart';
import 'zim_video_selection.dart';
import 'zim_subtitles.dart';

/// R14: fully offline and read-only Kiwix-like article browsing.
class ZimReaderArticle {
  const ZimReaderArticle(this.entry, this.html, this.images, this.links,
      {this.videos = const [], this.referencedVideoCount = 0,
      this.onlineVideoCount = 0});
  final ZimEntry entry;
  final String html;
  final Map<String, Uint8List> images;
  final List<({String label, String href})> links;
  /// Only videos verified as actual MIME-matching members of this ZIM.
  final List<ZimVideoCandidate> videos;
  final int referencedVideoCount;
  final int onlineVideoCount;
}

class ZimLibraryReader {
  final String uri;
  final Future<ZimSource> Function(String)? openSource;
  ZimArchive? _archive;
  bool _closed = false;
  ZimLibraryReader(this.uri, {this.openSource});

  Future<ZimArchive> get archive async {
    if (_closed) throw StateError('Reader is closed');
    return _archive ??= await ZimArchive.open(
      uri,
      openSource: openSource,
      clusterByteLimit: 16 * 1024 * 1024,
      cacheByteLimit: 8 * 1024 * 1024,
    );
  }

  /// Page is an offset into the title ordered list, not a full RAM copy.
  Future<({List<ZimEntry> entries, int next, bool hasMore})> titles({
    int offset = 0, int count = 30,
  }) async {
    final z = await archive;
    if (offset < 0 || count < 1 || count > 50) {
      throw ArgumentError('Invalid title page');
    }
    final results = <ZimEntry>[];
    // Bound the scan even when the archive contains many non-article files.
    final stop = (offset + count * 12).clamp(offset, z.titleCount);
    var next = offset;
    for (var i = offset; i < stop && results.length < count; i++) {
      next = i + 1;
      final entry = await z.entryByTitleIndex(i);
      if (entry.namespace == 'C' || entry.namespace == 'A') {
        if (entry.isArticle || entry.redirect != null) results.add(entry);
      }
    }
    return (entries: results, next: next, hasMore: next < z.titleCount);
  }

  Future<List<ZimEntry>> searchTitles(String text) =>
      archive.then((z) => z.titlesStartingWith(text));

  Future<ZimEntry?> find(String text) async {
    final q = text.trim();
    if (q.length < 2 || q.length > 160) return null;
    return (await archive).findByTitle(q);
  }

  Future<ZimReaderArticle?> openTitle(String title) async {
    final e = await find(title);
    return e == null ? null : openEntry(e);
  }

  Future<ZimReaderArticle?> follow(ZimEntry from, String href) async {
    final e = await (await archive).articleFromLocalLink(from, href);
    return e == null ? null : openEntry(e);
  }

  Future<ZimReaderArticle?> openEntry(ZimEntry entry) async {
    final z = await archive;
    final resolved = await z.resolve(entry);
    if (resolved == null || !resolved.isArticle) return null;
    final bytes = await z.content(resolved);
    if (bytes.length > 1024 * 1024) {
      throw StateError('Article exceeds safe HTML read size');
    }
    final markup = utf8.decode(bytes, allowMalformed: true);
    final parsed = html.parse(markup);
    final links = <({String label, String href})>[];
    for (final element in parsed.querySelectorAll('a[href]')) {
      if (links.length >= 80) break;
      final href = element.attributes['href'] ?? '';
      final label = element.text.trim();
      if (label.isNotEmpty && _localHref(href)) {
        links.add((label: label, href: href));
      }
    }
    final images = <String, Uint8List>{};
    for (final element in parsed.querySelectorAll('img')) {
      if (images.length >= 6) break;
      final src = element.attributes['src'] ??
          element.attributes['data-src'] ?? '';
      if (!_localHref(src)) continue;
      final data = await z.imageBytes(resolved, src);
      if (data != null) images[src] = data;
    }
    // Inspect metadata only; do not copy media or launch any external URL
    // while reading the article. A web-only video is NOT an offline movie.
    final candidates = ZimVideoSelection.fromArticleHtml(markup);
    final verified = <ZimVideoCandidate>[];
    for (final video in candidates) {
      if (await z.hasLocalVideo(resolved, video.reference)) {
        verified.add(video);
      }
    }
    return ZimReaderArticle(resolved, markup, images, links,
      videos: List.unmodifiable(verified),
      referencedVideoCount: candidates.length,
      onlineVideoCount: ZimVideoSelection.onlineVideoReferenceCount(markup));
  }

  /// Copy the single user-selected verified movie into bounded temporary
  /// storage required by the existing native VideoPlayerController.file API.
  /// This is never automatic, and the player deletes its scratch file at exit.
  Future<ZimPlayableVideo?> openVideo(
    ZimReaderArticle article,
    ZimVideoCandidate candidate, {
    bool Function()? cancelled,
  }) async {
    final z = await archive;
    final entry = await z.entry(article.entry.index);
    if (entry.url != article.entry.url ||
        entry.namespace != article.entry.namespace ||
        !entry.isArticle ||
        !article.videos.any((v) => v.reference == candidate.reference) ||
        !await z.hasLocalVideo(entry, candidate.reference) ||
        cancelled?.call() == true) return null;
    final folder = await getTemporaryDirectory();
    final extension = p.extension(candidate.reference).toLowerCase();
    final target = File(p.join(folder.path, 'pala-zim-video',
        '${const Uuid().v4()}$extension'));
    var completed = false;
    try {
      final ok = await z.extractLocalVideo(entry, candidate.reference, target,
        cancelled: cancelled);
      if (!ok || cancelled?.call() == true) return null;
      var cues = <ZimSubtitleCue>[];
      if (candidate.subtitleReference != null) {
        try {
          final raw = await z.localSubtitle(entry,
              candidate.subtitleReference!);
          if (raw != null) cues = ZimSubtitles.parse(raw);
        } catch (_) {
          // Invalid or missing captions never prevent verified local video.
        }
      }
      completed = true;
      return ZimPlayableVideo(file: target,
        cues: cues, revision: z.identity,
        subtitleLanguage: candidate.subtitleLanguage);
    } finally {
      if (!completed && await target.exists()) await target.delete();
    }

  }

  static bool _localHref(String raw) {
    if (raw.isEmpty || raw.length > 2048 || raw.startsWith('//')) return false;
    final uri = Uri.tryParse(raw);
    return uri != null && !uri.hasScheme && !uri.hasAuthority &&
        !uri.path.startsWith('\\');
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _archive?.close();
  }
}

/// Only identifiers, titles and article indices are saved, never article text.
/// Bookmark keys are source + archive identity to avoid stale archives.
class ZimReaderProgress {
  static const key = 'pala_zim_reader_r14_v1';

  static Future<Map<String, dynamic>> _load() async {
    final raw = (await SharedPreferences.getInstance()).getString(key);
    try {
      return raw == null ? {} : jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  static String scopeKey(String uri, String identity) =>
      '${FolderLibrary.sourceId(uri)}:$identity';

  static Future<({List<String> bookmarks, String? last})> read(
    String uri,
    String identity,
  ) async {
    final data = await _load();
    final entry = data[scopeKey(uri, identity)];
    if (entry is! Map) return (bookmarks: <String>[], last: null);
    return (
      bookmarks: (entry['bookmarks'] is List
          ? (entry['bookmarks'] as List).whereType<String>().take(100).toList()
          : <String>[]),
      last: entry['last'] is String ? entry['last'] as String : null,
    );
  }

  static Future<void> save(
    String uri,
    String identity, {
    required List<String> bookmarks,
    String? last,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final data = await _load();
    data[scopeKey(uri, identity)] = {
      'bookmarks': bookmarks.take(100).toList(),
      'last': last,
    };
    // Keep storage small and bounded; do not delete user conversations.
    if (data.length > 40) data.remove(data.keys.first);
    await prefs.setString(key, jsonEncode(data));
  }
}
