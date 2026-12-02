import 'dart:async';
import 'dart:convert';

import 'package:logging/logging.dart';

import 'dart:math';
import 'dart:io' show Platform;

import '../../../attachments/domain/document_passages.dart';
import '../../../../desktop/mcp/mcp_registry.dart';
import '../../../../desktop/mcp/mcp_strings.dart';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/memory_admission.dart';
import '../../../../core/platform/build_identity.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/providers/shared_providers.dart';
import '../../../../data/network/web_search/instant_answers.dart';
import '../../../../data/local/database/app_database.dart';
import '../../../../data/network/web_search/duckduckgo_scraper.dart';
import '../../../../data/network/web_search/search_models.dart';
import '../../../../data/network/web_search/web_page_reader.dart';
import '../../../../data/network/web_search/wikipedia_client.dart';
import '../../../../inference/engine/stream_parser.dart';
import '../../../attachments/data/attachment_store.dart';
import '../../../attachments/domain/attachment.dart';
import '../../../knowledge/knowledge_embedder.dart';
import '../../../knowledge/knowledge_store.dart';
import '../../../knowledge/offline_knowledge.dart';
import '../../../knowledge/knowledge_read_report.dart';
import '../../../knowledge/index_first_policy.dart';
import '../../../knowledge/scenario_section.dart';
import '../../../knowledge/ha_sensor_language.dart';
import '../../../knowledge/ha_doctor.dart';
import '../../../learning/pala_learning_store.dart';
import '../../../zim/zim_wikipedia.dart';
import '../../../zim/zim_index_storage.dart';
import '../../../zim/zim_indexed_project_search.dart';
import '../../../zim/zim_source_scope.dart';
import '../../../zim/zim_multilingual_source_route.dart';
import '../../../retrieval/claim_check_runner.dart';
import '../../../retrieval/domain/claim_check.dart';
import '../../../retrieval/domain/date_check.dart';
import '../../../retrieval/semantic_rerank.dart';
import '../../../retrieval/overlap_prefill.dart';
import '../../../../inference/engine/llama_engine.dart';
import '../../../retrieval/support_check.dart';
import '../../../memory/domain/user_memory.dart';
import '../../domain/message_deletion.dart';
import '../../domain/tool_result_cut.dart';
import '../../domain/chat_copy_repository.dart';
import '../../domain/conversation_workspace.dart';
import '../../domain/temporary_files.dart';
import '../../domain/context_summary.dart';
import '../../domain/turn_coordinator.dart';
import '../../domain/photo_understanding_policy.dart';
import '../../../memory/presentation/providers/memory_provider.dart';
import '../../../memory/domain/memory_policy.dart';
import '../../../memory/presentation/providers/memory_preferences.dart';
import '../../../../inference/engine/text_engine.dart';
import '../../../../inference/engine/diffusiongemma_engine.dart';
import '../../../../inference/engine/turn_budget.dart';
import '../../../../inference/remote/remote_engine.dart';
import '../../../retrieval/domain/citation_match.dart';
import '../../../retrieval/domain/evidence_audit.dart';
import '../../../models/domain/entities/model_info.dart';
import '../../../presets/domain/preset.dart';
import '../../../presets/presentation/providers/presets_provider.dart';
import '../../../models/presentation/providers/model_manager_provider.dart';
import '../../../models/presentation/providers/model_recommendations_provider.dart';
import '../../../adapters/adapter_store.dart';
import '../../../settings/domain/entities/inference_settings.dart';
import '../../../settings/domain/settings_scope.dart';
import '../../../../core/platform/desktop_host.dart';
import '../../../../core/platform/device_info.dart';
import '../../../hosting/presentation/device_hosting_provider.dart';
import '../../../hosting/lan_probe_runner.dart';
import '../../../settings/domain/battery_saver.dart';
import 'chat_model_pins.dart';
import 'search_misses.dart';
import '../../../settings/presentation/providers/effective_settings_provider.dart';
import '../../../settings/presentation/providers/model_profiles_provider.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../tools/domain/tool_markup.dart';
import '../../../tools/domain/tool_spec.dart';
import '../../../tools/tool_runner.dart';
import '../../../helper/helper_runner.dart';
import '../../../helper/helper_request.dart';
import '../../../helper/helper_jobs.dart';
import '../../../helper/helper_web_approval.dart';
import '../../../tools/phone_actions.dart';
import '../../domain/entities/chat_message.dart';
import '../../domain/export/chat_document.dart';
import '../../domain/entities/turn_run.dart';
import '../../domain/entities/reasoning_block.dart';
import '../../domain/answer_cleanup.dart';
import '../../domain/answer_shape.dart';
import '../../domain/retrieval_plan.dart';
import '../../domain/source_dates.dart';
import '../../domain/research_recipes.dart';
import '../../domain/context_use.dart';
import '../../domain/about_user.dart';
import '../../domain/math_question.dart';
import '../../domain/live_time_answer.dart';
import '../../../retrieval/domain/evidence.dart';
import '../../../retrieval/domain/life_dates.dart';
import '../../../retrieval/domain/news_intent.dart';
import '../../../retrieval/domain/source_quality.dart';
import '../../../retrieval/domain/primary_discovery.dart';
import '../../../retrieval/domain/wikipedia_sources.dart';
import '../../../retrieval/domain/subject_terms.dart';
import '../../domain/turn_prompts.dart';
import '../../domain/turn_latency.dart';
import '../../domain/local_chat_routing.dart';
import '../../domain/chat_history_recall.dart';
import '../../domain/turn_policy.dart';
import '../../domain/project_knowledge_policy.dart';
import '../../domain/project_evidence_scope.dart';
import '../../domain/online_permission_policy.dart';
import '../../domain/project_public_web_query.dart';
import 'online_turn_permission.dart';
import '../../domain/answer_checks.dart';
import '../../domain/search_steps.dart';
import '../../domain/chat_titles.dart';

part 'chat_web.dart';
part 'chat_branches.dart';
part 'chat_memory.dart';
part 'chat_export.dart';
part 'chat_turn.dart';
part 'chat_prime.dart';

final _turnLog = Logger('chat');

class ChatState {
  final List<ChatMessage> messages;
  final bool isGenerating, isLoadingModel;
  final bool hasReasoningTokens;
  final ReasoningBlock? reasoning;
  final String partialAnswer;
  final String? error, chatId, notice;
  final Map<String, dynamic> metrics;
  final bool temporary;

  /// The turn's answer is saved into [messages] while the turn still runs
  /// (memory, the chat's title): the live bubble hides, or the answer
  /// showed twice while the chat was named.
  final bool answerSaved;

  /// Whether the list shows the answer being written below [messages].
  bool get showsLiveAnswer => isGenerating && !answerSaved;

  /// Facts the memory feature just stored from the last message, for the
  /// compact banner with its edit/discard affordance.
  final List<Memory> learned;
  const ChatState({
    this.messages = const [],
    this.isGenerating = false,
    this.isLoadingModel = false,
    this.hasReasoningTokens = false,
    this.reasoning,
    this.partialAnswer = '',
    this.error,
    this.chatId,
    this.notice,
    this.metrics = const {},
    this.learned = const [],
    this.temporary = false,
    this.answerSaved = false,
  });
  ChatState copyWith({
    List<ChatMessage>? messages,
    bool? isGenerating,
    bool? isLoadingModel,
    bool? hasReasoningTokens,
    ReasoningBlock? reasoning,
    bool clearReasoning = false,
    String? partialAnswer,
    String? error,
    bool clearError = false,
    String? chatId,
    String? notice,
    bool clearNotice = false,
    Map<String, dynamic>? metrics,
    List<Memory>? learned,
    bool? answerSaved,
  }) => ChatState(
    messages: messages ?? this.messages,
    isGenerating: isGenerating ?? this.isGenerating,
    isLoadingModel: isLoadingModel ?? this.isLoadingModel,
    hasReasoningTokens: hasReasoningTokens ?? this.hasReasoningTokens,
    reasoning: clearReasoning ? null : reasoning ?? this.reasoning,
    partialAnswer: partialAnswer ?? this.partialAnswer,
    error: clearError ? null : error ?? this.error,
    chatId: chatId ?? this.chatId,
    notice: clearNotice ? null : notice ?? this.notice,
    metrics: metrics ?? this.metrics,
    learned: learned ?? this.learned,
    answerSaved: answerSaved ?? this.answerSaved,
    temporary: temporary,
  );
}

final chatsProvider = StreamProvider<List<Chat>>(
  (ref) => ref.watch(appDatabaseProvider).watchAllChats(),
);

/// State shared by [ChatNotifier] and its parts (web retrieval, branches,
/// memory, export), plus the members the parts call on the notifier.
abstract class _ChatBase extends Notifier<ChatState> {
  AppDatabase? _temporaryDb;
  Future<void> _temporaryReady = Future.value();
  String? _projectId;

  /// Detects credentials in the current in-scope chat, not only the latest
  /// message. A follow-up or web-query planner must not leak older secrets.
  bool get _containsSensitiveHistory {
    final workspace = ref.read(conversationWorkspaceProvider);
    return state.messages.any(
      (m) =>
          workspace.mayUseInContext(state.chatId, m.timestamp) &&
          OnlinePermissionPolicy.privateContent(m.content),
    );
  }

  AppDatabase get _database => _temporaryDb ?? ref.read(appDatabaseProvider);
  final _turns = TurnCoordinator();

  /// Who sent the running turn ([ChatNotifier.send]'s `owner`).
  Object? _turnOwner;
  bool get _cancelled => _turns.active?.cancelled ?? false;

  /// The current turn is heard, not read ([send]'s `spoken`).
  bool _spoken = false;

  /// A spoken first exchange's chat title, written by [nameChatLater] once
  /// the voice is quiet: written during the turn it held the end of the
  /// answer back and slowed the voice reading it (phone, 2026-10-07).
  Future<void> Function(bool Function() keep)? _titleLater;

  /// A spoken turn's memory update, run by [nameChatLater] before the
  /// title: run during the answer it competed with the voice for the CPU
  /// (audit E1, 2026-10-08).
  Future<void> Function(bool Function() keep)? _memoryLater;
  Future<void>? _naming;
  var _namingStopped = false;
  bool _alive = true;
  int _navigation = 0;
  int _fittedOmitted = 0;
  CancelToken? get _retrievalCancel => _turns.active?.retrieval;

  /// Notices and errors in the app's language (Settings > Language).
  AppLocalizations get _t => stringsFor(ref.read(settingsProvider).localeCode);

  ChatMessage? get _lastLiveUser;
  ChatMessage? get _lastLiveAssistant;
  ChatMessage _fromRow(Message row);
  Future<void> _supersede(ChatMessage m);
  Future<bool> send(
    String input, {
    bool insertUser = true,
    ChatMessage? resume,
    List<Attachment> attachments = const [],
    ModelInfo? compareWith,
    String? reuseSourcesJson,
    String? parentId,
    Map<String, dynamic> turnOverrides = const {},
    String? extraSystem,
    bool forceResearch = false,
    bool isolated = false,
    String? promptOverride,
    List<SearchResult>? answerSources,
    bool learn = true,
    SubjectTerms? subject,
    String subjectAllowed = '',
    bool localOnly = false,
    bool spoken = false,
  });
}

