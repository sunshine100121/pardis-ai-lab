import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../knowledge/folder_library.dart';
import 'zim_library_reader_page.dart';

/// R14: the ordinary, one-tap reading route (no technical entities/index UI).
/// Uses only enabled, still-present ZIMs in the already chosen SAF folder.
class ZimBookshelfPage extends ConsumerStatefulWidget {
  const ZimBookshelfPage({super.key});

  @override
  ConsumerState<ZimBookshelfPage> createState() => _ZimBookshelfPageState();
}

class _ZimBookshelfPageState extends ConsumerState<ZimBookshelfPage> {
  late Future<List<({String uri, String name})>> _books;
  @override
  void initState() {
    super.initState();
    _books = _read();
  }

  Future<List<({String uri, String name})>> _read() async {
    final library = ref.read(folderLibraryProvider);
    final state = await library.state();
    final live = await library.access.list();
    final files = live.files;
    return [
      for (final row in (state['files'] as List).whereType<Map>())
        if (row['enabled'] == true &&
            row['uri'] is String &&
            row['name'] is String &&
            (row['name'] as String).toLowerCase().endsWith('.zim') &&
            files.where((f) =>
                f.uri == row['uri'] &&
                f.name == row['name'] &&
                f.size == row['size'] &&
                f.modified == row['modified']).length == 1)
          (uri: row['uri'] as String, name: row['name'] as String),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('کتابخانه دانشنامه‌ها'),
      actions: [
        IconButton(
          tooltip: 'بازخوانی کتابخانه',
          icon: const Icon(Icons.refresh),
          onPressed: () => setState(() => _books = _read()),
        ),
      ],
    ),
    body: FutureBuilder<List<({String uri, String name})>>(
      future: _books,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const Center(child: Text(
            'پوشه دانش در دسترس نیست؛ مجوز خواندن را بررسی کنید.',
          ));
        }
        final books = snapshot.data ?? [];
        if (books.isEmpty) {
          return const Center(child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('دانشنامه فعالی پیدا نشد. از بخش پوشه دانش یک ZIM را فعال کنید.'),
          ));
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('یکی از دانشنامه‌های آفلاین را برای مطالعه انتخاب کنید.'),
            for (final book in books)
              ListTile(
                key: ValueKey('bookshelf-${FolderLibrary.sourceId(book.uri)}'),
                leading: const Icon(Icons.menu_book),
                title: Text(book.name),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ZimLibraryReaderPage(
                      sourceUri: book.uri,
                      sourceName: book.name,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
