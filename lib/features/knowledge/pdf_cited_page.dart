import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import '../chat/domain/conversation_workspace.dart';
import '../chat/presentation/providers/chat_provider.dart';
import '../settings/presentation/providers/effective_settings_provider.dart';
import '../zim/zim_source.dart';
import 'folder_library.dart';
import 'approved_pdf_citation.dart';

/// R07: directly open the real cited page of an owner-approved PDF from SAF.
/// No network, copy of the whole document, or new Android permission.
class PdfCitedPage extends ConsumerStatefulWidget {
  const PdfCitedPage({super.key, required this.citationUrl});
  final String citationUrl;

  @override
  ConsumerState<PdfCitedPage> createState() => _PdfCitedPageState();
}

class _PdfCitedPageState extends ConsumerState<PdfCitedPage> {
  Future<({ZimSource source, int size, int modified, String title})?>? _open;
  bool _closed = false;
  String? _chatId;
  String? _projectId;

  int get page => int.tryParse(
    Uri.tryParse(widget.citationUrl)?.queryParameters['page'] ?? '',
  ) ?? 0;

  bool _allowed(String uri) {
    if (_closed) return false;
    final current = ref.read(conversationWorkspaceProvider);
    final active = ref.read(chatProvider).chatId;
    if (!current.loaded || !current.readable || active != _chatId) return false;
    final assigned = active == null
        ? ref.read(newChatProjectProvider)
        : current.memberships[active];
    if (assigned != _projectId) return false;
    if (assigned == null) return true;
    final id = FolderLibrary.sourceId(uri);
    return current.projects.any(
      (p) => p.id == assigned && p.sourceIds.contains(id),
    );
  }

  Future<({ZimSource source, int size, int modified, String title})?> _read() async {
    await ref.read(conversationWorkspaceProvider.notifier).ready;
    if (_closed) return null;
    final workspace = ref.read(conversationWorkspaceProvider);
    if (!workspace.loaded || !workspace.readable) return null;
    _chatId = ref.read(chatProvider).chatId;
    _projectId = _chatId == null
        ? ref.read(newChatProjectProvider)
        : workspace.memberships[_chatId];
    return ref.read(folderLibraryProvider).openCitedPdfPage(
      widget.citationUrl, allowSource: _allowed,
    );
  }

  @override
  void initState() {
    super.initState();
    _open = _read();
  }

  @override
  void dispose() {
    _closed = true;
    final pending = _open;
    if (pending != null) {
      unawaited(pending.then((value) async { await value?.source.close(); }));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('صفحه $page از PDF')),
    body: FutureBuilder<({ZimSource source, int size, int modified, String title})?>(
      future: _open,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final data = snapshot.data;
        if (snapshot.hasError || data == null || page < 1) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'فایل PDF دیگر در محدوده مجاز و بدون تغییر در دسترس نیست. '
                'مجوز پوشه و وضعیت فایل را بررسی کنید.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return Column(children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(data.title, maxLines: 2,
                overflow: TextOverflow.ellipsis),
          ),
          Expanded(
            child: PdfViewer.custom(
              fileSize: data.size,
              sourceName: 'pala-approved-pdf:${widget.citationUrl}:${data.modified}',
              initialPageNumber: page,
              read: (Uint8List buffer, int position, int size) async {
                if (!_allowedSourceStillOpen() ||
                    position < 0 || size < 0 || size > buffer.length ||
                    position >= data.size) return 0;
                final required = size < data.size - position
                    ? size : data.size - position;
                var offset = 0;
                while (offset < required) {
                  if (!_allowedSourceStillOpen()) return 0;
                  final take = (required - offset) < FolderLibrary.maxPdfReadChunkBytes
                      ? required - offset : FolderLibrary.maxPdfReadChunkBytes;
                  final bytes = await data.source.readAt(position + offset, take);
                  if (bytes.isEmpty || bytes.length > take) return 0;
                  buffer.setRange(offset, offset + bytes.length, bytes);
                  offset += bytes.length;
                }
                return offset;
              },
            ),
          ),
        ]);
      },
    ),
  );

  bool _allowedSourceStillOpen() {
    if (_closed) return false;
    final active = ref.read(chatProvider).chatId;
    final workspace = ref.read(conversationWorkspaceProvider);
    if (!workspace.readable || active != _chatId) return false;
    final project = active == null
        ? ref.read(newChatProjectProvider)
        : workspace.memberships[active];
    if (project != _projectId) return false;
    if (project == null) return true;
    final source = Uri.tryParse(widget.citationUrl)?.host;
    return workspace.projects.any((p) => p.id == project &&
        source != null && p.sourceIds.contains(source));
  }
}
