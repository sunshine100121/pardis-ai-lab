import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/design/app_design.dart';
import '../../domain/conversation_workspace.dart';
import '../providers/chat_provider.dart';
import '../widgets/project_memory_expiry.dart';
import '../../../../core/island/status_island.dart';
import '../../../../core/design/app_dialog.dart';
import '../../../knowledge/folder_library.dart';
import '../../../knowledge/knowledge_store.dart';

// Display names are read from verified project metadata, not literals in Text.
String _projectSourceName(Map source) => source['name'] as String;

class ConversationWorkspacePage extends ConsumerStatefulWidget {
  const ConversationWorkspacePage({super.key});
  @override
  ConsumerState<ConversationWorkspacePage> createState() =>
      _WorkspacePageState();
}

class _WorkspacePageState extends ConsumerState<ConversationWorkspacePage> {
  String _state = 'active';
  String? _project;
  final _selected = <String>{};

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      if (mounted) setState(_selected.clear);
    } catch (e) {
      if (mounted) showIslandToast(context, '$e', tone: IslandTone.error);
    }
  }

  Future<void> _editProject([ChatProject? project]) async {
    final name = TextEditingController(text: project?.name ?? '');
    final instructions = TextEditingController(
      text: project?.instructions ?? '',
    );
    final collection = TextEditingController(text: project?.collection ?? '');
    final notes = TextEditingController(text: project?.memoryNotes ?? '');
    final selectedSources = {...?project?.sourceIds};
    final sharedCollections = {...?project?.sharedCollections};
    try {
      List<Map<String, dynamic>> sources = [];
      List<String> availableCollections = [];
      try {
        availableCollections = await ref
            .read(knowledgeStoreProvider)
            .collections();
      } catch (_) {
        // Never clear an existing project if a library is inaccessible.
      }
      final selectableCollections = {
        ...availableCollections,
        if (project != null) ...project.sharedCollections,
        if (project != null && project.collection.isNotEmpty)
          project.collection,
      }.where((name) => name.trim().isNotEmpty).toList()..sort();
      try {
        final data = await ref.read(folderLibraryProvider).state();
        sources = (data['files'] as List)
            .whereType<Map>()
            .map((f) => Map<String, dynamic>.from(f))
            .where((f) => f['uri'] is String && f['name'] is String)
            .toList();
      } catch (_) {
        // Keep existing selections if the library cannot be read.
      }
      if (!mounted) return;
      final ok = await showAppDialog<bool>(
        context: context,
        builder: (dialog) => StatefulBuilder(
          builder: (dialog, update) => AlertDialog(
            title: Text(dialog.l10n.project),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: AppDesign.md,
                children: [
                  TextField(
                    controller: name,
                    maxLength: 100,
                    decoration: InputDecoration(
                      labelText: dialog.l10n.projectName,
                    ),
                  ),
                  TextField(
                    controller: instructions,
                    minLines: 2,
                    maxLines: 6,
                    maxLength: 4000,
                    decoration: InputDecoration(
                      labelText: dialog.l10n.projectInstructions,
                    ),
                  ),
                  TextField(
                    controller: collection,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'دانشنامه تخصصی این پروژه (اختیاری)',
                      helperText:
                          'نام یکی از مجموعه‌های دانش موجود را انتخاب کنید',
                    ),
                  ),
                  if (selectableCollections.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final c in selectableCollections)
                          ChoiceChip(
                            label: Text(c),
                            selected: collection.text == c,
                            onSelected: (_) => update(() {
                              collection.text = c;
                              // A specialist source is not shared implicitly.
                              sharedCollections.remove(c);
                            }),
                          ),
                      ],
                    ),
                  const Text(
                    'دانش عمومی مشترک (با انتخاب شما؛ بدون انتقال حافظه پروژه)',
                  ),
                  if (selectableCollections.isEmpty)
                    const Text('مجموعه دانشی وارد نشده است.'),
                  for (final c in selectableCollections)
                    if (c != collection.text)
                      CheckboxListTile(
                        key: Key('project-shared-collection-' + c),
                        title: Text(c),
                        value: sharedCollections.contains(c),
                        onChanged: (selected) => update(() {
                          if (selected == true) {
                            if (sharedCollections.length < 4) {
                              sharedCollections.add(c);
                            }
                          } else {
                            sharedCollections.remove(c);
                          }
                        }),
                      ),
                  TextField(
                    controller: notes,
                    minLines: 2,
                    maxLines: 6,
                    maxLength: 6000,
                    decoration: const InputDecoration(
                      labelText: 'حافظه پروژه',
                      helperText: 'فقط اطلاعات ثابت و تأییدشده؛ نه داده زنده',
                    ),
                  ),
                  if (project != null) ProjectMemoryExpiryEditor(notes: notes),
                  const Text('منابع پوشه دانش این پروژه'),
                  const Text(
                    'یادداشت‌های این پروژه در پروژه‌های دیگر استفاده نمی‌شوند.',
                  ),
                  if (sources.isEmpty)
                    const Text('منبعی برای انتخاب در پوشه دانش پیدا نشد.'),
                  for (final source in sources)
                    CheckboxListTile(
                      title: Text(_projectSourceName(source)),
                      subtitle: source['enabled'] == true
                          ? null
                          : const Text('در کتابخانه غیرفعال است'),
                      value: selectedSources.contains(
                        FolderLibrary.sourceId(source['uri'] as String),
                      ),
                      onChanged: (enabled) => update(() {
                        final id = FolderLibrary.sourceId(
                          source['uri'] as String,
                        );
                        if (enabled == true) {
                          selectedSources.add(id);
                        } else {
                          selectedSources.remove(id);
                        }
                      }),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: Text(dialog.l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(dialog.l10n.save),
              ),
            ],
          ),
        ),
      );
      if (ok == true) {
        await _run(
          () => ref
              .read(conversationWorkspaceProvider.notifier)
              .saveProject(
                id: project?.id,
                name: name.text,
                instructions: instructions.text,
                memoryNotes: notes.text,
                collection: collection.text,
                sourceIds: selectedSources.toList(),
                sharedCollections: sharedCollections.toList(),
              ),
        );
      }
    } finally {
      // Text fields remain mounted during the route's closing animation.
      await Future<void>.delayed(const Duration(milliseconds: 400));
      name.dispose();
      instructions.dispose();
      collection.dispose();
      notes.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final workspace = ref.watch(conversationWorkspaceProvider);
    final notifier = ref.read(conversationWorkspaceProvider.notifier);
    final chats = ref.watch(chatsProvider);
    final busy = ref.watch(chatProvider.select((s) => s.isGenerating));
    return Scaffold(
      appBar: AppBar(
        title: Text(t.workspaceTitle),
        actions: [
          IconButton(
            key: const Key('create-project'),
            tooltip: t.project,
            onPressed: () => _editProject(),
            icon: const Icon(Icons.create_new_folder_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final s in ['active', 'archived', 'trash'])
                  Padding(
                    padding: const EdgeInsets.all(AppDesign.xs),
                    child: ChoiceChip(
                      label: Text(
                        s == 'active'
                            ? t.conversations
                            : s == 'archived'
                            ? t.archivedChats
                            : t.trashChats,
                      ),
                      selected: _state == s,
                      onSelected: (_) => setState(() {
                        _state = s;
                        _selected.clear();
                      }),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppDesign.md),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    value: _project ?? '',
                    items: [
                      DropdownMenuItem(value: '', child: Text(t.all)),
                      for (final p in workspace.projects)
                        DropdownMenuItem(
                          value: p.id,
                          child: Text(p.name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (id) => setState(() {
                      _project = id == '' ? null : id;
                      _selected.clear();
                    }),
                  ),
                ),
                if (_project != null)
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: busy
                        ? null
                        : () => _editProject(
                            workspace.projects.firstWhere(
                              (p) => p.id == _project,
                            ),
                          ),
                  ),
                if (_project != null)
                  IconButton(
                    icon: const Icon(Icons.add_comment_outlined),
                    tooltip: t.newChat,
                    onPressed: busy
                        ? null
                        : () {
                            ref
                                .read(chatProvider.notifier)
                                .newChat(projectId: _project);
                            Navigator.pop(context);
                          },
                  ),
                if (_project != null)
                  IconButton(
                    tooltip: t.delete,
                    icon: const Icon(Icons.folder_delete_outlined),
                    onPressed: busy
                        ? null
                        : () async {
                            final id = _project!;
                            final confirmed = await confirmAction(
                              context,
                              title: t.project,
                              message: t.removeProjectHint,
                              confirmLabel: t.delete,
                              destructive: true,
                            );
                            if (!confirmed || !mounted) return;
                            setState(() => _project = null);
                            await _run(() => notifier.removeProject(id));
                          },
                  ),
              ],
            ),
          ),
          if (_selected.isNotEmpty)
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: busy
                      ? null
                      : () => _run(
                          () => notifier.setState(
                            _selected.toList(),
                            _state == 'active' ? 'archived' : 'active',
                          ),
                        ),
                  child: Text(
                    _state == 'active' ? t.archiveChats : t.restoreChats,
                  ),
                ),
                if (_state != 'trash')
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => _run(
                            () =>
                                notifier.setState(_selected.toList(), 'trash'),
                          ),
                    child: Text(t.moveToTrash),
                  ),
                PopupMenuButton<String>(
                  enabled: !busy,
                  tooltip: t.project,
                  itemBuilder: (_) => [
                    PopupMenuItem(value: '', child: Text(t.noProject)),
                    for (final p in workspace.projects)
                      PopupMenuItem(value: p.id, child: Text(p.name)),
                  ],
                  onSelected: (id) async {
                    final destination = id.isEmpty ? null : id;
                    final crossing = _selected.any(
                      (chatId) => workspace.memberships[chatId] != destination,
                    );
                    if (crossing) {
                      final approved = await confirmAction(
                        context,
                        title: 'انتقال گفت‌وگو بین پروژه‌ها',
                        message:
                            'تاریخچه و تنظیمات گفتگو حفظ می‌شوند، '
                            'اما برای حفاظت از حافظه خصوصی، پالا فقط '
                            'پیام‌های پس از انتقال را در پاسخ‌های جدید '
                            'استفاده می‌کند. ادامه می‌دهید؟',
                        confirmLabel: 'انتقال',
                      );
                      if (!approved || !mounted) return;
                    }
                    await _run(
                      () => notifier.assign(_selected.toList(), destination),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(AppDesign.md),
                    child: Text(t.project),
                  ),
                ),
                if (_state == 'trash')
                  TextButton(
                    onPressed: busy
                        ? null
                        : () async {
                            final ids = _selected.toList();
                            final ok = await confirmAction(
                              context,
                              title: t.deleteConversationQuestion,
                              message: t.permanentDeleteHint,
                              confirmLabel: t.delete,
                              destructive: true,
                            );
                            if (ok) {
                              await _run(() async {
                                for (final id in ids) {
                                  await ref
                                      .read(chatProvider.notifier)
                                      .deleteChat(id);
                                }
                              });
                            }
                          },
                    child: Text(
                      t.delete,
                      style: TextStyle(color: context.colors.danger),
                    ),
                  ),
              ],
            ),
          Expanded(
            child: chats.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('$e')),
              data: (rows) {
                final visible = rows
                    .where(
                      (c) =>
                          workspace.stateOf(c.id) == _state &&
                          (_project == null ||
                              workspace.memberships[c.id] == _project),
                    )
                    .toList();
                return ListView(
                  children: [
                    if (visible.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(AppDesign.xl),
                        child: Text(t.noConversations),
                      ),
                    if (visible.isNotEmpty)
                      CheckboxListTile(
                        value: visible.every((c) => _selected.contains(c.id)),
                        title: Text(t.selectAllChats),
                        onChanged: busy
                            ? null
                            : (v) => setState(() {
                                if (v == true) {
                                  _selected.addAll(visible.map((c) => c.id));
                                } else {
                                  _selected.clear();
                                }
                              }),
                      ),
                    for (final c in visible)
                      ListTile(
                        leading: Checkbox(
                          value: _selected.contains(c.id),
                          onChanged: busy
                              ? null
                              : (v) => setState(() {
                                  if (v == true) {
                                    _selected.add(c.id);
                                  } else {
                                    _selected.remove(c.id);
                                  }
                                }),
                        ),
                        title: Text(
                          c.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: workspace.projectFor(c.id) == null
                            ? null
                            : Text(workspace.projectFor(c.id)!.name),
                        onTap: busy || _state == 'trash'
                            ? null
                            : () async {
                                await ref
                                    .read(chatProvider.notifier)
                                    .openChat(c.id);
                                if (context.mounted) Navigator.pop(context);
                              },
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