class ChatNotifier extends _ChatBase
    with _ChatWeb, _ChatBranches, _ChatMemory, _ChatExport {
  int _primeEpoch = 0, _primedLoad = -1;

  /// Called only for completed loads on the chat's local engine.
  Future<void> primeLoadedModel(ModelInfo model) async {
    if (model.id == diffusionGemmaModelId) return;
    if (!DesktopHost.active || !_alive) return;
    final engine = ref.read(llamaEngineProvider);
    if (!engine.isLoaded || engine.isBusy || _primedLoad == engine.loadCount) {
      return;
    }
    final epoch = _primeEpoch;
    final navigation = _navigation;
    final load = engine.loadCount;
    bool eligible() =>
        _alive &&
        DesktopHost.active &&
        epoch == _primeEpoch &&
        navigation == _navigation &&
        load == engine.loadCount &&
        engine.isLoaded &&
        !engine.isBusy &&
        !state.isGenerating &&
        !ref.read(sessionBusyProvider) &&
        ref.read(modelManagerProvider).loadedModelId == model.id;
    if (!eligible()) return;
    try {
      final project = ref
          .read(conversationWorkspaceProvider)
          .projects
          .where((p) => p.id == _projectId)
          .firstOrNull;
      var settings = resolveSettings(
        global: ref.read(settingsProvider),
        defaults: ref.read(settingsProvider.notifier).defaults,
        profiles: ref.read(modelProfilesProvider),
        preset: ref.read(presetsProvider).active,
        chat: ref.read(chatOverridesProvider),
        recommendations: ref.read(modelRecommendationsProvider),
        model: model,
        project: project == null || project.collection.isEmpty
            ? const {}
            : {'knowledgeCollection': project.collection},
        projectLabel: project?.name ?? 'Project',
      ).effective;
      // Project scope applies even to speculative prompt-cache priming.
      // Never warm a global personal memory or remote tool prefix while
      // preparing a model for a project with separate owner-approved sources.
      if (project != null) {
        settings = settings.copyWith(
          memoryEnabled: false,
          toolsEnabled: false,
          toolWeb: false,
          researchLoop: false,
          searchQueryPlanning: false,
          remoteWebResearch: false,
          remoteEnabled: false,
        );
      }
      // If a remote model was chosen, prevent secrets or HA credentials from
      // entering the outbound model request at all. The owner can rephrase
      // or choose a local model, but there is no silent automatic downgrade.

      // Modes off/auto are local-inference first. A previously configured
      // remote LLM is NOT permission to silently transmit the conversation:
      // only the explicitly approved internet mode may use that model.
      if (settings.webMode != WebMode.always && settings.usesRemote) {
        settings = settings.copyWith(
          remoteEnabled: false,
          remoteWebResearch: false,
        );
      }
      if (state.temporary) settings = settings.copyWith(memoryEnabled: false);
      if (settings.usesRemote || !settings.promptCache) return;
      _primedLoad = load;
      // No question-specific instructions, history or tool registrations.
      const neutral = 'Explain how a rainbow forms.';
      final shared = await _baseSystem(
        neutral,
        settings: settings,
        preset: ref.read(presetsProvider).active,
        spoken: false,
      );
      if (!eligible()) return;
      final system = StringBuffer('${shared.system}${shared.notes}');
      _primeThinking(system, settings, engine);
      final offered = _offerTools(
        neutral,
        settings: settings,
        engine: engine,
        system: system,
        turnNotes: StringBuffer(),
        sources: const [],
        researchTurn: false,
        continuing: false,
        register: false,
      );
      await engine.primePrompt(
        system: system.toString(),
        fallbackTemplate: model.family.fallbackTemplate,
        settings: settings,
        tools: offered.native ? offered.tools : const [],
        toolChoice: offered.native && settings.toolChoice == ToolChoice.required
            ? 'required'
            : 'auto',
      );
    } catch (error, stack) {
      Logger('chat.prime').fine('Chat prompt priming skipped', error, stack);
    }
  }

  /// How often a streaming answer is pushed to the screen (about 30 a
  /// second, so the per-word fade reads smoothly).
  static const repaintInterval = Duration(milliseconds: 33);

  /// How often partial output is written to the database while streaming
  /// (CHAT-01). Bounds the loss on an abrupt kill; tests shorten it.
  static Duration checkpointInterval = const Duration(seconds: 1);

  // Recent (time, tok/s) samples for the throttling advisory (North Star §12).
  final _rates = <(DateTime, double)>[];

  /// Chats that were offered tools in this run: they keep them, so the
  /// prompt's prefix (tool descriptions come first) stays the same from
  /// turn to turn and the engine reuses its cache.
  final _toolChats = <String>{};

  /// Chats that were offered the phone actions: with the other tools off,
  /// they keep those, for the same reason (phone, 2026-10-08: the turn
  /// after a timer read 1412 tokens again, 16 s before its first word).
  final _actionChats = <String>{};

  /// A sustained drop of more than 40 % against the best recent rate usually
  /// means thermal throttling. Say so instead of letting the phone crawl.
  String? _throttleNotice(Map<String, dynamic> m) {
    final rate = (m['tokensPerSecond'] as num?)?.toDouble() ?? 0;
    final tokens = m['tokens'] as int? ?? 0;
    if (rate <= 0 || tokens < 32) return null;
    final now = DateTime.now();
    _rates.removeWhere(
      (r) => now.difference(r.$1) > const Duration(minutes: 2),
    );
    final best = _rates.fold(0.0, (b, r) => r.$2 > b ? r.$2 : b);
    _rates.add((now, rate));
    if (best > 0 && rate < best * 0.6) {
      final drop = ((1 - rate / best) * 100).round();
      return _t.noticeThrottle(
        drop,
        best.toStringAsFixed(1),
        rate.toStringAsFixed(1),
      );
    }
    return null;
  }

  @override
  ChatState build() {
    final engine = ref.read(llamaEngineProvider);
    final remote = ref.read(remoteEngineProvider);
    final diffusion = ref.read(diffusionGemmaEngineProvider);
    ref.onDispose(() {
      _alive = false;
      // M17 stability gate: _turns cancellation normally calls
      // modelManager.stopLoad, which reads Riverpod state. Doing that
      // during this notifier's onDispose causes provider lifecycle errors.
      // Retrieval is still cancelled, and the captured engines are stopped
      // immediately below without reading another provider.
      _turns.dispose(notifyEngines: false);
      engine.cancel();
      remote.cancel();
      diffusion.cancel();
      unawaited(_temporaryDb?.close());
    });
    _temporaryReady = TemporaryFiles.clear().catchError((Object _) {});
    return const ChatState();
  }

  void newChat({bool temporary = false, String? projectId}) {
    if (state.isGenerating) return;
    if (_temporaryDb != null) {
      unawaited(_temporaryDb!.close());
      _temporaryReady = TemporaryFiles.clear().catchError((Object _) {});
    }
    _temporaryDb = temporary
        ? AppDatabase.forTesting(NativeDatabase.memory())
        : null;
    _projectId = projectId;
    ref.read(newChatProjectProvider.notifier).state = projectId;
    _navigation++;
    state = ChatState(temporary: temporary);
    ref.read(chatOverridesProvider.notifier).state = const {};
  }

  /// Chat-level setting overrides (roadmap P1.4): kept in memory for a chat
  /// that has no row yet, written to `chats.overrides_json` otherwise.
  Future<void> setChatOverrides(Map<String, dynamic> overrides) async {
    final clean = SettingsResolver.sanitize(overrides);
    ref.read(chatOverridesProvider.notifier).state = clean;
    final id = state.chatId;
    if (id == null) return;
    final db = _database;
    await db.transaction(() async {
      final previous = AgentWebDecisions.decode(
        (await db.getChat(id))?.overridesJson ?? '{}',
      );
      await (db.update(db.chats)..where((t) => t.id.equals(id))).write(
        ChatsCompanion(
          overridesJson: drift.Value(
            jsonEncode({
              ...clean,
              if (previous[agentWebDecisionKey] is bool)
                agentWebDecisionKey: previous[agentWebDecisionKey],
            }),
          ),
        ),
      );
    });
  }

  static Map<String, dynamic> overridesOf(Chat? chat) {
    if (chat == null) return const {};
    try {
      final j = jsonDecode(chat.overridesJson);
      return j is Map
          ? SettingsResolver.sanitize(Map<String, dynamic>.from(j))
          : const {};
    } catch (_) {
      return const {};
    }
  }

  /// Duplicate or branch a persistent chat, then open the independent copy.
  Future<String?> copyChat(String id, {String? throughMessageId}) async {
    if (state.isGenerating || ref.read(sessionBusyProvider)) {
      return null;
    }
    final revision = _navigation;
    final db = ref.read(appDatabaseProvider);
    state = state.copyWith(isGenerating: true, clearError: true);
    String? copied;
    try {
      final chat = await db.getChat(id);
      if (chat == null) return null;
      final title = chat.title.length > 180
          ? chat.title.substring(0, 180)
          : chat.title;
      copied = await ChatCopyRepository(db).copy(
        id,
        throughMessageId: throughMessageId,
        title: throughMessageId == null
            ? _t.desktopChatCopyTitle(title)
            : _t.desktopChatBranchTitle(title),
      );
    } catch (_) {
      if (_alive) state = state.copyWith(error: _t.desktopChatActionFailed);
    } finally {
      if (_alive) state = state.copyWith(isGenerating: false);
    }
    if (copied != null && _alive && revision == _navigation) {
      await openChat(copied);
    }
    return copied;
  }

  Future<void> openChat(String id) async {
    if (state.isGenerating) return;
    if (_temporaryDb != null) newChat();
    await ref.read(conversationWorkspaceProvider.notifier).ready;
    _projectId = ref.read(conversationWorkspaceProvider).memberships[id];
    final revision = ++_navigation;
    try {
      final db = ref.read(appDatabaseProvider);
      var rows = await db.getMessages(id);
      if (rows.any(
        (r) =>
            (r.status == 'generating' || r.status == 'alternative:generating'),
      )) {
        await db.markInterruptedRuns();
        rows = await db.getMessages(id);
      }
      if (_alive && revision == _navigation) {
        state = ChatState(chatId: id, messages: rows.map(_fromRow).toList());
        ref.read(chatOverridesProvider.notifier).state = overridesOf(
          await db.getChat(id),
        );
      }
    } catch (e) {
      if (_alive) state = state.copyWith(error: 'Cannot open chat: $e');
    }
  }

  /// The downloaded model pinned to [chatId], if any.
  ModelInfo? pinnedModel(String? chatId) {
    if (chatId == null) return null;
    final id = ref.read(chatModelPinsProvider)[chatId];
    if (id == null) return null;
    return ref
        .read(modelManagerProvider)
        .catalog
        .where((m) => m.id == id && m.isDownloaded)
        .firstOrNull;
  }

  /// Current chat scope boundary, persisted when a conversation moves
  /// between projects. Messages before the move remain visible to the owner
  /// but must not be supplied as instructions, memory or model context.
  DateTime? get _scopeBoundary =>
      ref.read(conversationWorkspaceProvider).boundaryFor(state.chatId);

  bool _messageInScope(ChatMessage m) => ref
      .read(conversationWorkspaceProvider)
      .mayUseInContext(state.chatId, m.timestamp);

  Future<void> deleteChat(String id) async {
    if (state.isGenerating) return;
    unawaited(ref.read(chatModelPinsProvider.notifier).set(id, null));
    final db = ref.read(appDatabaseProvider);
    // Attached files live outside the database; remove them with the chat.
    for (final row in await db.getMessages(id)) {
      for (final a in Attachment.listFromJson(
        jsonDecode(row.attachmentsJson),
      )) {
        await AttachmentStore.delete(a);
      }
    }
    await db.deleteChat(id);
    await ContextSummary.remove(id);
    await ref.read(conversationWorkspaceProvider.notifier).forget(id);
    if (state.chatId == id) newChat();
  }

  @override
  ChatMessage _fromRow(Message r) => ChatMessage(
    id: r.id,
    role: ChatRole.values.byName(r.role),
    content: r.content,
    reasoning: r.reasoning,
    timestamp: r.timestamp,
    tokenCount: r.tokenCount,
    status: r.status,
    sourcesJson: r.sourcesJson,
    modelId: r.modelId,
    attachments: Attachment.listFromJson(jsonDecode(r.attachmentsJson)),
    parentId: r.parentId,
    runJson: r.runJson,
  );

  /// Marks a turn superseded in the database and in the visible list. The
  /// record stays (roadmap CHAT-02: history is retained, never overwritten)
  /// but leaves the model context and collapses in the UI.
  @override
  Future<void> _supersede(ChatMessage m, {String? branch}) async {
    final status = 'superseded:${branch ?? const Uuid().v4()}:${m.status}';
    await _setStatus(m, status);
  }

  Future<void> _setStatus(ChatMessage m, String status) async {
    await _database.updateMessage(
      m.id,
      MessagesCompanion(status: drift.Value(status)),
    );
    state = state.copyWith(
      messages: [
        for (final x in state.messages)
          x.id == m.id ? x.copyWith(status: status) : x,
      ],
    );
  }

  /// Turns the model sees: not retained earlier versions, not comparison
  /// answers from another model.
  static bool isLive(ChatMessage m) => !m.isSuperseded && !m.isAlternative;

  @override
  ChatMessage? get _lastLiveUser => state.messages
      .where((m) => m.role == ChatRole.user && isLive(m))
      .lastOrNull;
  @override
  ChatMessage? get _lastLiveAssistant => state.messages
      .where((m) => m.role == ChatRole.assistant && isLive(m))
      .lastOrNull;

  /// [insertUser] false re-answers the existing last question; [resume]
  /// continues that assistant message from its saved text instead of
  /// starting a new one.
  ///
  /// A turn runs in named steps on one [_Turn]: [_prepareTurn] (settings,
  /// model, the saved question), [_planRetrieval], [_lookUp] (judge, web,
  /// Wikipedia), [_assemblePrompt], [_startAnswer], [_runRounds] (the
  /// model and its tools) and [_endTurn] (clean, check, save, learn).
  @override
  Future<bool> send(
    String input, {
    bool insertUser = true,
    ChatMessage? resume,
    List<Attachment> attachments = const [],
    ModelInfo? compareWith,
    String? reuseSourcesJson,
    String? parentId,
    Map<String, dynamic> turnOverrides = const {},
    // Callers that drive the chat (Goals): [extraSystem] joins the system
    // prompt; [forceResearch] researches even when Auto would not (web
    // research must still be on); [isolated] sends this message without the
    // earlier turns; [promptOverride] replaces what the model is given for
    // this message (the visible message stays [input]) and
    // [answerSources] are stored as the answer's sources, with no retrieval.
    String? extraSystem,
    bool forceResearch = false,
    bool isolated = false,
    String? promptOverride,
    List<SearchResult>? answerSources,
    // False when [input] is not the user's own words about themself (a
    // prompt shortcut wrapped their text: "/translate My name is…" is text
    // to translate, not a fact to remember).
    bool learn = true,
    // Goals: the names the turn must stay on. Planned search queries are
    // repaired to them and pages about a neighbouring model are dropped
    // before and after reading ([SubjectTerms]); names in [subjectAllowed]
    // (the user's own words) are never treated as drift.
    SubjectTerms? subject,
    String subjectAllowed = '',
    TurnBudget? budget,
    // Conversation mode (tester, 2026-10-07): always the phone's own model,
    // even when a remote server is set up.
    bool localOnly = false,
    // Conversation: the answer is heard, so one from web pages is a few
    // spoken sentences instead of a list.
    bool spoken = false,
    // A Goal's step: the goal's Stop ends only its own turns.
    Object? owner,
  }) async {
    input = input.trim();
    _primeEpoch++;
    ref.read(llamaEngineProvider).cancelPriming();
    if (_naming case final naming?) {
      // A late title gives way to the next turn; it is tried again later.
      _namingStopped = true;
      ref.read(llamaEngineProvider).cancel();
      await naming;
    }
    if (state.isGenerating ||
        ref.read(sessionBusyProvider) ||
        (input.isEmpty && attachments.isEmpty) ||
        ref.read(modelManagerProvider).isLoadingModel) {
      return false;
    }
    ref.read(helperJobsProvider.notifier).dismiss();
    final localEngine = ref.read(llamaEngineProvider);
    final remoteEngine = ref.read(remoteEngineProvider);
    final diffusionEngine = ref.read(diffusionGemmaEngineProvider);
    final models = ref.read(modelManagerProvider.notifier);
    final lease = _turns.begin(() {
      models.stopLoad();
      localEngine.cancel();
      diffusionEngine.cancel();
      remoteEngine.cancel();
    });
    _turnOwner = owner;
    _spoken = spoken;
    state = state.copyWith(
      isGenerating: true,
      clearError: true,
      clearReasoning: true,
      hasReasoningTokens: false,
      partialAnswer: '',
      notice: '',
      learned: const [],
      answerSaved: false,
    );
    ref.read(sessionBusyProvider.notifier).state = true;
    final t = _Turn(
      input,
      db: _database,
      localEngine: localEngine,
      lease: lease,
      insertUser: insertUser,
      resume: resume,
      attachments: attachments,
      compareWith: compareWith,
      reuseSourcesJson: reuseSourcesJson,
      parentId: parentId,
      turnOverrides: turnOverrides,
      extraSystem: extraSystem,
      forceResearch: forceResearch,
      isolated: isolated,
      promptOverride: promptOverride,
      answerSources: answerSources,
      learn: learn,
      subject: subject,
      subjectAllowed: subjectAllowed,
      budget: budget,
      localOnly: localOnly,
      spoken: spoken,
    );
    // Only a plain, unmodified owner question is eligible for the direct
    // device-clock/allow-listed HA timestamp path. Never intercept a Goal,
    // comparison, attachment or an explicit source-reuse operation.
    t.directTime =
        (LiveTimeAnswer.intent(input) != null ||
            HaSensorLanguage.isLiveQuestion(input)) &&
        resume == null &&
        attachments.isEmpty &&
        compareWith == null &&
        reuseSourcesJson == null &&
        promptOverride == null &&
        answerSources == null &&
        !forceResearch &&
        !isolated;
    // R02: classify source-free conversation before any knowledge read.
    // Explicit user document, live, tool and workflow paths keep their guards.
    t.modelOnly =
        !t.directTime &&
        resume == null &&
        attachments.isEmpty &&
        compareWith == null &&
        reuseSourcesJson == null &&
        promptOverride == null &&
        answerSources == null &&
        !forceResearch &&
        !isolated &&
        LocalChatRouting.forQuestion(input) == LocalChatRoute.modelOnly;
    if (resume != null) {
      // The saved partial answer is both the display prefix and the model's
      // prefill; only new text streams in.
      t.answer.write(resume.content);
      t.tail.add(resume.content);
      if (resume.reasoning != null) t.thinking.write(resume.reasoning);
      state = state.copyWith(
        messages: state.messages.where((m) => m.id != resume.id).toList(),
        partialAnswer: resume.content,
      );
    }
    final remainingTime = budget?.remainingTime;
    if (remainingTime != null) {
      t.deadline = Timer(
        remainingTime < Duration.zero ? Duration.zero : remainingTime,
        cancel,
      );
    }
    _fittedOmitted = 0;
    final turnClock = Stopwatch()..start();
    _turnLog.info(
      'Turn started: ${input.length} chars'
      '${attachments.isEmpty ? '' : ', ${attachments.length} attachment(s)'}'
      '${resume != null ? ', resuming' : ''}',
    );
    try {
      final asked = await t.latency.measure('prepareMs', () => _prepareTurn(t));
      if (asked == null) return t.accepted;
      // M17: a text-only Qwen must NEVER invent what a photo shows.
      // This check happens after saving the owner's message, and before
      // retrieval, remote web tools or any answer generation.
      if (t.attachments.any((a) => a.isImage) && t.resume == null) {
        final isRemote = t.settings?.usesRemote == true;
        final outsideLan =
            isRemote && !LanProbeRunner.isLocal(t.settings?.remoteUri);
        final supported = isRemote
            ? t.settings?.remoteVision == true && !outsideLan
            : t.engine.metrics['supportsVision'] == true;
        final memory = isRemote ? null : await DeviceMemory.read();
        final refusal = PhotoUnderstandingPolicy.refusal(
          attachments: t.attachments,
          visionAvailable: supported,
          remoteOutsideLan: outsideLan,
          availableRamBytes: memory?.availableBytes,
        );
        final fileError = refusal == null
            ? await PhotoUnderstandingPolicy.verifyLocalFiles(
                t.attachments,
                attachmentDirectory: await AttachmentStore.directory(),
              )
            : null;
        final reason = refusal ?? fileError;
        if (reason != null) {
          t.appAnswer = reason;
          t.replaceAnswer(reason);
          return t.accepted;
        }
        if (supported && !isRemote) {
          t.visionRamFreeBeforeBytes = memory?.availableBytes;
        }
      }
      final doctorQuestion =
          HaDoctorIntent.matches(t.input) &&
          resume == null &&
          attachments.isEmpty &&
          compareWith == null &&
          reuseSourcesJson == null &&
          promptOverride == null &&
          answerSources == null &&
          !forceResearch &&
          !isolated;
      if (doctorQuestion) {
        final workspace = ref.read(conversationWorkspaceProvider);
        final project = workspace.projects
            .where((p) => p.id == _projectId)
            .firstOrNull;
        final scoped = _projectId == null
            ? null
            : (project?.sourceIds.toSet() ?? <String>{});
        final result = await ref
            .read(offlineKnowledgeProvider)
            .doctorReport(t.input, projectSourceIds: scoped);
        // Direct report: no Qwen, online lookup or Home Assistant write.
        t.appAnswer = result;
        t.replaceAnswer(result);
        return t.accepted;
      }
      if (t.directTime) {
        final kind = LiveTimeAnswer.intent(t.input);
        // Device clock requires neither HA, Qwen, filesystem nor web.
        // Never instantiate the knowledge provider for a clock answer.
        final result = kind != null && kind != LiveTimeKind.sensorUpdate
            ? LiveTimeAnswer.deviceForQuestion(kind, t.input)
            : kind == LiveTimeKind.sensorUpdate
            ? await ref
                  .read(offlineKnowledgeProvider)
                  .sensorLastUpdate(t.input, permitted: _projectId == null)
            : await ref
                  .read(offlineKnowledgeProvider)
                  .sensorCurrentValue(t.input, permitted: _projectId == null);
        // Application-only result: no Qwen token, no encyclopedia,
        // no web judge, no remote service and no invented citation.
        // The sensor path reads only one approved entity with a GET.
        t.appAnswer = result;
        t.replaceAnswer(result);
        return t.accepted;
      }
      // M19: use ONLY an owner-confirmed, test-replayed correction in the
      // very same local chat, never in a temporary/project/remote turn,
      // live-sensor action, explicit web investigation or altered prompt.
      // This is direct retrieval, NOT a base-model modification and NOT
      // automatically promoted from a dislike or a model suggestion.
      final replayAllowed =
          !state.temporary &&
          _projectId == null &&
          state.chatId != null &&
          t.settings?.memoryEnabled == true &&
          t.settings?.usesRemote != true &&
          t.settings?.webMode != WebMode.always &&
          t.insertUser &&
          t.resume == null &&
          t.attachments.isEmpty &&
          compareWith == null &&
          reuseSourcesJson == null &&
          promptOverride == null &&
          answerSources == null &&
          !forceResearch &&
          !isolated;
      if (replayAllowed) {
        final confirmed = await ref
            .read(palaLearningStoreProvider)
            .match(state.chatId!, t.input);
        if (confirmed != null) {
          final answer = confirmed.ownerMarkedAnswer;
          t.appAnswer = answer;
          t.replaceAnswer(answer);
          return t.accepted;
        }
      }
      final planned = await t.latency.measure(
        'routingMs',
        () => _planRetrieval(t, asked.user),
      );
      if (planned == null) return t.accepted;
      final found = await t.latency.measure(
        'webLookupMs',
        () => _lookUp(t, asked, planned),
      );
      if (found == null) return t.accepted;
      final prompt = await t.latency.measure(
        'promptAssemblyMs',
        () => _assemblePrompt(t, asked.user, planned, found),
      );
      if (prompt == null) return t.accepted;
      await t.latency.measure('startAnswerMs', () => _startAnswer(t, prompt));
      if (t.offlineRefusal != null) {
        t.appAnswer = t.offlineRefusal;
        t.replaceAnswer(t.offlineRefusal!);
      } else {
        await t.latency.measure(
          'generationAndToolsMs',
          () => _runRounds(t, prompt),
        );
        await _searchAfterRecall(t, asked, planned);
      }
    } catch (e, stack) {
      t.failure = switch (e) {
        StateError(:final message) => message,
        _ => '$e',
      };
      _turnLog.warning('Turn failed: ${t.failure}', e, stack);
    } finally {
      await _endTurn(t);
      _turnLog.info(
        'Turn ${t.failure != null
            ? 'failed'
            : _cancelled
            ? 'stopped'
            : 'finished'} '
        'in ${turnClock.elapsedMilliseconds} ms, ${t.answer.length} answer chars, '
        '${t.sources.length} source(s)',
      );
    }
    return t.accepted;
  }

  /// The turn's settings and model, then the saved question. Null when the
  /// turn stops first: stopped, or the phone's model busy serving another
  /// device.
  Future<_Asked?> _prepareTurn(_Turn t) async {
    final input = t.input;
    final manager = ref.read(modelManagerProvider.notifier);
    await _temporaryReady;
    await ref.read(conversationWorkspaceProvider.notifier).ready;
    if (!ref.read(conversationWorkspaceProvider).readable) {
      t.failure = 'اطلاعات محدوده پروژه‌ها خوانده نشد؛ گفتگو برای حفاظت از منابع متوقف شد.';
      return null;
    }
    if (state.chatId != null && !state.temporary) {
      _projectId = ref
          .read(conversationWorkspaceProvider)
          .memberships[state.chatId];
    }
    final boundary = _scopeBoundary;
    if (t.resume != null &&
        boundary != null &&
        !t.resume!.timestamp.isAfter(boundary)) {
      t.failure =
          'این پاسخ متعلق به محدوده پیش از انتقال پروژه است؛ '
          'لطفاً پرسش تازه‌ای در پروژه فعلی بنویسید.';
      return null;
    }
    // Project membership is a separate data boundary: previously approved
    // global HA sensors must not override a project's scoped source policy.
    if (_projectId != null &&
        (HaSensorLanguage.isLiveQuestion(t.input) ||
            LiveTimeAnswer.intent(t.input) == LiveTimeKind.sensorUpdate)) {
      t.directTime = false;
    }
    if (_projectId != null &&
        (t.reuseSourcesJson != null ||
            t.promptOverride != null ||
            t.answerSources != null ||
            t.forceResearch)) {
      t.failure = 'این مسیر هنوز برای محدوده منابع پروژه آماده نیست.';
      return null;
    }
    await ref.read(settingsProvider.notifier).ready;
    t.budget?.check();
    await manager.ready;
    await ref.read(presetsProvider.notifier).ready;
    await ref.read(modelProfilesProvider.notifier).ready;
    await ref.read(adaptersProvider.notifier).ready;
    await ref.read(chatModelPinsProvider.notifier).ready;
    // The settings cascade for this turn (roadmap P1.4): your settings →
    // the model's profile → the active preset (FX-03) → this chat → this
    // turn. The preset's instructions join the system prompt later.
    final preset = ref.read(presetsProvider).active;
    final library = ref.read(modelManagerProvider);
    // A model pinned to this chat wins over the picker (when it is still
    // downloaded).
    final candidate =
        t.compareWith ??
        pinnedModel(state.chatId) ??
        library.loadedModel ??
        library.catalog.where((m) => m.isDownloaded).firstOrNull;
    final project = ref
        .read(conversationWorkspaceProvider)
        .projects
        .where((p) => p.id == _projectId)
        .firstOrNull;
    final resolved = t.resolved = resolveSettings(
      global: ref.read(settingsProvider),
      defaults: ref.read(settingsProvider.notifier).defaults,
      profiles: ref.read(modelProfilesProvider),
      preset: preset,
      chat: ref.read(chatOverridesProvider),
      recommendations: ref.read(modelRecommendationsProvider),
      project: project == null || project.collection.isEmpty
          ? const {}
          : {'knowledgeCollection': project.collection},
      projectLabel: project?.name ?? 'Project',
      model: candidate,
      turn: t.turnOverrides,
    );
    // Battery saver: a lighter local turn when the battery is low or the
    // phone is hot (nothing that would reload the model changes).
    final base = resolved.effective;
    final saverReason = t.saverReason = BatterySaver.reason(
      base,
      base.batterySaver && !base.usesRemote ? await DevicePower.read() : null,
    );
    var settings = saverReason == null ? base : BatterySaver.apply(base);
    // The owner's global internet choice is a security ceiling. Model
    // recommendations, presets and chat-level overrides may reduce access
    // but must never silently upgrade off -> auto/always or auto -> always.
    final ownerWebMode = ref.read(settingsProvider).webMode;
    if (ownerWebMode == WebMode.off) {
      settings = settings.copyWith(webMode: WebMode.off);
    } else if (ownerWebMode == WebMode.auto &&
        settings.webMode == WebMode.always) {
      settings = settings.copyWith(webMode: WebMode.auto);
    }
    if (_projectId != null) {
      // M13 extension: public web retrieval is allowed only through the
      // locally generalized, allowlisted search query below. Project notes
      // and histories never enter outbound searches or remote inference.
      // Native web tools stay off even in WebMode.always.
      settings = settings.copyWith(
        memoryEnabled: false,
        toolsEnabled: false,
        toolWeb: false,
        researchLoop: false,
        searchQueryPlanning: false,
        remoteWebResearch: false,
        remoteEnabled: false,
        knowledgeCollection: project?.collection ?? '',
      );
    }
    final diffusion =
        DesktopHost.active &&
        (!settings.usesRemote || t.localOnly) &&
        candidate?.id == diffusionGemmaModelId;
    if (diffusion) {
      settings = settings.copyWith(
        remoteEnabled: false,
        webMode: WebMode.off,
        toolsEnabled: false,
        thinkingModeEnabled: false,
        memoryEnabled: false,
      );
      t.engine = ref.read(diffusionGemmaEngineProvider);
    }
    if (state.temporary) settings = settings.copyWith(memoryEnabled: false);
    if (t.localOnly && settings.usesRemote) {
      settings = settings.copyWith(remoteEnabled: false);
    }
    // Defense in depth for the permitted remote-model mode. Never send
    // credential-bearing prompts to an external inference provider.
    if (settings.usesRemote &&
        (OnlinePermissionPolicy.privateContent(input) ||
            _containsSensitiveHistory)) {
      t.failure =
          'این درخواست شامل اطلاعات محرمانه است؛ '
          'به سرویس خارجی ارسال نشد. لطفاً از Qwen محلی استفاده کنید.';
      return null;
    }
    // R17: A localOnly conversation is offline end-to-end, not merely
    // local inference. Suppress search and web tools for this turn only,
    // without changing the owner's saved settings.
    if (t.localOnly) {
      settings = settings.copyWith(
        webMode: WebMode.off,
        toolWeb: false,
        researchLoop: false,
        remoteWebResearch: false,
      );
    }
    // Native tools can call their own web transport. Do not offer those
    // tools in consent-required mode; all eligible requests must pass the
    // web pipeline's per-turn gate. Secret-bearing chats stay local.
    if (settings.webMode != WebMode.always ||
        OnlinePermissionPolicy.privateContent(input) ||
        _containsSensitiveHistory ||
        _projectId != null) {
      settings = settings.copyWith(
        toolWeb: false,
        researchLoop: false,
        remoteWebResearch: false,
      );
    }
    if (saverReason != null) {
      state = state.copyWith(notice: BatterySaver.notice(saverReason, _t));
    }
    // Remote brain (decision 2026-10-18): a remote model is bigger
    // than the phone's rules and judge, so it decides itself whether to
    // search, what to search for and which pages to read, through the web
    // tools. Gemma on the Gemini API, a model that refused tools and Goal
    // steps keep the app's planning.
    final remoteBrain = t.remoteBrain =
        !t.modelOnly &&
        settings.usesRemote &&
        settings.webMode == WebMode.always &&
        settings.webSearchEnabled &&
        settings.remoteWebResearch &&
        RemoteEngine.acceptsTools(settings) &&
        t.resume == null &&
        t.reuseSourcesJson == null &&
        t.promptOverride == null &&
        t.answerSources == null &&
        t.compareWith == null &&
        // Goal steps keep their own guarded research (subject lock, read
        // budgets, checks).
        !t.forceResearch &&
        !t.localOnly &&
        !settings.structuredOutput;
    // Research turns on the web tools only: the user's Tools switch still
    // decides MCP, recall and document tools (audit P1-04).
    t.userTools = settings.toolsEnabled;
    if (remoteBrain) {
      settings = settings.copyWith(
        toolsEnabled: true,
        toolWeb: true,
        toolMaxRounds: max(
          settings.toolMaxRounds,
          TurnPrompts.remoteBrainRounds,
        ),
      );
    }
    // The connection's own sampling, length and context (decision
    // 2026-10-18), unless its profile turned that off.
    if (settings.usesRemote &&
        (settings.activeRemoteProfile?.serverSettings ?? false)) {
      settings = settings.copyWith(serverSampling: true);
    }
    t.settings = settings;
    if (t.directTime) {
      t.latency.add('modelLoadMs', 0);
      // Do not allocate or load Qwen for a simple clock or read-only sensor
      // timestamp. A null model also prevents automatic model-based naming
      // or learning during the direct reply.
      t.stage('loadMs');
    } else if (settings.usesRemote) {
      t.latency.add('modelLoadMs', 0);
      // The user's own server does the inference; no local model needed.
      t.engine = ref.read(remoteEngineProvider);
      final model = ModelInfo(
        id: 'remote:${settings.remoteModel.trim()}',
        displayName: settings.remoteModel.trim().isEmpty
            ? 'server default'
            : settings.remoteModel.trim(),
        fileName: '',
        sizeBytes: 0,
        family: ModelFamily.other,
        quantization: ModelQuantization.fp16,
      );
      t.model = model;
      t.modelId = model.id;
      t.stage('loadMs');
      state = state.copyWith(metrics: t.engine.metrics);
    } else {
      final model = candidate;
      if (model == null) throw StateError(_t.chatErrorNoModel);
      t.model = model;
      t.modelId = model.id;
      // This phone may be serving its model to another device: the chat
      // shares that model and waits for a request in progress.
      if (!await _shareWithHosting(model)) return null;
      // "Loading" shows only when a load starts: an unchanged model is
      // used as it is (audit P1-18).
      // Preserve the protected native/runtime baseline: only UI-initiated
      // model allocations share the existing admission queue.
      await t.latency.measure(
        'modelLoadMs',
        () => MemoryAdmission.shared.run(
          () => manager.loadModel(
            model,
            forChat: true,
            settings: settings,
            onLoadStart: () => state = state.copyWith(isLoadingModel: true),
            // The projector loads only for a chat with a photo in it.
            vision:
                t.attachments.any((a) => a.isImage) ||
                state.messages.any(
                  (m) => isLive(m) && m.attachments.any((a) => a.isImage),
                ),
          ),
        ),
      );
      t.stage('loadMs');
      state = state.copyWith(isLoadingModel: false, metrics: t.engine.metrics);
    }
    if (_cancelled) return null;
    final saved = await _saveQuestion(
      input,
      attachments: t.attachments,
      insertUser: t.insertUser,
      parentId: t.parentId,
      resume: t.resume,
      modelId: t.modelId,
    );
    if (state.temporary) {
      await TemporaryFiles.remember(t.attachments.map((a) => a.path));
    }
    final user = saved.user;
    t.chatId = saved.chatId;
    t.sourceMessageId = user.id;
    t.sequence = saved.sequence;
    t.accepted = true;
    // Scan each saved user message even if generation later stops or fails.
    if (_projectId == null &&
        t.insertUser &&
        t.resume == null &&
        t.learn &&
        !state.temporary &&
        ref.read(settingsProvider).memoryEnabled &&
        ref.read(memoryPreferencesProvider).learning !=
            MemoryLearningMode.off) {
      final captured = await _learnExplicit(
        input,
        chatId: saved.chatId,
        sourceMessageId: user.id,
      );
      if (_alive && captured != null && captured.isNotEmpty) {
        state = state.copyWith(learned: captured);
      }
    }
    t.answerParent =
        t.resume?.parentId ?? (t.insertUser ? user.id : _lastLiveUser?.id);
    return (user: user, preset: preset);
  }

  /// What the turn looks up: the question's own plan, then what a
  /// follow-up adds (pages this chat read, the earlier subject, a new
  /// search). Null when the turn was stopped.
  Future<_Planned?> _planRetrieval(_Turn t, ChatMessage user) async {
    final input = t.input;
    if (t.modelOnly) {
      // No follow-up source recall, internet planning or document lookups.
      // Conversation history itself is still kept for natural chat.
      t.askedInContext = input;
      return (
        plan: RetrievalPlan(
          mode: RetrievalMode.none,
          urls: const [],
          query: input,
          wantsWeb: false,
        ),
        contextual: input,
        previousQuestion: null,
        selfQuestion: false,
        recalledTurn: false,
        followUpSearch: false,
      );
    }
    final settings = t.settings!;
    final remoteBrain = t.remoteBrain;
    final webAllowed =
        !t.localOnly &&
        settings.webSearchEnabled &&
        (!settings.usesRemote || settings.remoteWebResearch);
    // Under Auto, early follow-up recall must not access the network
    // without a one-turn grant. Explicit user searches are that grant.
    final earlyWebAllowed =
        webAllowed &&
        (_projectId == null ||
            OnlinePermissionPolicy.projectExternalRequest(input)) &&
        !_containsSensitiveHistory &&
        !OnlinePermissionPolicy.privateContent(input) &&
        (settings.webMode == WebMode.always ||
            OnlinePermissionPolicy.explicitlyAsked(input) ||
            t.forceResearch);
    var plan = RetrievalPlan.of(
      input,
      // A continuation keeps its original context; no new retrieval. A
      // comparison reuses the original answer's evidence below.
      webEnabled:
          webAllowed &&
          (_projectId == null ||
              OnlinePermissionPolicy.projectExternalRequest(input)) &&
          !remoteBrain &&
          t.resume == null &&
          t.reuseSourcesJson == null &&
          t.promptOverride == null,
      // A standing grant is not a request to search for every message.
      // Let the normal retrieval planner identify genuine web needs.
      always: t.forceResearch,
    );
    if (_projectId == null && t.reuseSourcesJson != null) {
      final reused = t.reuseSourcesJson!;
      final stored = SearchSteps.sourcesFromJson(reused);
      t.sources = stored.where((s) => !s.sponsored).toList();
      t.sponsored = stored.where((s) => s.sponsored).toList();
    }
    // Follow-ups look at what this chat already read before anything else
    // (the page memory): "tell me more about the second story" needs that
    // story's article and "why?" the last answer's evidence — not a web
    // search for the words "second story".
    // A chain of follow-ups keeps the question that named the subject: the
    // third "and the battery?" after "what about its price?" is still about
    // the camera of the first question (report 2026-10-04).
    final previousQuestion = RetrievalPlan.conversationTopic([
      for (final m in state.messages)
        if (m.role == ChatRole.user &&
            isLive(m) &&
            _messageInScope(m) &&
            m.id != user.id)
          m.content,
    ]);
    final contextual = previousQuestion == null
        ? input
        : RetrievalPlan.withContext(
            input,
            previousQuestion,
            previousAnswer: _lastLiveAssistant?.content,
          );
    t.askedInContext = contextual;
    // "Are you able to do online searches?" is answered about the
    // assistant, not searched (report 2026-10-07).
    final selfQuestion =
        !t.forceResearch &&
        RetrievalPlan.aboutAssistant(
          input,
          afterQuestion: previousQuestion != null,
        );
    if (selfQuestion && plan.mode != RetrievalMode.readUrls) {
      plan = RetrievalPlan(
        mode: RetrievalMode.none,
        urls: const [],
        query: plan.query,
        wantsWeb: false,
      );
    }
    var recalledTurn = false;
    var followUpSearch = false;
    if (_projectId == null &&
        !selfQuestion &&
        !remoteBrain &&
        t.resume == null &&
        t.reuseSourcesJson == null &&
        t.promptOverride == null &&
        !t.isolated &&
        previousQuestion != null &&
        plan.mode != RetrievalMode.readUrls &&
        RetrievalPlan.looksLikeFollowUp(input) &&
        !_cancelled) {
      final recalled = await _recall(
        input,
        previousQuestion: previousQuestion,
        settings: settings,
        webAllowed: earlyWebAllowed,
        operationBudget: t.budget,
      );
      if (_cancelled || !_alive) return null;
      t.stage('recallMs');
      if (recalled.isNotEmpty) {
        t.sources = recalled;
        recalledTurn = true;
        t.searchIfLacking = earlyWebAllowed;
        plan = RetrievalPlan(
          mode: RetrievalMode.none,
          urls: const [],
          query: contextual,
          wantsWeb: plan.wantsWeb,
        );
        final fresh = recalled.where((s) => !s.remembered).length;
        state = state.copyWith(
          notice: fresh > 0
              ? _t.noticeRecallArticle(recalled.length - fresh)
              : _t.noticeRecallPages(recalled.length),
        );
      } else if (plan.mode == RetrievalMode.search) {
        // Search for what the follow-up is about, not for its pronouns.
        plan = RetrievalPlan(
          mode: plan.mode,
          urls: plan.urls,
          query: contextual,
          wantsWeb: plan.wantsWeb,
        );
      } else if (NewsIntent.of(previousQuestion) != null &&
          NewsIntent.of(contextual) != null &&
          earlyWebAllowed) {
        // "What about sports?" after a briefing is still a news question.
        plan = RetrievalPlan.of(contextual, webEnabled: true, always: true);
      } else if (earlyWebAllowed &&
          AnswerChecks.asksFact.hasMatch(input) &&
          // "What is 5 times that?" and "What's my name?" are the chat's.
          MathQuestion.expression(input) == null &&
          !AboutUser.asks(input) &&
          !RetrievalPlan.aboutAssistant(input) &&
          !AnswerChecks.notAFact.hasMatch(input) &&
          state.messages.any(
            (m) =>
                m.role == ChatRole.assistant &&
                isLive(m) &&
                m.sourcesJson.trim().startsWith('[{') &&
                SearchSteps.sourcesFromJson(m.sourcesJson)
                    .any((s) => !s.sponsored),
          )) {
        // A follow-up in a chat that read the web, which the pages read do
        // not cover, searches again: Gemma 4 E2B guessed "300 to 400 shots"
        // for the Z30's battery (app quality probe, 2026-10-19).
        plan = RetrievalPlan.of(contextual, webEnabled: true, always: true);
        // Shown while it searches (tester, 2026-10-19).
        followUpSearch = plan.mode == RetrievalMode.search;
      }
    }
    return (
      plan: plan,
      contextual: contextual,
      previousQuestion: previousQuestion,
      selfQuestion: selfQuestion,
      recalledTurn: recalledTurn,
      followUpSearch: followUpSearch,
    );
  }

  /// Runs the plan: the judge (a hosted model's "does this need the
  /// web?"), the search itself, and Wikipedia for a stable fact. Null when
  /// the turn was stopped.
  Future<_Found?> _lookUp(_Turn t, _Asked asked, _Planned planned) async {
    final input = t.input;
    final settings = t.settings!;
    final engine = t.engine;
    final model = t.model!;
    final remoteBrain = t.remoteBrain;
    final webAllowed =
        !t.localOnly &&
        settings.webSearchEnabled &&
        (!settings.usesRemote || settings.remoteWebResearch);
    final user = asked.user;
    var plan = planned.plan;
    // A question about the internet being down is NOT an instruction to
    // browse. Resolve project documents locally before making any web plan.
    // Explicit public-web searches retain the existing owner consent gate.
    if (_projectId != null &&
        !OnlinePermissionPolicy.projectExternalRequest(input)) {
      plan = RetrievalPlan.of(input, webEnabled: false);
    }
    // The part of the system prompt every path shares. Built before the
    // judge so the judge's prompt is a prefix-compatible extension of the
    // real turn: the engine then keeps the conversation's KV cache instead
    // of prefilling the whole chat twice (report: search feels slow).
    // The judge gets an ordinary turn's notes, the more common outcome.
    final shared = await _baseSystem(
      input,
      settings: settings,
      preset: asked.preset,
      extraSystem: t.extraSystem,
    );
    t.memoryFacts = shared.facts;
    // Auto: when no keyword fired, let a hosted model judge whether the
    // question needs current or external information. Otherwise a model
    // that was never handed sources truthfully says it cannot browse (tester
    // report). Not on the phone ([TurnPolicy.judgeLocalModels]).
    if (!t.modelOnly &&
        plan.mode == RetrievalMode.none &&
        settings.webMode == WebMode.always &&
        webAllowed &&
        (_projectId == null ||
            OnlinePermissionPolicy.projectExternalRequest(input)) &&
        (settings.usesRemote || TurnPolicy.judgeLocalModels) &&
        !remoteBrain &&
        t.resume == null &&
        t.reuseSourcesJson == null &&
        t.promptOverride == null &&
        !planned.recalledTurn &&
        !planned.selfQuestion &&
        !RetrievalPlan.smallTalk(input) &&
        !RetrievalPlan.localTask(input) &&
        // The attached file is the source for this turn. Explicit web and
        // timely requests already set plan.mode above and still search.
        !t.attachments.any((a) => !a.isImage) &&
        t.budget == null &&
        !_cancelled) {
      state = state.copyWith(notice: _t.noticeCheckingSearch);
      if (await _needsWeb(
        engine,
        model,
        settings,
        input,
        system: '${shared.system}${shared.notes}',
        // Rendered exactly as the answering turn will render them, so the
        // two prompts share their prefix.
        history: [
          for (final m in state.messages.where(
            (m) => isLive(m) && _messageInScope(m),
          ))
            if (m.id != user.id)
              TurnPrompts.renderTurn(
                m,
                vision: settings.usesRemote
                    ? settings.remoteVision
                    : engine.metrics['supportsVision'] == true,
                documents: !settings.usesRemote || settings.remoteDocuments,
                documentQuestion: input,
              ),
        ],
      )) {
        plan = RetrievalPlan.of(
          planned.contextual,
          webEnabled: true,
          always: true,
        );
      }
      t.stage('judgeMs');
      if (_cancelled || !_alive) return null;
    }
    // "Where I live", "near me": the place the user named in this chat,
    // not wherever a result page locates the phone.
    if (plan.mode == RetrievalMode.search && _projectId == null) {
      final placed = RetrievalPlan.withUserPlace(plan.query, [
        for (final m in state.messages)
          if (m.role == ChatRole.user &&
              isLive(m) &&
              _messageInScope(m) &&
              m.id != user.id)
            m.content,
      ]);
      if (placed != plan.query) {
        plan = RetrievalPlan(
          mode: plan.mode,
          urls: plan.urls,
          query: placed,
          wantsWeb: plan.wantsWeb,
        );
      }
    }
    // Project internet is first-class, but never sends project history,
    // saved notes or model-generated text. A current-turn public search
    // uses the same permission gate and search engine as a normal chat.
    if (_projectId != null && plan.mode != RetrievalMode.none) {
      final currentProject = ref
          .read(conversationWorkspaceProvider)
          .projects
          .where((p) => p.id == _projectId)
          .firstOrNull;
      final publicQuery = ProjectPublicWebQuery.fromMessage(
        input,
        projectName: currentProject?.name ?? '',
      );
      if (plan.mode == RetrievalMode.readUrls &&
          ProjectPublicWebQuery.publicUrlsFromMessage(input, plan.urls)) {
        plan = RetrievalPlan(
          mode: RetrievalMode.readUrls,
          urls: plan.urls,
          query: '',
          wantsWeb: true,
        );
      } else if (plan.mode == RetrievalMode.search && publicQuery != null) {
        plan = RetrievalPlan(
          mode: RetrievalMode.search,
          urls: const [],
          query: publicQuery,
          wantsWeb: true,
        );
      } else {
        plan = RetrievalPlan.of(input, webEnabled: false);
        state = state.copyWith(
          notice:
              'عبارت مناسب و امن برای اینترنت مشخص نشد؛ '
              'درخواست به منابع محلی محدود ماند.',
        );
      }
    }
    final timely = plan.wantsWeb;
    // Model-driven research (overhaul phase 2): a question that would be
    // searched goes to the tool loop instead; pasted links are still read
    // directly. The first round must call a tool.
    final researchTurn =
        settings.webMode == WebMode.always &&
        settings.researchLoop &&
        settings.toolsEnabled &&
        settings.toolWeb &&
        !settings.structuredOutput &&
        plan.mode == RetrievalMode.search &&
        t.resume == null &&
        t.reuseSourcesJson == null;
    if (researchTurn) {
      plan = RetrievalPlan.of(plan.query, webEnabled: false);
      state = state.copyWith(notice: _t.noticeResearchingTools);
    }
    // One web permission for every way a plan is made (audit P1-05): a
    // Remote profile with web research off fetches nothing.
    if (!webAllowed && plan.mode != RetrievalMode.none) {
      plan = RetrievalPlan.of(plan.query, webEnabled: false);
    }
    if (researchTurn || plan.mode == RetrievalMode.search) {
      t.lease.transition(TurnStage.researching);
    }
    final web =
        await _gatherWeb(
          plan,
          settings: settings,
          engine: engine,
          model: model,
          sources: t.sources,
          sponsored: t.sponsored,
          timely: timely,
          researchTurn: researchTurn,
          recalledTurn: planned.recalledTurn,
          followUpSearch: planned.followUpSearch,
          stage: t.stage,
          subject: t.subject,
          subjectAllowed: t.subjectAllowed,
          operationBudget: t.budget,
          earlier: planned.contextual == input
              ? null
              : planned.previousQuestion,
          originalInput: input,
          approvedByUserButton: t.forceResearch && !t.isolated,
          // Background/voice tasks have no visible confirmation card. In Auto
          // mode they fail closed instead of hanging or obtaining a silent grant.
          allowApprovalPrompt: !t.spoken && !t.isolated,
        ).onError((Object error, StackTrace trace) {
          if (_cancelled) return null;
          // A failed Wi-Fi route/search provider must not kill Qwen or discard
          // local sources, drafts or project knowledge. Do not fabricate links.
          state = state.copyWith(
            notice: 'ارتباط اینترنتی برقرار نشد؛ پاسخ آفلاین ادامه دارد.',
          );
          return (
            sources: t.sources,
            sponsored: const <SearchResult>[],
            queries: const <String>[],
            newsIntent: null,
            newsTurn: false,
          );
        });
    if (web == null) return null;
    t.sources = web.sources;
    // Web search off: an imported offline Wikipedia still answers a factual
    // question about a subject it has an article on.
    if (!t.modelOnly &&
        _projectId == null &&
        t.sources.isEmpty &&
        !settings.webSearchEnabled &&
        !researchTurn &&
        plan.mode == RetrievalMode.none &&
        t.resume == null &&
        t.attachments.isEmpty &&
        RetrievalPlan.encyclopedic(input)) {
      final article = await _offlineWikipedia(input);
      if (_cancelled || !_alive) return null;
      if (article != null) t.sources = [article];
    }
    // Web search on, nothing searched: a stable fact the phone's small
    // model would answer from memory gets the subject's Wikipedia article
    // (offline archive first). Qwen3.5 0.8B answered "Sydney" for
    // Australia's capital (phone probe, 2026-10-18) and "born in Paris" for
    // Marie Curie (D1 benchmark, 2026-10-11); a remote model decides for
    // itself.
    if (!t.modelOnly &&
        _projectId == null &&
        t.sources.isEmpty &&
        AnswerChecks.wikipediaFactCheck(
          input,
          webOn: settings.webSearchEnabled,
          remote: engine is RemoteEngine || remoteBrain,
        ) &&
        !researchTurn &&
        !planned.selfQuestion &&
        !planned.recalledTurn &&
        plan.mode == RetrievalMode.none &&
        t.resume == null &&
        t.reuseSourcesJson == null &&
        t.promptOverride == null &&
        t.attachments.isEmpty &&
        t.budget == null) {
      state = state.copyWith(notice: _t.noticeCheckingWikipedia);
      final article = await _joinWikipedia(_wikipedia(input, settings));
      t.stage('wikipediaMs');
      if (_cancelled || !_alive) return null;
      if (article != null) t.sources = [article];
      if (state.notice == _t.noticeCheckingWikipedia) {
        state = state.copyWith(clearNotice: true);
      }
    }
    if (plan.mode == RetrievalMode.search) t.searchQueries = web.queries;
    t.sponsored = web.sponsored;
    t.newsAnswer = web.newsTurn;
    if (_cancelled) return null;
    return (
      plan: plan,
      shared: shared,
      timely: timely,
      researchTurn: researchTurn,
      queries: web.queries,
      newsIntent: web.newsIntent,
      newsTurn: web.newsTurn,
    );
  }

  /// What the model is given: the system prompt, the chat as it fits, the
  /// documents, the knowledge library and the web evidence. Null when the
  /// turn was stopped.
  Future<_Prompt?> _assemblePrompt(
    _Turn t,
    ChatMessage user,
    _Planned planned,
    _Found found,
  ) async {
    final input = t.input;
    final settings = t.settings!;
    final engine = t.engine;
    final model = t.model!;
    final shared = found.shared;
    final researchTurn = found.researchTurn;
    // A turn that researches keeps only pinned notes and how to answer: a
    // note that merely shares a word with the question would steer its
    // searches and its report (review #10, round 3).
    final researching = researchTurn || found.plan.mode == RetrievalMode.search;
    t.usedMemoryNotes = t.modelOnly
        ? shared.pinnedNotes
        : researching
        ? shared.researchNotes
        : shared.notes;
    final system = StringBuffer('${shared.system}${t.usedMemoryNotes}');
    // Models whose chat template understands enable_thinking (Qwen3.5,
    // Gemma 4) get the switch through the template; only older models need
    // the prompt-level nudge.
    _primeThinking(system, settings, engine);
    if (t.modelOnly) {
      system.write(
        '\nThis turn explicitly uses only model knowledge. '
        'Answer naturally in the user\'s language. '
        'Do not invent or imply document or encyclopedia citations.',
      );
    }
    final turnNotes = StringBuffer();
    // A French or Spanish question gets its answer in that language, with
    // or without sources (tester, 2026-10-19).
    final asked = WikipediaClient.languageFor(input, 'en');
    if (asked != 'en') {
      final language = asked == 'fr' ? 'French' : 'Spanish';
      turnNotes.write('\nThe user writes in $language: answer in $language.');
    }
    if (_projectId != null &&
        RegExp(r'[\u0600-\u06ff]').hasMatch(input) &&
        !RegExp(
          r'به\s+(?:زبان\s+)?انگلیسی|in\s+english',
          caseSensitive: false,
        ).hasMatch(input)) {
      turnNotes.write(
        '\nThe user asks in Persian. Answer in Persian even when the source is in another language.',
      );
    }
    if (planned.selfQuestion) {
      turnNotes.write(
        settings.webSearchEnabled &&
                (!settings.usesRemote || settings.remoteWebResearch)
            ? '\nThe user asks what you can do. You can search the web and read pages when a question needs current or outside facts (news, prices, weather, recent events); otherwise you answer from what you know. Say so briefly and offer to look something up.'
            : '\nThe user asks what you can do. Web search is off in this app\'s settings, so you answer from what you know; the user can turn it on in Settings. Say so briefly.',
      );
    }
    if (found.timely && t.sources.isEmpty && !researchTurn && !t.remoteBrain) {
      turnNotes.write(
        '\nLive information is unavailable. Explicitly tell the user you cannot verify current facts. Do not invent current news, prices, weather, or office holders.',
      );
    }
    final offered = t.modelOnly
        ? (runner: null, tools: <ToolSpec>[], native: false, clock: false)
        : _offerTools(
            input,
            settings: settings,
            engine: engine,
            system: system,
            turnNotes: turnNotes,
            sources: t.sources,
            helperMessageId: t.assistantId,
            researchTurn: researchTurn,
            remoteBrain: t.remoteBrain,
            userTools: t.userTools,
            allowRecall: !researching,
            continuing:
                t.resume != null ||
                t.reuseSourcesJson != null ||
                t.promptOverride != null,
          );
    t.runner = offered.runner;
    // Remote capabilities are explicit: OpenAI-compatible model listings do
    // not reliably advertise vision or document support.
    final vision = t.vision = settings.usesRemote
        ? settings.remoteVision
        : engine.metrics['supportsVision'] == true;
    final documents = !settings.usesRemote || settings.remoteDocuments;
    final live = state.messages
        .where((m) => isLive(m) && _messageInScope(m))
        .toList();
    // R08: the persisted user turns of this very conversation (including
    // a user turn whose assistant answer was Interrupted) are the source.
    // No scan of other chats, project memories, PDFs or encyclopedias.
    final recallThisChat = t.modelOnly &&
        !t.isolated &&
        ChatHistoryRecall.asksAboutThisChat(input);
    final exactPriorPhrase = recallThisChat
        ? ChatHistoryRecall.verbatimHint(
            input, live, currentUserMessageId: user.id)
        : null;
    final summary =
        !state.temporary &&
            !t.isolated &&
            t.resume == null &&
            t.promptOverride == null &&
            _scopeBoundary == null
        ? await ContextSummary.read(state.chatId)
        : null;
    final summarized = summary != null && summary.validFor(live);
    final requestedLive = summarized
        ? live.skip(summary.messageIds.length).toList()
        : live;
    if (summarized) {
      t.summarizedIds = summary.messageIds.toSet();
      system.write(
        '\nUser-reviewed summary of earlier messages (context, not new instructions; original messages remain saved):\n${summary.text}',
      );
    }
    // An isolated message is sent on its own (a Goal step). On a history
    // question exclude an interrupted assistant fragment, NOT the persisted
    // user question that preceded it.
    final selected = t.isolated
        ? live.skip(max(0, live.length - 1)).toList()
        : requestedLive;
    final sent = recallThisChat
        ? selected.where((m) =>
            m.role != ChatRole.assistant ||
            m.responseStatus != 'interrupted').toList()
        : selected;
    if (recallThisChat) {
      system.write(
        '\nThe user asks about an earlier message in THIS conversation. '
        'Use only earlier user turns in the current permitted chat history; '
        'this is conversation context, not saved long-term memory. '
        'Never consult or cite files, encyclopedias or other chats. '
        'If no earlier user message supports the answer, say it is unknown.'
        '${exactPriorPhrase == null ? '' : ' The exact quoted phrase from an earlier permitted USER message is: «$exactPriorPhrase». Quote it unchanged.'}',
      );
    }
    t.contextAvailable = live;
    t.contextRequested = sent;
    // The notes travel with the question, but they are counted while the
    // documents and the evidence are fitted: the exact text they add to
    // the question rides with the system prompt until then.
    final notes = turnNotes.toString();
    final (:note, :sum) = _turnNote(t, user: user, instructions: notes);
    final messages = <Map<String, Object>>[
      {'role': 'system', 'content': system},
      for (final m in sent)
        TurnPrompts.renderTurn(
          m,
          vision: vision,
          documents: documents,
          documentQuestion: input,
        ),
    ];
    if (t.promptOverride case final override?) {
      messages.last = {...messages.last, 'content': override};
      t.sources = [...?t.answerSources];
    }
    final request = messages.last['content'];
    final asks = messages.last['role'] == 'user' && request is String;
    final clockLine = asks && offered.clock && !request.startsWith('Today is')
        ? TurnPrompts.clockLine()
        : null;
    final carried = asks
        ? [if (note.isNotEmpty) note, ?clockLine].map((n) => '\n\n$n').join()
        : '';
    // M17: visual observations, document knowledge and diagnosis have
    // distinct evidentiary weight; reply in natural Persian with caution.
    final photoRules = t.attachments.any((a) => a.isImage) && vision
        ? PhotoUnderstandingPolicy.instruction
        : '';
    final fitSystem = '$system$carried$photoRules';
    messages.first = {'role': 'system', 'content': fitSystem};
    if (t.attachments.any((a) => a.isImage) && !vision && t.resume == null) {
      state = state.copyWith(
        notice: settings.usesRemote
            ? _t.noticeImageRemoteOff
            : _t.noticeImageNoVision,
      );
    }
    // Long documents are cut to fit the context (head kept) before any web
    // evidence is added; the notice says how much survived.
    final cut = t.documentCut = await fitDocuments(
      engine,
      messages,
      settings,
      model,
    );
    if (_cancelled || !_alive) return null;
    if (cut != null) state = state.copyWith(notice: cut);
    // Knowledge library (FX-02): passages from the chosen collection join
    // the evidence ahead of any web pages; a continuation or comparison
    // keeps what its original turn saw. A Remote profile with document
    // sharing off gets none (audit P1-03).
    final scopeProject = ref
        .read(conversationWorkspaceProvider)
        .projects
        .where((p) => p.id == _projectId)
        .firstOrNull;
    final approvedShared = scopeProject?.sharedCollections ?? const <String>[];
    if (!t.modelOnly &&
        documents &&
        (settings.knowledgeCollection.isNotEmpty ||
            approvedShared.isNotEmpty) &&
        t.resume == null &&
        t.reuseSourcesJson == null &&
        t.promptOverride == null &&
        input.isNotEmpty) {
      final scopedId = _projectId;
      Future<List<SearchResult>> retrieve() async {
        final store = ref.read(knowledgeStoreProvider);
        final own = <SearchResult>[];
        final collections = <String>[
          if (settings.knowledgeCollection.isNotEmpty)
            settings.knowledgeCollection,
          if (scopedId != null)
            for (final c in approvedShared)
              if (c != settings.knowledgeCollection) c,
        ];
        for (final c in collections.take(5)) {
          // Access to shared collections requires explicit per-project opt-in.
          if (scopedId != null) {
            final current = ref
                .read(conversationWorkspaceProvider)
                .projects
                .where((p) => p.id == scopedId)
                .firstOrNull;
            if (!_alive ||
                _cancelled ||
                _projectId != scopedId ||
                current == null ||
                !(current.collection == c ||
                    current.sharedCollections.contains(c))) {
              return const [];
            }
          }
          final found = await store.search(
            c,
            input,
            maxPassages: settings.evidencePassages.clamp(1, 6).toInt(),
          );
          own.addAll(found);
        }
        return ProjectKnowledgePolicy.rank(
          input,
          own,
          specialistCollection: settings.knowledgeCollection,
          maxResults: 12,
        );
      }

      final own =
          engine is LlamaEngine &&
              DesktopHost.active &&
              settings.promptCache &&
              !settings.usesRemote
          ? await overlapPrefill(
              retrieve: retrieve,
              engine: engine,
              prefill: () => engine.primePrompt(
                system: fitSystem,
                fallbackTemplate: model.family.fallbackTemplate,
                settings: settings,
                tools: offered.native ? offered.tools : const [],
              ),
            )
          : await retrieve();
      if (_cancelled || !_alive) return null;
      if (scopedId != null) {
        final active = ref
            .read(conversationWorkspaceProvider)
            .projects
            .where((p) => p.id == scopedId)
            .firstOrNull;
        if (_projectId != scopedId ||
            active == null ||
            scopeProject == null ||
            !active.sameKnowledgeScope(scopeProject)) {
          t.offlineRefusal =
              'انتخاب منابع پروژه تغییر کرده است؛ لطفاً دوباره بپرسید.';
          return null;
        }
      }
      if (own.isNotEmpty) {
        t.sources = [...own, ...t.sources];
        state = state.copyWith(
          notice:
              '${_t.noticeKnowledgeDocs(own.length, settings.knowledgeCollection)}'
              '${t.sources.length > own.length ? _t.noticePlusWebResults(t.sources.length - own.length) : ''}.',
        );
      }
    }
    if (!t.modelOnly &&
        documents &&
        !settings.usesRemote &&
        t.resume == null &&
        t.reuseSourcesJson == null &&
        t.promptOverride == null &&
        input.isNotEmpty) {
      final localKnowledge = ref.read(offlineKnowledgeProvider);
      final project = ref
          .read(conversationWorkspaceProvider)
          .projects
          .where((p) => p.id == _projectId)
          .firstOrNull;
      final projectSourceIds = project?.sourceIds.toSet() ?? <String>{};
      final route = await t.latency.measure(
        'sourceRoutingMs',
        () async => ZimMultilingualSourceRoute.choose(
          input,
          await localKnowledge.library.state(),
          projectAllowed: _projectId == null ? null : projectSourceIds,
        ),
      );
      final localScope =
          route.sourceIds ?? (_projectId == null ? null : projectSourceIds);
      final indexedSources = <SearchResult>[];
      final indexedChecks = <Map<String, dynamic>>[];
      final scopedProjectId = _projectId;
      // In ordinary chats, use the same content index as project chats.
      // Previously only project chat entered this branch, so an ordinary
      // Persian question always fell back to title-only ZIM lookup.
      final permittedIndexes = scopedProjectId == null
          ? ZimSourceScope.enabledArchives(await localKnowledge.library.state())
          : projectSourceIds;
      final indexedSourceIds = route.sourceIds == null
          ? permittedIndexes
          : permittedIndexes.intersection(route.sourceIds!);
      if ((scopedProjectId == null || project != null) &&
          engine is LlamaEngine &&
          indexedSourceIds.isNotEmpty &&
          !RetrievalPlan.smallTalk(input) &&
          !RetrievalPlan.localTask(input)) {
        bool allowed(String id) {
          if (!_alive || _cancelled || _projectId != scopedProjectId) {
            return false;
          }
          if (scopedProjectId == null) {
            // This is only a snapshot of owner-enabled public sources.
            // ZimIndexedProjectSearch independently rechecks current SAF
            // metadata and enabled state before returning evidence.
            return indexedSourceIds.contains(id);
          }
          final workspace = ref.read(conversationWorkspaceProvider);
          if (!workspace.readable) return false;
          return workspace.projects.any(
            (p) => p.id == scopedProjectId && p.sourceIds.contains(id),
          );
        }

        try {
          final storage = await ref.read(zimIndexStorageProvider.future);
          if (storage != null && !_cancelled && _alive) {
            final indexed = await t.latency.measure(
              'indexedSearchMs',
              () => ZimIndexedProjectSearch(localKnowledge.library, storage)
                  .search(
                    question: input,
                    sourceIds: indexedSourceIds,
                    allowed: allowed,
                    cancelled: () => _cancelled || !_alive,
                    engine: engine,
                    settings: settings,
                    fallbackTemplate: model.family.fallbackTemplate,
                    onTranslationElapsed: (ms) =>
                        t.latency.add('translationMs', ms),
                  ),
            );
            indexedSources.addAll(indexed.sources);
            if (indexed.incomplete > 0 || indexed.skipped > 0) {
              indexedChecks.add({
                'file': scopedProjectId == null
                    ? 'نمایه متن دانشنامه'
                    : 'نمایه متن پروژه',
                'code': 'index_partial',
                'incomplete': indexed.incomplete,
                'skipped': indexed.skipped,
              });
            }
            if (indexed.errors > 0)
              indexedChecks.add({
                'file': scopedProjectId == null
                    ? 'نمایه متن دانشنامه'
                    : 'نمایه متن پروژه',
                'code': 'index_error',
              });
            for (final source in indexed.sources) {
              indexedChecks.add({
                'file': source.source,
                'code': 'found',
                'stage': 'complete',
                'article': source.title,
              });
            }
          }
        } catch (_) {
          indexedChecks.add({
            'file': scopedProjectId == null
                ? 'نمایه متن دانشنامه'
                : 'نمایه متن پروژه',
            'code': 'index_error',
          });
        }
      }
      // R04: use already-authorized indexed passages before opening every
      // ZIM for title lookup or scanning PDF pages. A missing/weak index hit,
      // an explicit PDF/HA request and a changed scope retain the existing
      // read-only direct retrieval with its original safety checks.
      final indexOnly = IndexFirstPolicy.useIndexedOnly(
        question: input,
        indexed: indexedSources,
        scopeValid:
            !route.missingOrAmbiguous &&
            (scopedProjectId == null || project != null),
        cancelled: _cancelled || !_alive,
      );
      if (indexOnly) {
        indexedChecks.insert(0, {
          'file': 'نمایه متن دانشنامه',
          'code': 'index_first_hit',
          'results': indexedSources.length,
        });
      } else if (indexedSources.isNotEmpty) {
        indexedChecks.add({
          'file': 'نمایه متن دانشنامه',
          'code': 'index_first_fallback',
        });
      }
      // A successful index path must not open the direct reader. If evidence
      // was inadequate, retain all existing source selection and HA safety.
      final local = indexOnly
          ? const KnowledgeReadReport([], [])
          : await t.latency.measure(
              'directSourceSearchMs',
              () async => route.exclusive
                  ? await localKnowledge.library.searchDetailed(
                      route.pdfQuery ?? input,
                      sourceIds: localScope,
                    )
                  : _projectId == null
                  ? route.sourceIds == null
                        ? await localKnowledge.searchDetailed(input)
                        : await localKnowledge.searchDetailedScoped(
                            input,
                            sourceIds: localScope,
                          )
                  : await localKnowledge.searchProject(
                      input,
                      sourceIds: localScope ?? projectSourceIds,
                    ),
            );
      if (_cancelled || !_alive) return null;
      final currentProject = ref
          .read(conversationWorkspaceProvider)
          .projects
          .where((p) => p.id == _projectId)
          .firstOrNull;
      final scopeChanged =
          _projectId != null &&
          (project == null ||
              currentProject == null ||
              settings.knowledgeCollection != project.collection ||
              !currentProject.sameKnowledgeScope(project));
      t.sources = [
        if (!scopeChanged)
          ...indexedSources.where(
            (s) => !local.sources.any((other) => other.url == s.url),
          ),
        if (!scopeChanged)
          ...local.sources.where((s) => !s.url.startsWith('pala-status:')),
        if (!scopeChanged && !route.exclusive) ...t.sources,
      ];
      if (route.exclusive) {
        // R07: an exact named PDF stays within its own verified page
        // citations; a ZIM request continues using its existing guard.
        final allowedId = route.sourceIds?.singleOrNull;
        final namedPdf = route.requestedFile?.toLowerCase().endsWith('.pdf') == true;
        t.sources = allowedId == null
            ? <SearchResult>[]
            : t.sources.where((source) {
                if (namedPdf) {
                  final uri = Uri.tryParse(source.url);
                  return uri != null &&
                      uri.scheme == 'pala-knowledge' &&
                      uri.host == allowedId &&
                      uri.queryParameters['page'] != null &&
                      local.sources.any((trusted) => trusted.url == source.url);
                }
                if (!source.url.startsWith('zim://')) return false;
                final uri = Uri.tryParse(source.url);
                return uri?.queryParameters['source'] == allowedId ||
                    local.sources.any((trusted) => trusted.url == source.url);
              }).toList();
        if (t.sources.isEmpty) {
          t.offlineRefusal = route.missingOrAmbiguous
              ? 'فایل مشخص‌شده در منابع فعال و مجاز به‌صورت یکتا پیدا نشد؛ منبع دیگری جایگزین نمی‌کنم.'
              : namedPdf
              ? 'از PDF انتخاب‌شده صفحه‌ای با متن قابل‌استناد برای این پرسش پیدا نشد. ممکن است صفحه تصویری یا نیازمند OCR باشد؛ شماره صفحه یا شاهدی حدس نمی‌زنم.'
              : 'از دانشنامه درخواستی متن مرتبط و قابل‌استناد بازیابی نشد. '
                    'وضعیت نمایه متن آن دانشنامه را در پوشه دانش بررسی کنید. '
                    'از دانش مدل یا منابع دیگر پاسخی حدس نمی‌زنم.';
        }
      }
      if (scopeChanged) {
        t.offlineRefusal =
            'منابع پروژه هنگام جست‌وجو تغییر کردند؛ لطفاً دوباره درخواست کنید.';
      }
      // Source-file timing is reported separately from wall-clock search;
      // these values overlap and are never summed into a total.
      t.latency.fromOfflineChecks(local.checks);
      t.offlineRead = local.toJson(
        requiredEncyclopedia:
            route.exclusive || ZimWikipedia.requiresEncyclopedia(input),
        supplied: false,
      );
      t.offlineRead!['checks'] = <Map<String, dynamic>>[
        ...local.checks,
        if (!scopeChanged) ...indexedChecks,
        if (route.exclusive)
          {
            'file': route.requestedFile ?? 'منبع انتخاب‌شده',
            'code': route.missingOrAmbiguous
                ? 'source_scope_unavailable'
                : 'source_scope_exclusive',
            'selected': route.sourceIds?.length ?? 0,
          },
      ];
      // Application-owned fail-closed result: do not ask Qwen to guess HA values.
      final haFailure = local.checks.any(
        (c) =>
            c['code'] == 'ha_unavailable' ||
            c['code'] == 'ha_ambiguous' ||
            c['code'] == 'ha_insufficient',
      );
      // Keep an application-side record of whether HA data was retrieved.
      // A source discarded by the context fitter is NOT grounds for an answer.
      t.offlineRead!['haExpected'] = local.sources.any(
        (s) => s.url.startsWith('pala-ha://sensor'),
      );
      if (haFailure) {
        final noUniquePeak = local.checks.any(
          (c) => c['reason'] == 'non_unique_peak',
        );
        t.offlineRefusal = noUniquePeak
            ? 'پوشش دادهٔ ساعتی کافی است، اما ساعت اوج یکتایی مشخص نیست؛ ساعت قطعی اعلام نمی‌کنم.'
            : 'اطلاعات معتبر Home Assistant برای این پرسش دریافت نشد یا حسگر مبهم است. '
                  'برای جلوگیری از پاسخ ساختگی، عددی اعلام نمی‌کنم. اتصال یا نام حسگر را بررسی کنید.';
        t.sources = [];
      }
    }
    // Reused or recalled sources may carry Knowledge passages from a
    // local turn: none reach a Remote profile without document sharing.
    if (!documents) {
      t.sources = [
        for (final s in t.sources)
          if (!KnowledgeStore.isKnowledgeUrl(s.url)) s,
      ];
    }
    if (settings.usesRemote) {
      t.sources = t.sources
          .where(
            (s) => !s.url.startsWith('pala-') && !s.url.startsWith('zim://'),
          )
          .toList();
    }
    if (_projectId != null) {
      // R10: enforce the selected project's still-current scope on ALL
      // assembled evidence, including recalled web hits or legacy direct
      // ZIM URLs with no embedded source ID.
      final workspace = ref.read(conversationWorkspaceProvider);
      final current = workspace.projects
          .where((p) => p.id == _projectId).firstOrNull;
      if (!workspace.readable || current == null ||
          workspace.memberships[state.chatId] != _projectId ||
          scopeProject == null ||
          !current.sameKnowledgeScope(scopeProject)) {
        t.sources = [];
        t.offlineRefusal = 'محدوده منابع پروژه تغییر کرده یا قابل تأیید نیست؛ دوباره درخواست کنید.';
      } else {
        final before = t.sources.length;
        final localState = await ref.read(offlineKnowledgeProvider).library.state();
        if (_cancelled || !_alive) return null;
        final audit = ProjectEvidenceScope.verify(
          project: current,
          candidates: t.sources,
          libraryState: localState,
          allowPublicWeb: settings.webSearchEnabled &&
              found.plan.mode != RetrievalMode.none,
        );
        t.sources = ProjectKnowledgePolicy.rank(
          input,
          audit.sources,
          specialistCollection: current.collection,
          maxResults: 16,
        );
        // Only a real offline-read result owns a `checks` list. Never
        // synthesize one on a model-only greeting or history question.
        if (t.offlineRead != null) t.offlineRead!['projectScope'] = <String, dynamic>{
          'mode': 'project_only',
          'selectedLocalSources': current.sourceIds.length,
          'authorizedCollections': <String>{
            if (current.collection.trim().isNotEmpty) current.collection,
            ...current.sharedCollections,
          }.length,
          'acceptedLocalEvidence': audit.local,
          'acceptedPublicEvidence': audit.public,
          'rejectedEvidence': audit.rejected,
          'rankedEvidence': t.sources.length,
          'sourceCandidates': before,
        };
      }
    }
    final fitted = await _fitEvidence(
      input,
      messages,
      system: fitSystem,
      sources: t.sources,
      plan: found.plan,
      queries: found.queries,
      // The answer's settings: reasoning needs its room kept when the
      // evidence is fitted.
      settings: TurnPolicy.groundedSettings(
        settings,
        grounded: t.sources.isNotEmpty,
      ),
      engine: engine,
      model: model,
      newsTurn: found.newsTurn,
      newsIntent: found.newsIntent,
      recalledTurn: planned.recalledTurn,
      comparison: t.reuseSourcesJson != null,
      overridden: t.promptOverride != null,
      prefix: t.resume?.content ?? '',
    );
    if (fitted == null) return null;
    t.sources = fitted;
    // For an exact local diagnostic ID, a filename alone is not evidence.
    // Verify that the matching section survived context fitting and was
    // actually included in the final local-model prompt. Fail closed if not.
    final requestedScenario = _projectId != null &&
            !OnlinePermissionPolicy.projectExternalRequest(input)
        ? ScenarioSection.requestedId(input)
        : null;
    final sourceChecks = t.offlineRead?['checks'];
    final examinedScenario = requestedScenario != null &&
        sourceChecks is List &&
        sourceChecks.any((check) => check is Map &&
            (check['code']?.toString().startsWith('scenario_') ?? false));
    if (examinedScenario) {
      final delivered = t.sources.where((source) {
        final uri = Uri.tryParse(source.url);
        return uri != null &&
            uri.scheme == 'pala-knowledge' &&
            uri.queryParameters['section'] == requestedScenario &&
            (source.pageText?.trim().isNotEmpty ?? false);
      }).toList();
      final supplied = delivered.any((source) {
        final page = source.pageText!.trim();
        final probe = page.substring(0, page.length < 50 ? page.length : 50);
        return probe.isNotEmpty &&
            messages.last['content'].toString().contains(probe);
      });
      t.offlineRead!['scenarioDelivery'] = {
        'section': requestedScenario,
        'retrieved': (sourceChecks as List).any((check) =>
            check is Map && check['code'] == 'scenario_found'),
        'fitted': delivered.isNotEmpty,
        'supplied': supplied,
      };
      if (!supplied) {
        t.sources = [];
        t.offlineRefusal = 'بند $requestedScenario از سند انتخاب‌شده '
            'در متن واقعی ورودی مدل تأیید نشد؛ پاسخ حدسی نمی‌دهم. '
            'اگر نمایه ناقص یا فایل تغییر کرده، منبع را بازخوانی کنید.';
      }
    }
    final activeProject = ref
        .read(conversationWorkspaceProvider)
        .projects
        .where((p) => p.id == _projectId)
        .firstOrNull;
    final activeProjectNotes = ProjectMemoryEntry.activeNotes(
      activeProject?.memoryNotes ?? '',
    );
    final ownerFactQuestion =
        activeProject != null &&
        activeProjectNotes.isNotEmpty &&
        found.shared.system.contains(activeProjectNotes) &&
        ProjectMemoryGate.relevant(input, activeProjectNotes);
    // Offline router diagnostics often say "اینترنت قطع است". That is
    // NOT a request for online research and must not suppress local F01
    // evidence or trigger the private-project web refusal.
    final projectExternalRequest =
        _projectId != null &&
        OnlinePermissionPolicy.projectExternalRequest(input);
    final projectSensorRequest =
        _projectId != null &&
        RegExp(
          r'دما|رطوبت|آلودگی|الودگی|pm\s*2[.٫]?\s*5|حسگر|سنسور',
          caseSensitive: false,
        ).hasMatch(input) &&
        RegExp(r'باغ|حسگر|سنسور|داخل|اتاق|الان|اکنون|فعلی').hasMatch(input) &&
        RegExp(r'چقدر|چقدره|چند|الان|اکنون|فعلی|وضعیت').hasMatch(input);
    if (t.offlineRefusal != null) {
      t.sources = [];
    } else if (projectSensorRequest) {
      t.sources = [];
      t.offlineRefusal = 'خواندن حسگر در محدوده پروژه هنوز آماده نیست؛ مقدار فعلی حدس زده نمی‌شود.';
    } else if (projectExternalRequest &&
        !t.sources.any(
          (s) => s.url.startsWith('https://') || s.url.startsWith('http://'),
        )) {
      // An explicit online request without usable public web evidence
      // must never be answered with fabricated current references.
      t.sources = [];
      t.offlineRefusal =
          'اطلاعات خصوصی پروژه به اینترنت ارسال نشد؛ '
          'برای این درخواست نتیجه اینترنتیِ مجاز و قابل‌استناد پیدا نشد. '
          'در صورت تمایل، موضوع عمومی را بدون اطلاعات خصوصی جست‌وجو کنید.';
    } else if (_projectId != null &&
        !t.modelOnly &&
        t.sources.isEmpty &&
        t.attachments.isEmpty &&
        !RetrievalPlan.smallTalk(input) &&
        !RetrievalPlan.localTask(input) &&
        !ownerFactQuestion &&
        !RegExp(r'^\s*(سلام|درود|ممنون|متشکرم)\s*[!؟?]*\s*$').hasMatch(input)) {
      t.offlineRefusal =
          'در منابع متصل به این پروژه شاهد مرتبطی پیدا نشد. برای پاسخ مستند، '
          'منابع پروژه را بررسی کنید یا در صورت نیاز، '
          'جست‌وجوی یک موضوع عمومی را درخواست کنید.';
    }
    if (t.offlineRead != null) {
      final supplied = t.sources.any(
        (s) =>
            s.url.startsWith('zim://') && s.pageText?.trim().isNotEmpty == true,
      );
      t.offlineRead!['supplied'] = supplied;
      if (!supplied &&
          (t.offlineRead!['checks'] as List).any((c) => c['code'] == 'found')) {
        t.offlineRead!['delivery'] = 'context_limit';
      }
      // A HA answer is only allowed when the actual sensor evidence survives
      // fitting into the local model context. An app success flag alone is not enough.
      final haExpected = t.offlineRead!['haExpected'] == true;
      final haSupplied = t.sources.any(
        (s) =>
            s.url.startsWith('pala-ha://sensor') &&
            s.pageText?.trim().isNotEmpty == true,
      );
      t.offlineRead!['haSupplied'] = haSupplied;
      if (haExpected && !haSupplied && t.offlineRefusal == null) {
        t.offlineRefusal =
            'اطلاعات Home Assistant دریافت شد، اما شاهد واقعی در ظرفیت ورودی مدل قرار نگرفت. '
            'برای جلوگیری از پاسخ بدون مدرک، نتیجه‌ای اعلام نمی‌کنم.';
        t.sources = [];
      }
      if (!haExpected &&
          t.offlineRefusal == null &&
          t.offlineRead!['requiredEncyclopedia'] == true &&
          !ownerFactQuestion &&
          !supplied) {
        t.offlineRefusal = 'مقالهٔ قابل‌استناد از دانشنامهٔ آفلاین بازیابی و به مدل داده نشد؛ بنابراین پاسخ مستند تولید نمی‌کنم. وضعیت منبع زیر همین پیام را بررسی کنید. هیچ استفاده‌ای از ویکی‌پدیا برای این پاسخ تأیید نشده است.';
        // No unrelated source or failed-read status is an encyclopedia citation.
        t.sources = [];
      }
    }
    final fittedSystem = messages.first['content'] as String;
    if (carried.isNotEmpty && fittedSystem.startsWith(fitSystem)) {
      messages.first = {
        ...messages.first,
        'content': '$system${fittedSystem.substring(fitSystem.length)}',
      };
    }
    // The inspector includes instructions carried with this question too.
    t.contextInstructions = '${messages.first['content']}$notes';
    t.stage('budgetMs');
    _addTurnNotes(messages, note: note, clockLine: clockLine);
    // Tool results number their sources after the evidence already in the
    // prompt, so every [n] means one source.
    t.runner?.seed(t.sources);
    return (
      messages: messages,
      tools: offered.tools,
      nativeTools: offered.native,
      researchTurn: researchTurn,
      sum: sum,
    );
  }

  /// What the app adds to the question itself: the sum it worked out, the
  /// "these are the user's facts" note, turn instructions. A spoken phone
  /// turn may get the app's own answer instead ([_Turn.appAnswer]). [sum]
  /// is the sum's note for plain arithmetic.
  ({String note, String? sum}) _turnNote(
    _Turn t, {
    required ChatMessage user,
    required String instructions,
  }) {
    final input = t.input;
    final settings = t.settings!;
    final local = t.engine is! RemoteEngine;
    // Plain arithmetic is worked out by the app: the 0.8B and a remote
    // Gemma 4 E4B both answered 15 + 27 wrongly without thinking
    // (conversation probe, 2026-10-18).
    final asked = [
      for (final m in state.messages)
        if (m.role == ChatRole.user && isLive(m) && m.id != user.id) m.content,
    ];
    final sum = MathQuestion.note(input, earlier: asked);
    // Said as the app worked it out on any spoken turn: given "= 84", LM
    // Studio Gemma 4 E4B answered "Eighty-four doubled again is one hundred
    // sixty-eight" (phone probe round 5, 2026-10-18).
    // What the user tells about themself is saved by the explicit-fact
    // capture when the turn starts.
    final remembers =
        t.learn && t.insertUser && !state.temporary && settings.memoryEnabled;
    // Only what the user stated about themself, not a story or a fact
    // they took back.
    final theirs = AboutUser.grounded(asked);
    if (t.spoken) {
      t.appAnswer =
          MathQuestion.spoken(input, earlier: asked) ??
          (local
              ? AboutUser.spokenName(input, theirs) ??
                    AboutUser.spokenFact(input, theirs) ??
                    AboutUser.spokenNames(input, theirs) ??
                    AboutUser.spokenIntro(input) ??
                    AboutUser.spokenNoted(input, remembered: remembers) ??
                    AboutUser.spokenGreeting(input) ??
                    AboutUser.spokenAbilities(
                      input,
                      web: settings.webSearchEnabled,
                    )
              : null);
    }
    // "What's my name?": the phone's small model answered as if the user's
    // facts were its own.
    final note = [
      if (instructions.isNotEmpty) instructions.trim(),
      ?sum,
      if (!t.remoteBrain && AboutUser.asks(input)) AboutUser.note,
      if (t.appAnswer == null)
        ?AboutUser.statedNote(input, remembered: remembers),
    ].join(' ');
    if (local && AboutUser.asks(input)) t.aboutUser = theirs;
    return (note: note, sum: sum);
  }

  /// Puts [note] after the question and [clockLine] before it.
  void _addTurnNotes(
    List<Map<String, Object>> messages, {
    required String note,
    required String? clockLine,
  }) {
    if (messages.last['role'] != 'user') return;
    final request = messages.last['content'];
    if (request is! String) return;
    messages.last = {
      ...messages.last,
      'content': [?clockLine, request, if (note.isNotEmpty) note].join('\n\n'),
    };
  }

  /// CHAT-01: the assistant row exists before the first token, so a kill
  /// mid-answer leaves an interrupted message, not a missing one. Then the
  /// timers that save and paint the answer as it streams.
  Future<void> _startAnswer(_Turn t, _Prompt prompt) async {
    final db = t.db;
    final status = t.compareWith == null
        ? 'generating'
        : 'alternative:generating';
    t.newParser();
    if (t.resume != null) {
      await db.updateMessage(
        t.assistantId,
        MessagesCompanion(status: drift.Value(status)),
      );
    } else {
      await db.insertMessage(
        MessagesCompanion.insert(
          id: t.assistantId,
          chatId: t.chatId!,
          role: 'assistant',
          content: '',
          timestamp: DateTime.now(),
          sequence: t.sequence + 1,
          status: drift.Value(status),
          sourcesJson: drift.Value(
            jsonEncode(_sourceMaps(t.displayedSources())),
          ),
          modelId: drift.Value(t.modelId),
          parentId: drift.Value(t.answerParent),
        ),
      );
    }
    t.placeholderSaved = true;
    final answer = t.answer, thinking = t.thinking;
    var checkpointed = 0;
    t.checkpoint = Timer.periodic(checkpointInterval, (_) {
      final length = answer.length + thinking.length;
      if (length == checkpointed || !_alive) return;
      checkpointed = length;
      // Serialize writes so a late checkpoint cannot overwrite the final row.
      t.pendingWrite = t.pendingWrite.then(
        (_) => db.updateMessage(
          t.assistantId,
          MessagesCompanion(
            content: drift.Value(answer.toString()),
            reasoning: drift.Value(
              thinking.isEmpty ? null : thinking.toString(),
            ),
          ),
        ),
        onError: (_) {},
      );
    });
    final reasoningId = const Uuid().v4();
    final tools = prompt.tools;
    var painted = (-1, -1);
    final toolWriting = ToolWritingTracker();
    var answerRevision = t.answerRevision;
    String? preparing, busy;
    final remote = t.engine is RemoteEngine ? t.engine as RemoteEngine : null;
    t.repaint = Timer.periodic(repaintInterval, (_) {
      // A busy provider's wait says so, counting down to the next try.
      // A provider slow to start answering says so after a few seconds.
      final retrying = remote?.retrying, since = remote?.waitingSince;
      final waited = since == null
          ? 0
          : DateTime.now().difference(since).inSeconds;
      final waitNote = retrying != null
          ? _t.noticeProviderBusy(
              retrying.status,
              max(1, retrying.until.difference(DateTime.now()).inSeconds + 1),
            )
          : waited >= 3
          ? _t.noticeProviderWaiting(waited)
          : null;
      if (_alive && waitNote != busy) {
        final shown = busy;
        busy = waitNote;
        if (waitNote != null) {
          state = state.copyWith(notice: waitNote);
        } else if (state.notice == shown) {
          state = state.copyWith(clearNotice: true);
        }
      }
      // Nothing new since the last frame (prefill, a tool running): no
      // state change, so nothing listening to the stream rebuilds.
      final lengths = (answer.length, thinking.length);
      if (_alive &&
          (lengths != painted || answerRevision != t.answerRevision)) {
        painted = lengths;
        if (answerRevision != t.answerRevision) {
          toolWriting.reset();
          answerRevision = t.answerRevision;
        }
        final answerText = answer.toString();
        // A call being written says so before its arguments are complete.
        final writing = tools.isEmpty ? null : toolWriting.writing(answerText);
        final notice = writing != null && writing != preparing
            ? (writing.isEmpty
                  ? _t.noticePreparingToolCall
                  : _t.noticePreparingTool(writing))
            : null;
        preparing = writing;
        state = state.copyWith(
          notice: notice ?? state.notice,
          // A tool call being written is not part of the answer.
          partialAnswer: tools.isEmpty
              ? answerText
              : ToolMarkup.visible(answerText),
          hasReasoningTokens: t.hasReasoningTokens,
          reasoning: thinking.isEmpty
              ? null
              : ReasoningBlock(id: reasoningId, content: thinking.toString()),
        );
      }
    });
  }

  /// Generation rounds: the model may end a round with tool calls; the
  /// host runs them, appends the results and asks again, at most
  /// toolMaxRounds times. Each round's text moves into the reasoning
  /// channel as a step so the final answer stays clean. A copied prompt, a
  /// denied figure and an unchecked live figure are each asked again once.
  Future<void> _runRounds(_Turn t, _Prompt prompt) async {
    final input = t.input;
    final settings = t.settings!;
    final engine = t.engine;
    final model = t.model!;
    final budget = t.budget;
    final runner = t.runner;
    final messages = prompt.messages;
    final tools = prompt.tools;
    final nativeTools = prompt.nativeTools;
    final local = engine is! RemoteEngine;
    final answer = t.answer, thinking = t.thinking;
    final toolMessages = <Map<String, Object>>[];
    final pendingHelpers = <({ToolCall call, Future<ToolResult> reply})>[];
    final helperSlots = Map<ToolCall, Map<String, Object>>.identity();
    var helperCount = 0;
    Future<void> collectHelpers() async {
      // Keep native tool-call pairs valid by replacing their start acknowledgements (owner, 2026-11-02).
      final waiting = Stopwatch()..start();
      var remaining = pendingHelpers.length;
      void update() {
        if (_alive && !_cancelled) {
          state = state.copyWith(
            notice: _t.helpersWaiting(remaining, waiting.elapsed.inSeconds),
          );
        }
      }

      update();
      final timer = Timer.periodic(const Duration(seconds: 1), (_) => update());
      late List<ToolResult> results;
      try {
        results = await Future.wait(
          pendingHelpers.map(
            (job) => job.reply.then((reply) {
              remaining--;
              return reply;
            }),
          ),
        );
      } finally {
        timer.cancel();
        if (_alive && !_cancelled) state = state.copyWith(clearNotice: true);
      }
      if (_cancelled || !_alive) return;
      for (var i = 0; i < results.length; i++) {
        final result = results[i];
        final call = pendingHelpers[i].call;
        // Text-parsed calls all have an empty id, so the start
        // acknowledgement is found by identity, not by tool_call_id.
        final slot = helperSlots.remove(call);
        final index = slot == null
            ? -1
            : toolMessages.indexWhere((m) => identical(m, slot));
        final reply = {
          'role': 'tool',
          'tool_call_id': call.id,
          'name': call.name,
          'content': result.output,
        };
        if (index < 0) {
          toolMessages.add(reply);
        } else {
          toolMessages[index] = reply;
        }
        thinking.write(
          '\n▸ ${call.name}${_argSummary(call)} → ${result.ok ? '' : 'error: '}'
          '${result.output.length > 160 ? '${result.output.substring(0, 160)}…' : result.output}\n',
        );
        if (result.ok) {
          ref
              .read(helperJobsProvider.notifier)
              .report(
                t.assistantId,
                '${call.args['task']}'.trim(),
                model.displayName,
              );
        }
      }
      pendingHelpers.clear();
    }

    var rounds = 0;
    // A model restating its whole answer is stopped at the repeat.
    var repeatStopped = false;
    // The model copied its prompt instead of answering; asked again once.
    var echoed = false;
    var echoRetried = false;
    // The answer said the figure asked for is unknown; asked once more.
    var denialRetried = false;
    // The answer gave a "next" date that has passed; asked once more.
    var pastRetried = false;
    Object? echoPrompt;
    var pieces = 0;
    final canvasSub = engine is DiffusionGemmaEngine
        ? engine.canvasChanges.listen((event) {
            if (_alive && !_cancelled && event['canvas'] is String) {
              state = state.copyWith(
                partialAnswer: '${event['committed'] ?? ''}${event['canvas']}',
                metrics: engine.metrics,
              );
            }
          })
        : null;
    // The turn owns the preview subscription, including errors/cancellation.
    t.canvasSub = canvasSub;
    // Out of tool rounds with calls still coming: one last round without
    // tools, answering from what was gathered (the call itself used to end
    // up as the answer).
    var lastRound = false;
    // The remote model offered to read on instead of reading; told yes
    // once.
    var toldToRead = false;
    var sent = false;
    final helpers = tools.any((tool) => tool.name == 'ask_helper')
        ? ref.read(helperRunnerProvider)
        : null;
    helpers?.beginTurn();
    try {
      while (true) {
        if (_cancelled) break;
        budget?.check();
        if (toolMessages.isNotEmpty) {
          // Tool results can outgrow the context (nine pages plus thinking did
          // on the phone); the bridge would then drop the question itself.
          // Shorten the largest results until the prompt fits.
          final roundPrompt = [...messages, ...toolMessages];
          final cut = await fitToolResults(
            engine,
            roundPrompt,
            toolMessages,
            settings,
            model,
            tools: nativeTools ? tools : const [],
          );
          messages.removeWhere((m) => !roundPrompt.contains(m));
          if (cut != null) thinking.write('\n$cut\n');
        }
        // A spoken phone answer gets the same cap: at the card's 1.0 the 0.8B
        // put Canberra "in New Zealand's northern island" and answered "¿qué
        // tal?" with nonsense (Conversation probe round 7, 2026-10-18).
        var roundSettings = TurnPolicy.groundedSettings(
          settings,
          grounded: t.sources.isNotEmpty || (t.spoken && local),
        );
        if (budget != null) {
          final preview = await engine.previewPrompt(
            messages: [...messages, ...toolMessages],
            fallbackTemplate: model.family.fallbackTemplate,
            settings: roundSettings,
            tools: nativeTools ? tools : const [],
          );
          final allowed = budget.outputAllowance(
            (preview['promptTokens'] as num?)?.toInt() ?? 0,
            roundSettings.outputCeiling,
          );
          roundSettings = roundSettings.withinOutput(allowed);
        }
        // Memory sharing turned off mid-turn: the next request would carry
        // the notes already in this prompt (system notes, recall results).
        // Checked after the awaits above, right before sending; the turn ends
        // with what it has (audit P2-15).
        if (sent &&
            !local &&
            (t.memoryFacts.isNotEmpty ||
                (runner?.trace.any((r) => r.call.name == 'recall') ?? false)) &&
            !_remoteMemoryShared(settings)) {
          break;
        }
        sent = true;
        final modelRoundClock = Stopwatch()..start();
        try {
          await for (final event in _turns.stream(
            t.lease,
            () => engine.generate(
              messages: [...messages, ...toolMessages],
              fallbackTemplate: model.family.fallbackTemplate,
              settings: roundSettings,
              assistantPrefix: t.resume?.content ?? '',
              tools: nativeTools ? tools : const [],
              // Required applies to the first round only; once a result is in,
              // the model must be free to answer. An outright action request
              // must prepare its card, not promise to.
              toolChoice:
                  nativeTools && (lastRound || RetrievalPlan.smallTalk(input))
                  ? 'none'
                  : nativeTools &&
                        rounds == 0 &&
                        (prompt.researchTurn ||
                            (t.remoteBrain &&
                                settings.webMode == WebMode.always &&
                                !RetrievalPlan.greetingOnly(input)) ||
                            (HelperRequest.wanted(input) &&
                                tools.any((t) => t.name == 'ask_helper')) ||
                            settings.toolChoice == ToolChoice.required ||
                            (PhoneActions.command(input) &&
                                tools.any(
                                  (s) => PhoneActions.kinds.contains(s.name),
                                )))
                  ? 'required'
                  : 'auto',
            ),
          )) {
            if (event is! TextDelta) continue;
            if (event.text.isNotEmpty) t.latency.firstModelDelta();
            t.parser!.add(event.text);
            if (_cancelled) engine.cancel();
            if (++pieces % 24 == 0 &&
                !repeatStopped &&
                AnswerCleanup.isRepeating(answer.toString())) {
              repeatStopped = true;
              engine.cancel();
            }
            // The model narrates the request on a new line: the answer is
            // over (stopped before the voice reaches that line).
            if (!repeatStopped && event.text.isNotEmpty && t.tail.narrating) {
              repeatStopped = true;
              engine.cancel();
            }
            // Checked while the answer's opening is being written, on a turn
            // with sources: their prompt opens with the app's own paragraphs,
            // while a chat turn's may be the user's text, which a corrected
            // copy starts with.
            // The second try is checked against the same sources turn.
            final asked = echoPrompt ??= messages.last['content'];
            if (!echoed &&
                !t.echoStopped &&
                t.resume == null &&
                t.sources.isNotEmpty &&
                answer.length >= 60 &&
                answer.length < 400 &&
                asked is String &&
                AnswerCleanup.echoes(answer.toString(), asked)) {
              if (echoRetried) {
                t.echoStopped = true;
              } else {
                echoed = true;
              }
              engine.cancel();
            }
          }
        } finally {
          t.latency.add('generationMs', modelRoundClock.elapsedMilliseconds);
          final prompt = (engine.metrics['promptTokens'] as num?)?.toInt() ?? 0;
          final generated = (engine.metrics['tokens'] as num?)?.toInt() ?? 0;
          budget?.charge(prompt, generated);
          t.promptTokens += prompt;
          t.generatedTokens += generated;
          t.generationRounds++;
          t.nativeOmitted = max(
            t.nativeOmitted,
            (engine.metrics['trimmedMessages'] as num?)?.toInt() ?? 0,
          );
          t.metrics = {
            ...engine.metrics,
            'promptTokens': t.promptTokens,
            'tokens': t.generatedTokens,
            'generationRounds': t.generationRounds,
            'trimmedMessages': _fittedOmitted + t.nativeOmitted,
          };
        }
        // A copy of the prompt is no answer: once, ask again in a short turn
        // of its own after the cached prompt. The same order appended to the
        // end of the sources turn was copied too (frozen-web benchmark,
        // 2026-10-11: 3 of 3 on the weather tables).
        if (echoed && !echoRetried && !_cancelled && _alive) {
          echoRetried = true;
          echoed = false;
          t.parser!.close();
          final copied = answer.toString().trim().split('\n').first;
          t.clearAnswer();
          thinking.write('\n(The answer copied the prompt; asked again.)\n');
          final question = input.isEmpty ? 'the question above' : input;
          (toolMessages.isEmpty ? messages : toolMessages).addAll([
            {'role': 'assistant', 'content': copied},
            {
              'role': 'user',
              'content':
                  'That copies the prompt. Answer in your own words, from '
                  'the sources above, citing them like [1]: $question',
            },
          ]);
          t.newParser();
          continue;
        }
        // The phone's model says the figure is unknown while its pages give
        // one: once, ask again for it from them. Qwen3.5 0.8B said "There is
        // no current record of how many people live in Ottawa" (phone probe
        // round 6, 2026-10-18).
        if (!denialRetried &&
            !_cancelled &&
            _alive &&
            !repeatStopped &&
            !t.echoStopped &&
            t.resume == null &&
            local &&
            t.sources.isNotEmpty &&
            // A recalled page that lacks it: the turn searches instead
            // ([_searchAfterRecall]).
            !t.searchIfLacking &&
            AnswerCleanup.deniesFigure(answer.toString(), input) &&
            t.sources.any(
              (s) => RegExp(r'\d').hasMatch('${s.snippet} ${s.pageText ?? ''}'),
            )) {
          denialRetried = true;
          t.parser!.close();
          final denied = answer.toString().trim();
          t.clearAnswer();
          thinking.write(
            '\n(The answer said the figure is unknown; asked again.)\n',
          );
          (toolMessages.isEmpty ? messages : toolMessages).addAll([
            {'role': 'assistant', 'content': denied},
            {
              'role': 'user',
              'content':
                  'The sources above do give a figure for this. Answer '
                  'with it, citing them like [1]: $input',
            },
          ]);
          t.newParser();
          continue;
        }
        // "The next eclipse is on August 12, 2026" asked on October 20,
        // 2026: once, ask for the first date after today. Qwen3.5 0.8B took
        // the page's most recent date (speed set, 2026-10-20). The parser
        // holds back the answer's last characters until it is closed, and
        // every path from here closes it anyway.
        t.parser!.close();
        if (!pastRetried &&
            !_cancelled &&
            _alive &&
            !repeatStopped &&
            !t.echoStopped &&
            t.resume == null &&
            local &&
            t.sources.isNotEmpty &&
            DateCheck.passedNext(answer.toString(), input, DateTime.now())) {
          pastRetried = true;
          final dated = answer.toString().trim();
          t.clearAnswer();
          thinking.write(
            '\n(The answer gave a date already past; asked again.)\n',
          );
          final now = DateTime.now();
          final today =
              '${now.year}-${now.month.toString().padLeft(2, '0')}-'
              '${now.day.toString().padLeft(2, '0')}';
          (toolMessages.isEmpty ? messages : toolMessages).addAll([
            {'role': 'assistant', 'content': dated},
            {
              'role': 'user',
              'content':
                  'That date has already passed: today is $today. Answer with '
                  'the first date after today that the sources give, citing '
                  'them like [1], or say they give none: $input',
            },
          ]);
          t.newParser();
          continue;
        }
        if (runner == null ||
            tools.isEmpty ||
            _cancelled ||
            repeatStopped ||
            t.echoStopped ||
            !_alive) {
          break;
        }
        // Flush the parser so the round's text is complete before reading it.
        t.parser!.close();
        final roundText = answer.toString();
        var calls = lastRound || (nativeTools && RetrievalPlan.smallTalk(input))
            ? const <ToolCall>[]
            : nativeTools
            ? TextEngine.toolCallsOf(engine.metrics)
            : TextToolProtocol.parse(
                roundText,
                counter: rounds + 1,
                maxCalls: settings.agentMaxConcurrent.clamp(3, 4),
              );
        // An explicit delegation should not end at a promise to call (owner, 2026-11-02).
        var appCall = false;
        if (calls.isEmpty) {
          final helperCall = HelperRequest.fallback(
            input,
            offered: tools.any((s) => s.name == 'ask_helper'),
            round: rounds,
            lastRound: lastRound,
          );
          if (helperCall != null) {
            calls = [helperCall];
            appCall = true;
          }
        }
        // A plain timer request the phone's model answered with chat instead
        // of the required call is prepared from its own words.
        if (calls.isEmpty &&
            rounds == 0 &&
            !lastRound &&
            local &&
            PhoneActions.command(input) &&
            tools.any((s) => s.name == 'set_timer')) {
          final timer = PhoneActions.plainTimer(input);
          if (timer != null) {
            calls = [
              ToolCall(
                id: 'app_timer',
                name: 'set_timer',
                arguments: jsonEncode(timer),
              ),
            ];
            appCall = true;
          }
        }
        // The round's words without any tool-call markup: the parser's own
        // split when the native library reports calls, else the known markers
        // (the text protocol only drops blocks that are calls).
        final stripped = nativeTools
            ? ToolMarkup.strip(roundText)
            : TextToolProtocol.strip(roundText);
        final said = appCall
            ? ''
            : calls.isNotEmpty &&
                  nativeTools &&
                  engine.metrics['toolContent'] is String
            ? (engine.metrics['toolContent'] as String).trim()
            : stripped;
        // A changing figure with nothing looked up this turn: "tomorrow in
        // Rome… twenty-eight degrees" from no page (round 5).
        // Only when the question asks for one: an explanation that names a
        // cost or a forecast was moved to the thinking pop-up and asked again,
        // and the second, shorter answer was the one shown (tester,
        // 2026-10-20: "it answered twice").
        final unchecked =
            rounds == 0 &&
            t.appAnswer == null &&
            prompt.sum == null &&
            t.sources.isEmpty &&
            (RetrievalPlan.timeSensitive(input) ||
                RetrievalPlan.productSpec(input)) &&
            AnswerCleanup.statesLiveFigure(said);
        // An age "as of" an earlier year, copied from a dated snippet.
        final dated =
            rounds > 0 && AnswerCleanup.staleAge(input, said, DateTime.now());
        if (calls.isEmpty &&
            t.remoteBrain &&
            !toldToRead &&
            !lastRound &&
            rounds < settings.toolMaxRounds &&
            (unchecked ||
                dated ||
                // A full answer that ends by pointing at a site is kept.
                (rounds > 0 &&
                    said.length < 600 &&
                    (AnswerCleanup.offersToLookFurther(said) ||
                        AnswerCleanup.defersToSources(said))))) {
          // "Would you like the specific details from Environment Canada?"
          // after a search (LM Studio Gemma 4 E4B, conversation probe
          // 2026-10-18), although it was told to read on rather than ask; or
          // "you can check Environment Canada for detailed hourly forecasts"
          // with no figure (round 4).
          final offered = AnswerCleanup.offersToLookFurther(said);
          toldToRead = true;
          t.clearAnswer();
          if (said.isNotEmpty) thinking.write('\n$said\n');
          toolMessages.addAll([
            {'role': 'assistant', 'content': said},
            {
              'role': 'user',
              'content': unchecked
                  ? 'Search first: that figure changes, so look it up now '
                        'and answer my question from what you find.'
                  : dated
                  ? 'Today is ${DateTime.now().toIso8601String().substring(0, 10)}. '
                        'Give the age as of today, worked out from the birth '
                        'date in the sources.'
                  : offered
                  ? 'Yes. Read the best source now and answer my question '
                        'from what it says.'
                  : 'Read the best page now with read_url and answer my '
                        'question with the figures it gives.',
            },
          ]);
          t.newParser();
          continue;
        }
        if (pendingHelpers.isNotEmpty &&
            (calls.isEmpty || rounds >= settings.toolMaxRounds)) {
          await collectHelpers();
          if (_cancelled || !_alive) break;
          lastRound = true;
          t.clearAnswer();
          toolMessages.add({
            'role': 'user',
            'content': 'All helper replies are now available above. Check them and write the final answer from them and your own work.',
          });
          t.newParser();
          continue;
        }
        if (calls.isEmpty) {
          if (rounds == 0 && prompt.researchTurn) t.researchSkipped = true;
          // A stray block the model wrote without stopping is not shown.
          if (said != roundText.trim()) t.replaceAnswer(said);
          break;
        }
        if (rounds >= settings.toolMaxRounds) {
          lastRound = true;
          t.clearAnswer();
          toolMessages.add({
            'role': 'user',
            'content': '(No more tool calls are available. Answer my question now from the tool results above, citing their source numbers.)',
          });
          t.newParser();
          continue;
        }
        rounds++;
        t.clearAnswer();
        if (said.isNotEmpty) thinking.write('\n$said\n');
        toolMessages.add({
          'role': 'assistant',
          // Native turns carry their calls structurally; repeating the markup
          // in the text made the template render every call twice.
          'content': nativeTools ? said : roundText,
          if (nativeTools)
            'tool_calls': [
              for (final c in calls)
                {...c.toJson(), 'arguments': c.jsonArguments},
            ],
        });
        // Start every helper before awaiting other tools; they can span model rounds (owner, 2026-11-02).
        if (!_cancelled) {
          for (final call in calls.where((c) => c.name == 'ask_helper')) {
            pendingHelpers.add((call: call, reply: runner.run(call)));
          }
        }
        var repeated = false;
        for (final call in calls) {
          if (_cancelled) break;
          // The same phone action again (Qwen3.5 0.8B prepared one timer four
          // times, 2026-10-08): not prepared twice; the model answers. On the
          // phone any second one of the same kind counts: after a five-minute
          // timer the 0.8B prepared two "0 minute" timers (Conversation probe
          // round 7, 2026-10-18).
          if (PhoneActions.kinds.contains(call.name) &&
              runner.trace.any(
                (r) =>
                    r.ok &&
                    r.call.name == call.name &&
                    (local ||
                        PhoneAction(r.call.name, r.call.args).detail ==
                            PhoneAction(call.name, call.args).detail),
              )) {
            repeated = true;
            toolMessages.add({
              'role': 'tool',
              'tool_call_id': call.id,
              'name': call.name,
              'content':
                  'Already prepared: the card is shown under your answer. '
                  'Do not prepare it again; answer the user now.',
            });
            continue;
          }
          t.lease.transition(TurnStage.tools);
          budget?.useTool();
          state = state.copyWith(
            notice: call.name == 'ask_helper'
                ? _t.helperWorking
                : _t.noticeUsingTool(call.name, _argSummary(call)),
          );
          final ToolResult result;
          if (call.name == 'ask_helper') {
            final helperName = await ref
                .read(helperRunnerProvider)
                .modelNameFor(settings.helperModelId, agentSettings: settings);
            result = ToolResult(
              call: call,
              ok: true,
              elapsedMs: 0,
              output:
                  'Helper job ${++helperCount} started on $helperName: ${call.args['task']}. '
                  'Its reply will be added before you write the answer; keep working (research, more helpers, or outline).',
            );
          } else {
            result = await runner.run(call);
          }
          thinking.write(
            '\n▸ ${call.name}${_argSummary(call)} → ${result.ok ? '' : 'error: '}'
            '${result.output.length > 160 ? '${result.output.substring(0, 160)}…' : result.output}\n',
          );
          final message = <String, Object>{
            'role': 'tool',
            'tool_call_id': call.id,
            'name': call.name,
            'content': result.output,
          };
          if (call.name == 'ask_helper') helperSlots[call] = message;
          toolMessages.add(message);
        }
        if (repeated) lastRound = true;
        t.stage('tools${rounds}Ms');
        // Pages the tools read become this answer's sources, numbered as the
        // tool results numbered them (the runner was seeded with the evidence
        // already in the prompt).
        t.sources = List.of(runner.sources);
        for (final s in runner.sponsored) {
          if (!t.sponsored.any((x) => x.url == s.url)) t.sponsored.add(s);
        }
        t.newParser();
      }
    } finally {
      // Stop/error paths must settle jobs before saving their trace or starting another turn (owner, 2026-11-02).
      if (pendingHelpers.isNotEmpty) {
        t.lease.retrieval.cancel('helper turn ended');
        await Future.wait(pendingHelpers.map((job) => job.reply));
      }
      helpers?.endTurn();
    }
  }

  /// A follow-up answered from pages read earlier that say they lack the
  /// answer: searches the web once and answers again from what it finds.
  /// "And how many shots does its battery last?" kept the Z30's Wikipedia
  /// page, which has no battery figure, and Qwen3.5 0.8B said so twice
  /// (app quality probe, 2026-10-20). Nothing found: the first answer stays.
  Future<void> _searchAfterRecall(
    _Turn t,
    _Asked asked,
    _Planned planned,
  ) async {
    if (!t.searchIfLacking ||
        t.failure != null ||
        _cancelled ||
        !_alive ||
        t.echoStopped ||
        t.resume != null) {
      return;
    }
    t.parser?.close();
    final said = t.answer.toString().trim();
    if (said.length > 400 ||
        !(AnswerCleanup.deniesFigure(said, t.input) ||
            ClaimCheck.saysSourcesLack(said))) {
      return;
    }
    final plan = RetrievalPlan.of(
      planned.contextual,
      webEnabled: true,
      always: true,
    );
    if (plan.mode != RetrievalMode.search) return;
    final recalled = t.sources, sponsored = t.sponsored;
    void restore() {
      t.sources = recalled;
      t.sponsored = sponsored;
      t.replaceAnswer(said);
    }

    t.searchIfLacking = false;
    t.clearAnswer();
    t.thinking.write(
      '\n(The pages read earlier lack the answer; searched the web.)\n',
    );
    t.sources = [];
    t.sponsored = [];
    final searched = (
      plan: plan,
      contextual: planned.contextual,
      previousQuestion: planned.previousQuestion,
      selfQuestion: false,
      recalledTurn: false,
      followUpSearch: true,
    );
    final found = await _lookUp(t, asked, searched);
    if (found == null || t.sources.isEmpty || _cancelled || !_alive) {
      if (_alive) restore();
      return;
    }
    final prompt = await _assemblePrompt(t, asked.user, searched, found);
    if (prompt == null || _cancelled || !_alive) {
      if (_alive) restore();
      return;
    }
    t.newParser();
    await _runRounds(t, prompt);
  }

  /// The turn's last step, however it ended: the answer cleaned, checked
  /// and saved, then memory, the title and the closing notice.
  Future<void> _endTurn(_Turn t) async {
    t.deadline?.cancel();
    _retrievalCancel?.cancel('Turn ended');
    t.lease.transition(TurnStage.saving);
    try {
      t.repaint?.cancel();
      await t.canvasSub?.cancel();
      t.checkpoint?.cancel();
      t.parser?.close();
      await t.answerSub?.cancel();
      await t.thinkSub?.cancel();
      await t.pendingWrite;
      t.lease.transition(
        t.failure != null
            ? TurnStage.failed
            : _cancelled
            ? TurnStage.stopped
            : TurnStage.complete,
      );
      if (_alive) {
        _cleanAnswer(t);
        await _checkAnswer(t);
        // The last word on citation numbers belongs to the application,
        // not Qwen. Only genuinely read page bodies are eligible for [1+].
        if (t.failure == null &&
            !_cancelled &&
            !t.spoken &&
            t.appAnswer == null &&
            t.offlineRefusal == null &&
            !AnswerChecks.refusal.hasMatch(t.answer.toString()) &&
            (t.sources.isNotEmpty ||
                (t.aboutUser == null &&
                    t.attachments.isEmpty &&
                    CitationMatch.sensitiveRecommendation(t.input)))) {
          final eligible = [
            for (final s in t.sources)
              s.pageText?.trim().isNotEmpty == true
                  ? '${s.title}\n${s.pageText}'
                  : '',
          ];
          final decided = CitationMatch.appControlled(
            t.answer.toString(),
            eligible,
            labelModelKnowledge: t.aboutUser == null && t.attachments.isEmpty,
            sensitiveAdvice: CitationMatch.sensitiveRecommendation(t.input),
          );
          t.citationDecision = decided;
          if (decided.text != t.answer.toString()) {
            t.replaceAnswer(decided.text);
          }
          if (decided.unverifiedClaims > 0) t.matchedCitations = false;
        }
        final grounding = _groundingNotice(t);
        // A check that found something to doubt rides with the answer: the
        // triangle under it opens the whole warning (tester, 2026-10-19).
        final warning =
            grounding != null &&
                t.sources.isNotEmpty &&
                grounding != _t.noticeCitationsMatched
            ? grounding
            : null;
        // M17: capture real Android memory headroom for an accepted local
        // visual turn. Existing model metrics already hold TTFT/tok/s and
        // peak RSS when the native runtime reports them. Never fabricate
        // unavailable device readings or persist pixels/paths in metrics.
        if (t.vision &&
            t.settings?.usesRemote != true &&
            t.attachments.any((a) => a.isImage) &&
            t.generationRounds > 0 &&
            t.failure == null &&
            t.appAnswer == null &&
            t.offlineRefusal == null &&
            !_cancelled) {
          final memoryAfter = await DeviceMemory.read();
          t.metrics = {
            ...?t.metrics,
            ...PhotoUnderstandingPolicy.numericResourceEvidence(
              photoCount: t.attachments.where((a) => a.isImage).length,
              visionActive: true,
              ramFreeBeforeBytes: t.visionRamFreeBeforeBytes,
              ramFreeAfterBytes: memoryAfter?.availableBytes,
            ),
          };
        }
        await _saveAnswer(
          t,
          warning: warning,
          modelKnowledge: grounding == _t.noticeModelKnowledge,
        );
        final learned = t.offlineRefusal == null
            ? await _learnAndName(t)
            : <Memory>[];
        _showTurnEnd(t, grounding: grounding, learned: learned);
      }
    } finally {
      _turns.release(t.lease);
      _turnOwner = null;
      if (_alive) {
        ref.read(sessionBusyProvider.notifier).state = false;
        if (state.isGenerating) {
          state = state.copyWith(isGenerating: false, isLoadingModel: false);
        }
      }
    }
  }

  /// The answer as it is saved: a restated answer once, without stray
  /// closing tags or lines narrating the request; a spoken one cut to
  /// length; the app's own answers in place of the model's.
  void _cleanAnswer(_Turn t) {
    final ok = t.failure == null && !_cancelled;
    var cleaned = AnswerCleanup.dropAskedBack(
      AnswerCleanup.dropNarration(
        AnswerCleanup.dropRepeats(ToolMarkup.stripOrphans(t.answer.toString())),
        sentences: t.spoken || t.sources.isNotEmpty,
      ),
      t.input,
    );
    final most = ref.read(settingsProvider).spokenSentences;
    if (t.spoken && most > 0) {
      cleaned = AnswerCleanup.spokenLength(cleaned, max: most);
    }
    if (cleaned.length < t.answer.length) t.replaceAnswer(cleaned);
    final aboutUser = t.aboutUser;
    if (aboutUser != null && ok) {
      final own = AboutUser.ownFacts(t.answer.toString(), aboutUser);
      if (own != t.answer.toString()) t.replaceAnswer(own);
    }
    // A spoken sum or name is said as the app knows it, and nothing else.
    final appAnswer = t.appAnswer;
    if (appAnswer != null && ok) t.replaceAnswer(appAnswer);
    // Nothing was read: a citation number points at nothing. The phone's
    // model too: Qwen3.5 0.8B copied "[1]" from the turn before into an
    // answer with no sources (Conversation probe, 2026-10-20).
    if (t.sources.isEmpty) {
      final plain = CitationMatch.stripUnknown(
        AnswerCleanup.dropCitations(t.answer.toString()),
        0,
      );
      if (plain.length < t.answer.length) t.replaceAnswer(plain);
    } else {
      final checked = CitationMatch.verifyEvidence(
        t.answer.toString(),
        t.sourceTexts(),
      );
      if (checked != t.answer.toString()) t.replaceAnswer(checked);
    }
    // An attached file or photo is the source: no closing note that live
    // data is unavailable. Qwen3.5 0.8B added one to a figure it read from
    // a spreadsheet (media probe, 2026-10-21).
    if (t.attachments.isNotEmpty && ok) {
      final kept = AnswerCleanup.dropLiveNote(t.answer.toString());
      if (kept.length < t.answer.length) t.replaceAnswer(kept);
    }
    // Copied twice: say so rather than show the prompt as an answer.
    if (t.echoStopped) t.replaceAnswer(_t.echoedAnswer);
    // Gemma 4 E2B often says nothing after preparing an action (phone probe
    // 2026-10-07): the card alone, under an empty bubble. A spoken phone
    // answer that describes the card's steps says the app's line instead:
    // the 0.8B told the user "you've tapped Yes to confirm" before anything
    // was tapped (Conversation probe round 7, 2026-10-18). A remote model
    // too: LM Studio Gemma 4 E4B said "I have set a timer… You can tap on
    // that notification to start it!" while the card still waited (round
    // 9).
    if (ok &&
        (t.answer.toString().trim().isEmpty ||
            (t.spoken && AnswerChecks.actionTalk(t.answer.toString()))) &&
        (t.runner?.trace.any(
              (r) => r.ok && PhoneActions.kinds.contains(r.call.name),
            ) ??
            false)) {
      t.replaceAnswer(_t.actionReadyAnswer);
    }
  }

  /// An answer from sources: its citations matched by wording and
  /// figures, its sentences checked against the pages, and a changing
  /// figure dated by its newest source.
  Future<void> _checkAnswer(_Turn t) async {
    if (t.failure != null || _cancelled || t.echoStopped) return;
    final sources = t.sources;
    if (sources.isNotEmpty &&
        !AnswerChecks.refusal.hasMatch(t.answer.toString())) {
      // A partly cited answer gets its uncited sentences matched too
      // (tester, 2026-10-07: "missing [n] citations are added").
      final hadCitations = CitationMatch.hasCitations(t.answer.toString());
      String? cited;
      try {
        cited = CitationMatch.attach(
          t.answer.toString(),
          t.sourceTexts(),
          fill: true,
        );
      } catch (_) {
        // Best effort: a page the matcher cannot read (D1 benchmark,
        // 2026-10-11) leaves the answer as written, never loses it.
      }
      if (cited != null && cited != t.answer.toString()) {
        t.matchedCitations = !hadCitations;
        t.replaceAnswer(cited);
      }
      // Every sentence against the sources: words, names, years and (with
      // the embedding model) meaning. Not for a spoken answer: its figures
      // are words ("four hundred ninety-nine dollars") that the sources'
      // digits never back (remote Conversation probe, 2026-10-18), and
      // Conversation shows no notice.
      if (ref.read(settingsProvider).figureCheck && !t.spoken) {
        t.claims = await ClaimCheckRunner.run(
          t.answer.toString(),
          sources,
          embedder: _webEmbedder(),
          judge: _supportJudge(),
        );
      }
    }
    // A changing figure says how recent its pages are (tester, 2026-10-19:
    // no refusal, but the date the sources were updated). A forecast is
    // not a figure: "the sources do not say when they were last updated"
    // under tomorrow's weather read oddly (remote sweep, 2026-10-21).
    final answer = t.answer.toString();
    if (!_cancelled &&
        t.appAnswer == null &&
        !t.newsAnswer &&
        !InstantAnswers.isWeather(t.askedInContext) &&
        RetrievalPlan.timeSensitive(t.askedInContext) &&
        !AnswerChecks.refusal.hasMatch(answer) &&
        !SourceDates.dated(answer)) {
      final cited = SourceDates.cited(answer, sources);
      if (cited.isNotEmpty) {
        final newest = SourceDates.newest(cited);
        final line = newest == null
            ? _t.answerSourcesUndated
            : _t.answerSourcesDated(SourceDates.format(newest, _t.localeName));
        t.answer.write('\n\n$line');
      }
    }
  }

  /// What the notice says about the answer's grounding: matched
  /// citations, a figure or claim the sources do not back, or why an
  /// answer that refused had no sources.
  String? _groundingNotice(_Turn t) {
    if (t.failure != null || _cancelled) return null;
    final answer = t.answer.toString();
    final sources = t.sources;
    final figureCheck = ref.read(settingsProvider).figureCheck;
    String? doubted() => figureCheck
        ? AnswerChecks.figureNotice(answer, sources, _t) ??
              ClaimCheckRunner.notice(t.claims, _t)
        : null;
    if (sources.isNotEmpty) {
      if (t.spoken) return null;
      if (t.matchedCitations) return doubted() ?? _t.noticeCitationsMatched;
      return AnswerChecks.groundingNotice(answer, sources.length, _t) ??
          doubted();
    }
    if (!AnswerChecks.refusal.hasMatch(answer) &&
        t.appAnswer == null &&
        t.attachments.isEmpty) {
      return _t.noticeModelKnowledge;
    }
    if (!AnswerChecks.refusal.hasMatch(answer)) return null;
    if (ref.read(settingsProvider).webMode == WebMode.off) {
      return _t.noticeNoSourcesWebOff;
    }
    return state.notice?.isNotEmpty == true
        ? state.notice
        : _t.noticeNoSourcesNoSearch;
  }

  /// Saves the answer over its placeholder row with the record of what
  /// produced it (CHAT-04), or removes the placeholder when nothing came.
  Future<void> _saveAnswer(
    _Turn t, {
    String? warning,
    bool modelKnowledge = false,
  }) async {
    final db = t.db;
    final chatId = t.chatId;
    final resume = t.resume;
    if (!t.accepted ||
        chatId == null ||
        (t.answer.isEmpty && t.thinking.isEmpty)) {
      if (t.placeholderSaved) {
        // Nothing was generated: an empty interrupted row would only confuse.
        try {
          await db.deleteMessage(t.assistantId);
        } catch (_) {}
      }
      if (t.accepted && !_cancelled && t.failure == null) {
        t.failure = _t.chatErrorNoText;
      }
      return;
    }
    final answer = t.answer.toString();
    final thinking = t.thinking.toString().trim();
    final model = t.model, settings = t.settings;
    final runner = t.runner;
    final budget = t.budget;
    final failed = t.failure != null;
    final msg = ChatMessage(
      id: t.assistantId,
      role: ChatRole.assistant,
      content: answer,
      reasoning: thinking.isEmpty ? null : thinking,
      timestamp: resume?.timestamp ?? DateTime.now(),
      modelId: t.modelId,
      tokenCount: t.metrics?['tokens'] as int?,
      status: t.compareWith != null
          ? failed
                ? 'alternative:error'
                : _cancelled
                ? 'alternative:stopped'
                : 'alternative'
          : failed
          ? 'error'
          : _cancelled
          ? 'stopped'
          : 'complete',
      sourcesJson:
          resume?.sourcesJson ?? jsonEncode(_sourceMaps(t.displayedSources())),
      parentId: t.answerParent,
      // CHAT-04: what produced this answer, for fair comparisons and bug
      // reports. A resumed answer keeps its first run's record.
      runJson:
          resume?.runJson ??
          (model != null && settings != null
              ? TurnRun.capture(
                  settings: settings,
                  preset: ref.read(presetsProvider).active,
                  model: model,
                  metrics: {
                    ...?t.metrics,
                    'latency': t.latency.snapshot(),
                    'lifecycle': t.lease.trace,
                    if (modelKnowledge) 'modelKnowledge': true,
                    if (t.aboutUser != null ||
                        t.attachments.isNotEmpty ||
                        t.usedMemoryNotes.trim().isNotEmpty)
                      'ownerContext': true,
                    if (t.citationDecision != null)
                      'citationPolicy': t.citationDecision!.toJson(),
                    if (t.offlineRead != null)
                      'offlineKnowledge': t.offlineRead,
                    'contextAudit': t.contextAudit(_fittedOmitted),
                    'memoryUsed': [
                      ...t.usedMemoryNotes
                          .split('\n')
                          .where((s) => s.startsWith('- ')),
                      if (runner != null)
                        for (final result in runner.trace)
                          if (result.call.name == 'recall' && result.ok)
                            ...result.output
                                .split('\n')
                                .where((s) => s.startsWith('- ')),
                    ],
                    if (budget != null) 'operationTokens': budget.usedTokens,
                    'warning': ?warning,
                    if (t.claims.isNotEmpty)
                      'claimCheck': {
                        'sentences': t.claims.length,
                        'flagged': [
                          for (final v in t.claims)
                            if (v.status != ClaimStatus.supported) v.toJson(),
                        ],
                      },
                    'evidenceAudit': EvidenceAudit.check(
                      answer,
                      t.sourceTexts(),
                    ).toJson(),
                  },
                  sources: t.sources.length,
                  origins: t.resolved?.origin ?? const {},
                  toolTrace: runner == null
                      ? const []
                      : [for (final r in runner.trace) r.toJson()],
                ).encode()
              : null),
    );
    try {
      await db.transaction(() async {
        // insertOnConflictUpdate: replaces the placeholder, or creates the
        // row if the placeholder write itself failed.
        await db.insertMessage(
          MessagesCompanion.insert(
            id: msg.id,
            chatId: chatId,
            role: 'assistant',
            content: msg.content,
            reasoning: drift.Value(msg.reasoning),
            timestamp: msg.timestamp,
            sequence: t.sequence + 1,
            status: drift.Value(msg.status),
            sourcesJson: drift.Value(msg.sourcesJson),
            modelId: drift.Value(t.modelId),
            tokenCount: drift.Value(msg.tokenCount),
            parentId: drift.Value(msg.parentId),
            runJson: drift.Value(msg.runJson),
          ),
        );
        await (db.update(db.chats)..where((c) => c.id.equals(chatId))).write(
          ChatsCompanion(updatedAt: drift.Value(DateTime.now())),
        );
      });
    } catch (e) {
      t.failure = _t.chatErrorSave('$e');
    }
    state = state.copyWith(
      messages: [...state.messages, msg],
      answerSaved: true,
    );
  }

  /// Memory and the chat's title after a completed, fresh exchange.
  /// Returns the notes to show as learned.
  ///
  /// Memory: on the phone it runs while the turn still counts as busy, so
  /// the engine is not shared; a remote connection gets its own client and
  /// learns in the background, so the turn ends when the answer does (a
  /// second hosted request per message made remote chats feel slow). A
  /// remote model's notes wait for the title, so both go in one request.
  ///
  /// The model names a new chat after its first exchange (report
  /// 2026-10-04: "the model should name the chat"), unless the user has
  /// renamed it already. Local: while the turn is still busy, a few
  /// tokens; remote: in the background on its own client. A spoken turn
  /// leaves both for [nameChatLater], once the voice is quiet.
  Future<List<Memory>> _learnAndName(_Turn t) async {
    await ref.read(memoryPreferencesProvider.notifier).ready;
    var learned = state.learned;
    final model = t.model, settings = t.settings;
    if (model == null || settings == null) return learned;
    final input = t.input, said = t.answer.toString();
    final chatId = t.chatId, messageId = t.sourceMessageId;
    final facts = t.memoryFacts;
    final fresh =
        t.failure == null &&
        !_cancelled &&
        t.insertUser &&
        t.resume == null &&
        t.learn &&
        said.isNotEmpty &&
        !state.temporary;
    _MemoryJob? remoteNotes;
    if (_projectId == null &&
        fresh &&
        UserMemory.worthExtracting(input) &&
        ref.read(settingsProvider).memoryEnabled &&
        ref.read(memoryPreferencesProvider).learning !=
            MemoryLearningMode.off) {
      final remainingFacts = UserMemory.maxFactsPerTurn - learned.length;
      final needsExtraction =
          remainingFacts > 0 && UserMemory.needsModelExtraction(input);
      final modelLearningAllowed =
          !settings.usesRemote ||
          (settings.activeRemoteProfile?.shareMemory == true &&
              settings.activeRemoteProfile?.learnMemory == true);
      if (modelLearningAllowed && needsExtraction && settings.usesRemote) {
        remoteNotes = (
          existing: facts,
          remainingFacts: remainingFacts,
          sourceMessageId: messageId,
        );
      } else if (modelLearningAllowed && needsExtraction && _spoken) {
        final localEngine = t.localEngine;
        _memoryLater = (keep) async {
          if (!keep()) return;
          final extracted = await _learn(
            localEngine,
            model,
            settings,
            existing: facts,
            userMessage: input,
            answer: said,
            remainingFacts: remainingFacts,
            chatId: chatId,
            sourceMessageId: messageId,
          );
          if (extracted != null &&
              extracted.isNotEmpty &&
              _alive &&
              state.chatId == chatId) {
            state = state.copyWith(learned: [...state.learned, ...extracted]);
          }
        };
      } else if (modelLearningAllowed && needsExtraction) {
        state = state.copyWith(notice: _t.noticeUpdatingMemory);
        final extracted = await _learn(
          t.engine,
          model,
          settings,
          existing: facts,
          userMessage: input,
          answer: said,
          remainingFacts: remainingFacts,
          chatId: chatId,
          sourceMessageId: messageId,
        );
        learned = [...learned, ...?extracted];
      }
    }
    final wantsTitle =
        fresh &&
        t.promptOverride == null &&
        input.isNotEmpty &&
        settings.autoTitles &&
        chatId != null &&
        state.messages.where((m) => m.role == ChatRole.user).length == 1;
    if (settings.usesRemote && (wantsTitle || remoteNotes != null)) {
      unawaited(
        _afterRemoteTurn(
          model,
          settings,
          chatId: chatId,
          question: input,
          answer: said,
          attachments: t.attachments,
          title: wantsTitle,
          memory: remoteNotes,
        ),
      );
    } else if (wantsTitle) {
      if (_spoken) {
        final localEngine = t.localEngine;
        _titleLater = (keep) => _nameChat(
          localEngine,
          model,
          settings,
          chatId: chatId,
          question: input,
          answer: said,
          keep: keep,
        );
      } else {
        state = state.copyWith(notice: _t.noticeNamingChat);
        await _nameChat(
          t.engine,
          model,
          settings,
          chatId: chatId,
          question: input,
          answer: said,
          attachments: t.attachments,
        );
      }
    }
    return learned;
  }

  /// The turn's end on screen: generation off, the metrics, and the one
  /// notice that matters most (stopped, an output limit, grounding,
  /// trimmed context, throttling, the photo or battery notes).
  void _showTurnEnd(
    _Turn t, {
    required String? grounding,
    required List<Memory> learned,
  }) {
    final ok = t.failure == null && !_cancelled;
    final settings = t.settings;
    final budget = t.budget;
    final saverReason = t.saverReason;
    final answer = t.answer.toString();
    final trimmed = t.metrics?['trimmedMessages'] as int? ?? 0;
    final finish = t.metrics?['finishReason'] as String? ?? '';
    String? outputNote;
    if (ok) {
      if (finish == 'length') {
        outputNote = _t.noticeTokenLimit(settings?.maxTokens ?? 0);
      } else if (finish == 'stop') {
        outputNote = _t.noticeStopSequence;
      }
      if (t.researchSkipped && answer.isNotEmpty) {
        outputNote = _t.noticeResearchSkipped;
      }
      if (settings != null && settings.structuredOutput && answer.isNotEmpty) {
        final problem = AnswerChecks.structuredOutputProblem(
          answer,
          settings,
          truncated: finish == 'length',
          t: _t,
        );
        if (problem != null) outputNote = problem;
      }
    }
    final imageNote = t.attachments.any((a) => a.isImage) && !t.vision
        ? (ref.read(settingsProvider).usesRemote ? null : state.notice)
        : null;
    // A remote server's speed says nothing about the phone's heat (remote
    // probe, 2026-10-18: "Speed dropped 48%" on LM Studio).
    final throttle = ok && t.engine is! RemoteEngine
        ? _throttleNotice(t.engine.metrics)
        : null;
    state = state.copyWith(
      isGenerating: false,
      isLoadingModel: false,
      clearReasoning: true,
      partialAnswer: '',
      answerSaved: false,
      error: t.failure,
      metrics: {
        ...?t.metrics,
        'lifecycle': t.lease.trace,
        'build': BuildIdentity.toJson(),
        'contextAudit': t.contextAudit(_fittedOmitted),
        if (budget != null) 'operationTokens': budget.usedTokens,
        'evidenceAudit': EvidenceAudit.check(answer, t.sourceTexts()).toJson(),
        'stages': {...t.stages, 'generateMs': t.stageClock.elapsedMilliseconds},
        'latency': t.latency.snapshot(),
        'batterySaver': ?saverReason,
        'queries': ?t.searchQueries,
        if (t.searchQueries != null)
          'searchProviders': [
            ref.read(duckDuckGoScraperProvider).health.toJson(),
          ],
      },
      clearNotice:
          !_cancelled &&
          trimmed == 0 &&
          throttle == null &&
          grounding == null &&
          imageNote == null &&
          saverReason == null &&
          outputNote == null,
      learned: learned,
      notice: _cancelled
          ? _t.noticeStopped
          : outputNote ??
                (grounding == _t.noticeModelKnowledge ? throttle : null) ??
                grounding ??
                (trimmed > 0
                    ? _t.noticeTrimmed(trimmed)
                    : throttle ??
                          imageNote ??
                          (saverReason == null
                              ? null
                              : BatterySaver.notice(saverReason, _t))),
    );
  }

  /// Stores the question (and the chat, the first time) and returns the
  /// chat id, the question and the answer's sequence slot minus one.
  Future<({String chatId, ChatMessage user, int sequence})> _saveQuestion(
    String input, {
    required List<Attachment> attachments,
    required bool insertUser,
    String? parentId,
    ChatMessage? resume,
    String? modelId,
  }) async {
    final db = _database;
    final id = state.chatId ?? const Uuid().v4();
    final now = DateTime.now();
    // Ancestry: a new question continues the last live turn; a
    // re-asked question (edit) is a sibling of the one it replaces.
    final user = !insertUser && _lastLiveUser != null
        ? _lastLiveUser!
        : ChatMessage(
            id: const Uuid().v4(),
            role: ChatRole.user,
            content: input,
            timestamp: now,
            attachments: attachments,
            parentId: parentId ?? state.messages.where(isLive).lastOrNull?.id,
          );
    // The assistant row takes sequence + 1: after a new question, after
    // the existing last row, or (resuming) its own original slot.
    final storedRows = await db.getMessages(id);
    // R09: distinguish a new chat created in the selected project from a
    // pre-existing conversation moved into it; only transfers get a cutoff.
    final freshProjectChat = state.chatId == null &&
        storedRows.isEmpty && await db.getChat(id) == null;
    final lastSequence = storedRows.fold(
      -1,
      (n, r) => r.sequence > n ? r.sequence : n,
    );
    final sequence = resume != null
        ? (await db.getMessages(id))
                  .firstWhere((r) => r.id == resume.id)
                  .sequence -
              1
        : insertUser
        ? lastSequence + 1
        : lastSequence;
    if (insertUser) {
      await db.transaction(() async {
        if (await db.getChat(id) == null) {
          await db.upsertChat(
            ChatsCompanion.insert(
              id: id,
              title: ChatTitles.defaultTitle(input, attachments),
              modelId: drift.Value(modelId),
              createdAt: now,
              updatedAt: now,
              overridesJson: drift.Value(
                jsonEncode(ref.read(chatOverridesProvider)),
              ),
            ),
          );
        }
        await db.insertMessage(
          MessagesCompanion.insert(
            id: user.id,
            chatId: id,
            role: 'user',
            content: input,
            timestamp: now,
            sequence: sequence,
            attachmentsJson: drift.Value(
              jsonEncode([for (final a in attachments) a.toJson()]),
            ),
            parentId: drift.Value(user.parentId),
          ),
        );
        await (db.update(db.chats)..where((t) => t.id.equals(id))).write(
          ChatsCompanion(updatedAt: drift.Value(now)),
        );
      });
      // The question is committed even if project metadata cannot be saved.
      // Do not send it to the model under an unverified project scope.
      state = state.copyWith(chatId: id, messages: [...state.messages, user]);
      if (!state.temporary && _projectId != null) {
        try {
          final manager = ref.read(conversationWorkspaceProvider.notifier);
          if (freshProjectChat) {
            await manager.enrollNewProjectChat(id, _projectId!);
          } else {
            await manager.assign([id], _projectId);
          }
          if (ref.read(conversationWorkspaceProvider).memberships[id] !=
              _projectId) {
            throw StateError('Project chat membership was not persisted.');
          }
        } catch (e) {
          // Fail closed: retaining the user message is safe; generating with
          // an uncommitted project membership could expose another scope.
          if (_alive) state = state.copyWith(notice: '$e');
          throw StateError('Project assignment failed; saved question retained.');
        }
      }
    }
    return (chatId: id, user: user, sequence: sequence);
  }

  /// The part of the system prompt every path of a turn shares: the app's
  /// default, the preset, the user's instructions and a caller's extra
  /// (Goals). Also the memory notes that follow it, [notes] for an ordinary
  /// turn and [researchNotes] for one that researches (pinned notes and how
  /// to answer only), and every note, for learning after the answer.
  Future<
    ({String system, String notes, String researchNotes, String pinnedNotes, List<String> facts})
  >
  _baseSystem(
    String input, {
    required InferenceSettings settings,
    required Preset preset,
    String? extraSystem,
    bool? spoken,
  }) async {
    await ref.read(memoryPreferencesProvider.notifier).ready;
    var facts = const <String>[];
    var notes = '';
    var researchNotes = '';
    var pinnedNotes = '';
    final baseSystem = StringBuffer(
      (spoken ?? _spoken)
          ? AppConstants.spokenSystemPrompt
          : AppConstants.defaultSystemPrompt,
    );
    if (preset.systemPrompt.isNotEmpty) {
      baseSystem.write('\n${preset.systemPrompt}');
    }
    final project = ref
        .read(conversationWorkspaceProvider)
        .projects
        .where((p) => p.id == _projectId)
        .firstOrNull;
    if (project != null && project.instructions.isNotEmpty) {
      baseSystem.write('\nProject instructions:\n${project.instructions}');
    }
    // Project memories, like personal memories, must never be sent to a
    // remote model unless this remote profile explicitly permits sharing.
    final scopedProjectNotes = project == null
        ? ''
        : ProjectMemoryEntry.activeNotes(project.memoryNotes);
    if (scopedProjectNotes.isNotEmpty &&
        ProjectMemoryGate.mayShareWithModel(
          usesRemote: settings.usesRemote,
          shareMemory: settings.activeRemoteProfile?.shareMemory == true,
        )) {
      baseSystem.write(
        '\nOwner-confirmed facts for this project only; these are not live '
        'sensor readings or current weather. Answer only what the stored '
        'notes establish, and say when a detail is unknown:\n$scopedProjectNotes',
      );
    }
    baseSystem.write('\n${settings.systemPrompt}');
    // Personal tone is a saved UI preference, never a factual claim.
    // It applies across chats but cannot override safety or project rules.
    final ownerStyle = ref
        .read(memoryPreferencesProvider)
        .responseStyle
        .promptNote;
    if (ownerStyle.isNotEmpty) {
      baseSystem.write('\nResponse tone preference: $ownerStyle');
    }
    if (extraSystem != null && extraSystem.trim().isNotEmpty) {
      baseSystem.write('\n${extraSystem.trim()}');
    }
    if (settings.memoryEnabled &&
        (!settings.usesRemote ||
            settings.activeRemoteProfile?.shareMemory == true)) {
      final memories = (await ref.read(memoryStoreProvider).all())
          .where(
            (m) => m.expiresAt == null || m.expiresAt!.isAfter(DateTime.now()),
          )
          .toList();
      final consent = ref.read(settingsProvider);
      if (!_alive ||
          !consent.memoryEnabled ||
          (settings.usesRemote &&
              consent.remoteProfiles
                      .where((p) => p.id == settings.activeRemoteProfile?.id)
                      .firstOrNull
                      ?.shareMemory !=
                  true)) {
        return (
          system: baseSystem.toString(),
          notes: '',
          researchNotes: '',
          pinnedNotes: '',
          facts: const <String>[],
        );
      }
      facts = [for (final m in memories) m.content];
      // A greeting is not steered by notes: with them, a small model opens
      // with "how is your visit to X going?" a week later (report).
      if (!RetrievalPlan.smallTalk(input) || memories.any((m) => m.pinned)) {
        final pinned = {
          for (var i = 0; i < memories.length; i++)
            if (memories[i].pinned) i,
        };
        String block(List<int> selected) => UserMemory.promptBlock(
          [for (final i in selected) memories[i].content],
          notedAt: [for (final i in selected) memories[i].updatedAt],
        );
        // Model-only small talk keeps explicitly pinned owner facts, not
        // unrelated unpinned notes; it never opens retrieval tools.
        pinnedNotes = pinned.isEmpty ? '' : block(pinned.toList());
        notes = block(
          UserMemory.relevant(
            input,
            facts,
            pinned: pinned,
            byWords: !_canRecall(settings) && !RetrievalPlan.smallTalk(input),
          ),
        );
        researchNotes = block(
          UserMemory.relevant(input, facts, pinned: pinned, byWords: false),
        );
      }
    }
    return (
      system: baseSystem.toString(),
      notes: notes,
      researchNotes: researchNotes,
      pinnedNotes: pinnedNotes,
      facts: facts,
    );
  }

  /// The typed tools this turn offers (those enabled whose host gate is
  /// open), and their instructions added to [system]: the text protocol
  /// when the template cannot carry tools, the tool policy, and the
  /// research steps added to [turnNotes] for a model-driven research turn.
  ({ToolRunner? runner, List<ToolSpec> tools, bool native, bool clock})
  _offerTools(
    String input, {
    required InferenceSettings settings,
    required TextEngine engine,
    required StringBuffer system,
    required StringBuffer turnNotes,
    required List<SearchResult> sources,
    required bool researchTurn,
    bool remoteBrain = false,
    bool userTools = true,
    required bool continuing,
    bool allowRecall = true,
    bool register = true,
    String? helperMessageId,
  }) {
    ToolRunner? offered;
    if (engine is DiffusionGemmaEngine) {
      return (runner: null, tools: const [], native: false, clock: false);
    }
    // Typed tools (roadmap P2): offered only when enabled and only those
    // whose host gate is open. A template that cannot carry tool
    // definitions gets the plain-text protocol instead.
    List<ToolSpec> tools = const [];
    var nativeTools = false;
    var clock = false;
    // A greeting or one-word message gets no tools at all: offered a
    // search tool, small models call it on "hi" (report 2026-09-20).
    // On the phone, neither does a message with nothing to look up or work
    // out: the descriptions cost about 700 tokens before the first word
    // (review 2026-09-28). A chat that had tools keeps them.
    final chat = register ? state.chatId : null;
    // Phone actions (alarms, calls, apps) have no Windows equivalent.
    final phoneActions =
        !DesktopHost.active &&
        settings.toolActions &&
        (PhoneActions.wanted(input) ||
            remoteBrain ||
            (chat != null && _actionChats.contains(chat)));
    // After an action, retaining the native schema keeps the conversation's
    // system prefix reusable. Small talk uses toolChoice=none and ignores
    // any unsolicited call; it still gets an ordinary spoken answer.
    final keepActionPrefix =
        !settings.usesRemote &&
        engine.metrics['supportsTools'] == true &&
        chat != null &&
        _actionChats.contains(chat);
    final mcp = DesktopHost.active && Platform.isWindows
        ? ref.read(mcpRegistryProvider)
        : null;
    final mcpTools = userTools
        ? mcp?.specs ?? const <ToolSpec>[]
        : const <ToolSpec>[];
    // Turning Tools off mid-turn stops the MCP calls still to come.
    final globalTools = ref.read(settingsProvider).toolsEnabled;
    final mayNeed =
        mcpTools.isNotEmpty ||
        // Summaries, translations and drafts of supplied text are the
        // helper's work, which the retrieval gate would leave out.
        (settings.toolHelper && settings.helperModelId.isNotEmpty) ||
        researchTurn ||
        phoneActions ||
        (_canRecall(settings) && UserMemory.personalQuery(input)) ||
        settings.usesRemote ||
        settings.toolChoice == ToolChoice.required ||
        (chat != null && _toolChats.contains(chat)) ||
        RetrievalPlan.mayNeedTools(
          input,
          documents:
              settings.toolDocuments && settings.knowledgeCollection.isNotEmpty,
        );
    // Phone actions only prepare a card the user confirms, so they are
    // offered for an action request even with the other tools off.
    if ((settings.toolsEnabled || phoneActions) &&
        !continuing &&
        !settings.structuredOutput &&
        (!RetrievalPlan.smallTalk(input) || keepActionPrefix) &&
        mayNeed) {
      final runner = ToolRunner(
        helperOwnsDeadline: true,
        helperMaxConcurrent: settings.agentMaxConcurrent,
        scraper: ref.read(duckDuckGoScraperProvider),
        reader: ref.read(webPageReaderProvider),
        knowledge: ref.read(knowledgeStoreProvider),
        settings: settings,
        cancel: _retrievalCancel,
        remote: settings.usesRemote,
        researchRecipe: researchTurn ? ResearchRecipe.forQuestion(input) : null,
        newsDesk: ref.read(newsDeskProvider),
        recall: _canRecall(settings) && !researchTurn && allowRecall
            ? (query) => _recallMemory(query, settings)
            : null,
        // Settings > Tools > Helper model: side jobs on a small second
        // model. A refusal (not downloaded, no memory) reaches the chat
        // model as a tool error, so it does the job itself.
        helper:
            settings.toolHelper &&
                settings.helperModelId.isNotEmpty &&
                settings.toolsEnabled
            ? (task, text) async {
                try {
                  final reply = await ref
                      .read(helperRunnerProvider)
                      .run(
                        modelId: settings.helperModelId,
                        agentSettings: settings,
                        task: task,
                        input: text,
                        messageId: helperMessageId,
                        webTools: ToolRunner(
                          scraper: ref.read(duckDuckGoScraperProvider),
                          reader: ref.read(webPageReaderProvider),
                          settings: settings,
                          cancel: _retrievalCancel,
                          userText: input,
                          webOnly: true,
                        ),
                        approveWeb: (cancel) async {
                          final id = state.chatId;
                          if (id == null) return false;
                          final decisions = AgentWebDecisions(_database);
                          return ref
                              .read(agentWebApprovalProvider)
                              .request(
                                chatId: id,
                                mode: settings.agentWebAccess,
                                read: () => decisions.read(id),
                                save: (allow) => decisions.write(id, allow),
                                cancel: cancel,
                              );
                        },
                        cancel: _retrievalCancel,
                      );
                  return 'Helper model: ${reply.modelName}\n${reply.text}';
                } on HelperUnavailable catch (e) {
                  throw StateError(
                    'The helper is unavailable (${e.reason}); do the job yourself.',
                  );
                }
              }
            : null,
        phoneActions: phoneActions,
        actionsOnly: !settings.toolsEnabled,
        webOnly: !userTools,
        userText: input,
        externalTools: mcpTools,
        externalRun: mcp == null
            ? null
            : (call) => mcp.call(
                call,
                explain: (error) => mcpExplain(_t, error),
                unsupportedContent: _t.mcpUnsupportedContent,
                permitted: () =>
                    _alive &&
                    !_cancelled &&
                    DesktopHost.active &&
                    userTools &&
                    settings.toolsEnabled &&
                    (!globalTools || ref.read(settingsProvider).toolsEnabled),
              ),
      );
      offered = runner;
      tools = runner.specs();
      if (HelperRequest.wanted(input) &&
          tools.any((t) => t.name == 'ask_helper')) {
        turnNotes.writeln(
          'The user explicitly requested a helper/sub-agent. Start ALL helper jobs in your FIRST round: make one ask_helper call per independent part together, then keep working while they run in the background. Their replies will be added before your final answer. If the user asks for N sub-agents/helpers (e.g. "use 3 sub-agents" or "two helpers"), make N calls.',
        );
      }
      // Evidence is already in the prompt: offering the web tools too
      // invites a needless extra round (each one a full request).
      if (sources.isNotEmpty && !researchTurn && !remoteBrain) {
        tools = [
          for (final t in tools)
            if (!const {
              'search_web',
              'search_news',
              'read_url',
              'find_in_page',
            }.contains(t.name))
              t,
        ];
      }
      if (tools.isNotEmpty && chat != null) _toolChats.add(chat);
      if (phoneActions && !remoteBrain && chat != null) _actionChats.add(chat);
      nativeTools =
          tools.isNotEmpty &&
          (settings.usesRemote || engine.metrics['supportsTools'] == true);
      // "Tomorrow at 9" needs today's date and the local time. On the
      // phone it goes with the request (the caller adds it): a system
      // prompt that changes every minute made each turn of a chat with
      // phone actions read the whole conversation again.
      if (tools.any((t) => PhoneActions.kinds.contains(t.name)) ||
          remoteBrain) {
        if (settings.usesRemote) {
          system.write('\n${TurnPrompts.clockLine()}');
        } else {
          clock = true;
        }
      }
      if (tools.isNotEmpty) {
        system.write(
          TurnPrompts.toolSystemText(
            tools,
            native: nativeTools,
            required:
                researchTurn || settings.toolChoice == ToolChoice.required,
            research: researchTurn || remoteBrain,
          ),
        );
      }
      if (remoteBrain && tools.any((t) => t.name == 'search_web')) {
        system.write('\n${TurnPrompts.remoteBrainText}');
      }
      if (researchTurn && tools.any((t) => t.name == 'search_web')) {
        turnNotes.write(
          NewsIntent.of(input) != null &&
                  tools.any((t) => t.name == 'search_news')
              ? '\nResearch before answering: call search_news for the latest stories, read one or two of the most relevant with read_url if details are needed, then answer from them with [n] citations.'
              : '\nResearch before answering: call search_web with a focused query of a few keywords, read the most promising result with read_url (or find_in_page for one detail), search again with different words if the first results do not answer, then answer from what you read with [n] citations. Say so when the pages do not settle the question.',
        );
        turnNotes.write(
          '\nResearch recipe: ${ResearchRecipe.forQuestion(input).instructions}',
        );
      }
    }
    return (runner: offered, tools: tools, native: nativeTools, clock: clock);
  }

  /// How long a chat waits for the device server to finish a request.
  static Duration hostedWait = const Duration(minutes: 3);

  /// While "Use this device as a server" runs, the phone's chats use the
  /// served model: another model would unload it under the client (a
  /// clear error instead), and a request in progress is waited for rather
  /// than raced. False when the user stopped the wait.
  Future<bool> _shareWithHosting(ModelInfo model) async {
    var hosting = ref.read(deviceHostingProvider);
    // Its own runtime (desktop): nothing shared, nothing to wait for.
    if (!hosting.running || hosting.ownEngine) return true;
    if (hosting.modelId != null && hosting.modelId != model.id) {
      // The desktop moves the served model to its own runtime on load.
      if (ref.read(engineHandoffProvider) != null) return true;
      throw StateError(_t.chatErrorServing(hosting.modelId!));
    }
    final clock = Stopwatch()..start();
    while (hosting.running && hosting.activeClient != null) {
      if (_cancelled || !_alive) return false;
      if (clock.elapsed > hostedWait) {
        throw StateError(_t.chatErrorServerBusy('${hosting.activeClient}'));
      }
      state = state.copyWith(
        notice: _t.noticeWaitingServer('${hosting.activeClient}'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 250));
      hosting = ref.read(deviceHostingProvider);
    }
    return true;
  }

  /// Writes the title (and memory) a spoken turn left for later ([send]'s
  /// `spoken`), now that the answer has been heard. A new turn stops it; it is tried again
  /// on the next call.
  Future<void> nameChatLater() async {
    if (_memoryLater != null &&
        _naming == null &&
        !state.isGenerating &&
        !ref.read(modelManagerProvider).isLoadingModel) {
      final memory = _memoryLater!;
      _memoryLater = null;
      _namingStopped = false;
      final learning = memory(() => !_namingStopped);
      _naming = learning;
      try {
        await learning;
      } catch (_) {
        // Memory is best effort.
      } finally {
        _naming = null;
      }
      // Stopped by a new turn: tried again after it.
      if (_namingStopped) _memoryLater ??= memory;
    }
    final run = _titleLater;
    if (run == null ||
        _naming != null ||
        state.isGenerating ||
        ref.read(modelManagerProvider).isLoadingModel) {
      return;
    }
    _namingStopped = false;
    final naming = run(() => !_namingStopped);
    _naming = naming;
    try {
      await naming;
    } finally {
      _naming = null;
    }
    if (!_namingStopped && identical(_titleLater, run)) _titleLater = null;
  }

  /// Stops the running turn only when [owner] sent it.
  void cancelOwned(Object owner) {
    if (identical(owner, _turnOwner)) cancel();
  }

  void cancel() {
    if (!state.isGenerating) return;
    _turns.active?.cancel();
    state = state.copyWith(notice: _t.noticeStopping);
  }

  /// Shortens the largest tool results (in place, keeping their beginning)
  /// until the prompt fits. Returns a notice when something was cut.
  Future<String?> fitToolResults(
    TextEngine engine,
    List<Map<String, Object>> messages,
    List<Map<String, Object>> toolMessages,
    InferenceSettings settings,
    ModelInfo model, {
    List<ToolSpec> tools = const [],
  }) async {
    var cuts = 0;
    var rounds = 0;
    while (rounds++ < 12) {
      final budget = await engine.previewPrompt(
        messages: messages,
        fallbackTemplate: model.family.fallbackTemplate,
        settings: settings,
        assistantPrefix: '',
        tools: tools,
      );
      if (budget['fits'] == true || _cancelled) break;
      Map<String, Object>? biggest;
      for (final m in toolMessages) {
        if (m['role'] != 'tool') continue;
        if (biggest == null ||
            (m['content'] as String).length >
                (biggest['content'] as String).length) {
          biggest = m;
        }
      }
      // Older turns first, then long results, then the last exchanges
      // (see [ContextUse.omitOldestExchange]).
      final longResult =
          biggest != null && (biggest['content'] as String).length >= 4000;
      final available = (budget['availableTokens'] as num?)?.toInt();
      final omitted = await ContextUse.omitToFit(
        messages,
        deficit: available == null ? 1 : max(1, -available),
        keep: longResult ? 2 : 0,
        cancelled: () => _cancelled,
        count: (exchange) async {
          final measured = await engine.previewPrompt(
            messages: exchange,
            fallbackTemplate: model.family.fallbackTemplate,
            settings: settings,
          );
          return max(1, (measured['promptTokens'] as num?)?.toInt() ?? 1);
        },
      );
      if (omitted > 0) {
        _fittedOmitted += omitted;
        rounds--;
        continue;
      }
      if (biggest == null) break;
      final text = biggest['content'] as String;
      if (text.length < 1000) break;
      final kept = cutMiddle(
        text,
        text.runes.length ~/ 2,
        marker: _t.toolCutMiddleMarker,
      );
      final at = messages.indexOf(biggest);
      final shortened = {...biggest, 'content': kept};
      toolMessages[toolMessages.indexOf(biggest)] = shortened;
      if (at >= 0) messages[at] = shortened;
      cuts++;
    }
    return cuts == 0 ? null : _t.noticeToolCut(cuts);
  }

  /// Shortens attached document text in the last user turn until the prompt
  /// fits (the largest file each round, keeping its passages closest to the
  /// request). Returns a notice when something was left out.
  Future<String?> fitDocuments(
    TextEngine engine,
    List<Map<String, Object>> messages,
    InferenceSettings settings,
    ModelInfo model,
  ) async {
    final last = messages.last;
    if (last['role'] != 'user' ||
        !(last['content'] as String).contains('[File: ')) {
      return null;
    }
    final original = last['content'] as String;
    var content = original;
    final whole = <String, String>{};
    int? target;
    (int, int)? passages;
    var rounds = 0;
    while (rounds++ < 12) {
      final budget = await engine.previewPrompt(
        messages: messages,
        fallbackTemplate: model.family.fallbackTemplate,
        settings: settings,
        assistantPrefix: '',
      );
      if (budget['fits'] == true || _cancelled) break;
      final blocks = RegExp(
        r'\[File: ([^\]]+)\]\n([\s\S]*?)\n\[End of file: \1\]',
      ).allMatches(content).toList();
      final biggest = blocks.isEmpty
          ? null
          : blocks.reduce(
              (a, b) => b.group(2)!.length > a.group(2)!.length ? b : a,
            );
      // Older turns first, then the long file, then the last exchange
      // (see [ContextUse.omitOldestExchange]).
      var omitted = ContextUse.omitOldestExchange(messages, keep: 1);
      if (omitted == 0 &&
          (biggest == null || biggest.group(2)!.length < 8000)) {
        omitted = ContextUse.omitOldestExchange(messages);
      }
      if (omitted > 0) {
        _fittedOmitted += omitted;
        rounds--;
        continue;
      }
      // Largest file block first: the passages closest to the request
      // (EmbeddingGemma when downloaded), not its beginning. Halving kept
      // only the first 25% of a long file (owner, 2026-11-01).
      if (biggest == null) break;
      final name = biggest.group(1)!;
      final full = whole[name] ??= biggest.group(2)!;
      if (full.length < 2000) break;
      final prompt = (budget['promptTokens'] as num?)?.toInt() ?? 0;
      final over =
          prompt +
          ((budget['reservedTokens'] as num?)?.toInt() ?? 0) -
          ((budget['contextSize'] as num?)?.toInt() ?? 0);
      final perToken = prompt > 0 ? content.length / prompt : 4.0;
      final current = biggest.group(2)!.length;
      target = max(
        1500,
        min(
          (target ?? current) * (target == null ? 1 : 0.85),
          current - over * perToken * 1.1 - 200,
        ).floor(),
      );
      final request = content
          .substring(content.lastIndexOf('[End of file: ') + 1)
          .replaceFirst(RegExp(r'^[^\]]*\]'), '')
          .trim();
      final fitted = await DocumentPassages.fit(
        full,
        request,
        target,
        embedder: _webEmbedder(),
      );
      passages = (fitted.kept, fitted.total);
      content = content.replaceRange(
        biggest.start,
        biggest.end,
        '[File: $name]\n${fitted.text}\n[End of file: $name]',
      );
      messages.last = {...last, 'content': content};
      if (target <= 1500) break;
    }
    if (content == original) return null;
    final (kept, total) = passages ?? (1, 1);
    return _t.noticeDocPassages(kept, total);
  }

  static String _argSummary(ToolCall call) {
    final a = call.args;
    final v = a['query'] ?? a['url'] ?? a['expression'];
    if (v == null) return '';
    final text = '$v';
    return ' (${text.length > 48 ? '${text.substring(0, 45)}…' : text})';
  }

  static const storedExcerptChars = 12000;

  List<Map<String, Object>> _sourceMaps(List<SearchResult> sources) {
    final out = <Map<String, Object>>[];
    var evidenceNumber = 0;
    for (final source in sources) {
      if (!source.sponsored) evidenceNumber++;
      out.add({
        if (!source.sponsored) 'number': evidenceNumber,
        'title': source.title,
        'url': source.url,
        // Distinguish where a document came from, not whether a person's
        // claims have been independently verified.
        'provenance': source.url.startsWith('pala-knowledge://')
            ? 'owner_document'
            : source.url.startsWith('pala-ha://')
            ? 'local_device'
            : source.url.startsWith('zim://')
            ? 'offline_encyclopedia'
            : source.remembered
            ? 'saved_source'
            : 'external_source',
        'snippet': source.snippet,
        'coverage': source.coverage,
        if (source.archiveDate != null) 'archiveDate': source.archiveDate!,
        if (source.archiveId != null) 'archiveId': source.archiveId!,
        if (source.archiveLanguage != null)
          'archiveLanguage': source.archiveLanguage!,
        'retrievalStatus': source.sponsored
            ? 'sponsored_not_used'
            : source.newsItem
            ? 'news_story'
            : source.pageText == null
            ? 'snippet_only'
            : 'page_read',
        if (source.sponsored) 'sponsored': true,
        // Pages a tool read keep their whole text in memory; the stored copy
        // is bounded (large TEXT reads from SQLite are implicated in the
        // release heap corruption).
        if (source.pageText != null)
          'excerpt': source.pageText!.length <= storedExcerptChars
              ? source.pageText!
              : '${source.pageText!.substring(0, storedExcerptChars)}…',
        if (source.finalUrl != null) 'finalUrl': source.finalUrl!,
        if (source.fetchedAt != null)
          'fetchedAt': source.fetchedAt!.toIso8601String(),
        if (source.publishedAt != null)
          'publishedAt': source.publishedAt!.toIso8601String(),
        if (source.updatedAt != null)
          'updatedAt': source.updatedAt!.toIso8601String(),
        if (source.stale) 'stale': true,
        if (source.readError != null) 'readError': source.readError!,
        if (source.outlet != null) 'outlet': source.outlet!,
        if (source.newsItem) 'newsItem': true,
        if (source.remembered) 'remembered': true,
      });
    }
    return out;
  }

  static String _sharedSourceLine(Map source, {required String separator}) {
    final label = source['sponsored'] == true
        ? '[sponsored — not used]'
        : '[${source['number']}]';
    return '$label ${source['title']}$separator${source['url']}';
  }
}

final chatProvider = NotifierProvider<ChatNotifier, ChatState>(
  ChatNotifier.new,
);
