import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ai_models.dart';
import 'ai_repository.dart';

/// "Now" for "yesterday". Tests override it.
final aiClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Opens the file dialog. Tests override it with a function that returns bytes.
typedef AiFilePicker = Future<List<AiPickedFile>> Function();

Future<List<AiPickedFile>> _pickFiles() async {
  final r = await FilePicker.platform.pickFiles(
    allowMultiple: true,
    withData: true,
    type: FileType.custom,
    allowedExtensions: const ['xlsx', 'csv', 'pdf', 'png', 'jpg', 'jpeg', 'webp'],
  );
  if (r == null) return const [];
  return [
    for (final f in r.files)
      if (f.bytes != null) AiPickedFile(name: f.name, bytes: f.bytes!),
  ];
}

final aiFilePickerProvider = Provider<AiFilePicker>((ref) => _pickFiles);

/// Credits chip. A failure gives null, which hides the chip.
final aiCreditsProvider = FutureProvider.autoDispose<AiCredits?>((ref) async {
  try {
    return await ref.watch(aiRepositoryProvider).credits();
  } catch (_) {
    return null;
  }
});

final aiChecklistProvider = FutureProvider.autoDispose<List<AiChecklistStep>>(
  (ref) => ref.watch(aiRepositoryProvider).checklist(),
);

final aiHistoryProvider = FutureProvider.autoDispose<List<AiChangeSetSummary>>(
  (ref) => ref.watch(aiRepositoryProvider).history(),
);

final aiDailyInsightProvider = FutureProvider.autoDispose.family<AiDailyInsight, AiInsightQuery>(
  (ref, q) => ref.watch(aiRepositoryProvider).dailyInsight(outletId: q.outletId, date: q.date),
);

final aiForecastProvider = FutureProvider.autoDispose.family<AiForecast, String>(
  (ref, outletId) => ref.watch(aiRepositoryProvider).forecast(outletId: outletId),
);

/// Everything the AI screen shows. Immutable; [AiFlowController] replaces it.
class AiFlowState {
  const AiFlowState({
    this.sessionId,
    this.messages = const [],
    this.pendingFiles = const [],
    this.busy = false,
    this.file,
    this.sheet,
    this.kind = AiKinds.menu,
    this.mapping,
    this.mappingSaved = false,
    this.changeSetId,
    this.preview,
    this.tab = AiPreviewTab.created,
    this.skipIssues = false,
    this.createCategories = false,
    this.result,
    this.resultSetId,
    this.undone = false,
    this.error,
  });

  final String? sessionId;
  final List<AiMessage> messages;

  /// Uploaded and not yet sent with a message.
  final List<AiFileRef> pendingFiles;

  /// A call is running.
  final bool busy;

  /// The file in the mapping card.
  final AiFileRef? file;
  final String? sheet;
  final String kind;
  final List<AiMappingColumn>? mapping;
  final bool mappingSaved;
  final String? changeSetId;
  final AiChangeSetPage? preview;
  final AiPreviewTab tab;
  final bool skipIssues;
  final bool createCategories;
  final AiApplyResult? result;

  /// The change set the [result] belongs to.
  final String? resultSetId;
  final bool undone;

  /// The last failure (an [Object] so the screen can map `ApiError` codes).
  final Object? error;

  /// A copy; [clearError], [clearMapping], [clearPreview] and [clearResult] reset those parts.
  AiFlowState copyWith({
    String? sessionId,
    List<AiMessage>? messages,
    List<AiFileRef>? pendingFiles,
    bool? busy,
    AiFileRef? file,
    String? sheet,
    String? kind,
    List<AiMappingColumn>? mapping,
    bool? mappingSaved,
    String? changeSetId,
    AiChangeSetPage? preview,
    AiPreviewTab? tab,
    bool? skipIssues,
    bool? createCategories,
    AiApplyResult? result,
    String? resultSetId,
    bool? undone,
    Object? error,
    bool clearError = false,
    bool clearMapping = false,
    bool clearPreview = false,
    bool clearResult = false,
  }) =>
      AiFlowState(
        sessionId: sessionId ?? this.sessionId,
        messages: messages ?? this.messages,
        pendingFiles: pendingFiles ?? this.pendingFiles,
        busy: busy ?? this.busy,
        file: clearMapping ? null : (file ?? this.file),
        sheet: clearMapping ? null : (sheet ?? this.sheet),
        kind: kind ?? this.kind,
        mapping: clearMapping ? null : (mapping ?? this.mapping),
        mappingSaved: mappingSaved ?? this.mappingSaved,
        changeSetId: clearPreview ? null : (changeSetId ?? this.changeSetId),
        preview: clearPreview ? null : (preview ?? this.preview),
        tab: tab ?? this.tab,
        skipIssues: skipIssues ?? this.skipIssues,
        createCategories: createCategories ?? this.createCategories,
        result: clearResult ? null : (result ?? this.result),
        resultSetId: clearResult ? null : (resultSetId ?? this.resultSetId),
        undone: clearResult ? false : (undone ?? this.undone),
        error: clearError ? null : (error ?? this.error),
      );

  /// Items as the admin would see them after "create missing categories".
  bool needsInputNow(AiChangeItem i) {
    if (!i.needsInput) return false;
    if (!createCategories) return true;
    return i.issues.any((x) => x != 'UNKNOWN_CATEGORY');
  }

  AiChangeCounts get counts {
    final p = preview;
    if (p == null) return const AiChangeCounts();
    if (p.items.isEmpty) return p.summary;
    var created = 0;
    var update = 0;
    var needs = 0;
    for (final i in p.items) {
      if (i.entity == 'category') continue;
      if (i.state != AiItemState.ready && i.state != AiItemState.needsInput) continue;
      if (needsInputNow(i)) {
        needs += 1;
      } else if (i.action == 'UPDATE') {
        update += 1;
      } else if (i.action == 'CREATE') {
        created += 1;
      }
    }
    return AiChangeCounts(created: created, update: update, needsInput: needs);
  }

  /// Rows that "Apply N changes" writes: new + update.
  int get applyCount => counts.applicable;

  bool get canApply {
    final c = counts;
    if (c.applicable == 0) return false;
    return c.needsInput == 0 || skipIssues;
  }

  /// Items on the tab.
  List<AiChangeItem> itemsOn(AiPreviewTab t) {
    final items = preview?.items ?? const <AiChangeItem>[];
    return [
      for (final i in items)
        if (i.entity != 'category' && switch (t) {
          AiPreviewTab.all => true,
          AiPreviewTab.needsInput => needsInputNow(i),
          AiPreviewTab.update => !needsInputNow(i) && i.action == 'UPDATE',
          AiPreviewTab.created => !needsInputNow(i) && i.action == 'CREATE',
        })
          i,
    ];
  }
}

final aiFlowProvider = StateNotifierProvider.autoDispose<AiFlowController, AiFlowState>(
  (ref) => AiFlowController(ref),
);

/// Orchestrates upload, mapping, preview, apply and undo.
class AiFlowController extends StateNotifier<AiFlowState> {
  AiFlowController(this._ref) : super(const AiFlowState());

  final Ref _ref;

  AiRepository get _repo => _ref.read(aiRepositoryProvider);

  void _set(AiFlowState s) {
    if (mounted) state = s;
  }

  void _refreshSide() {
    if (!mounted) return;
    _ref.invalidate(aiCreditsProvider);
    _ref.invalidate(aiHistoryProvider);
    _ref.invalidate(aiChecklistProvider);
  }

  void dismissError() => _set(state.copyWith(clearError: true));

  /// Opens the file dialog, uploads every file and starts the mapping for the first one with columns.
  Future<void> attach() async {
    final picked = await _ref.read(aiFilePickerProvider)();
    if (picked.isEmpty || !mounted) return;
    _set(state.copyWith(busy: true, clearError: true));
    final uploaded = <AiFileRef>[];
    try {
      for (final f in picked) {
        uploaded.add(await _repo.uploadFile(f.name, f.bytes));
      }
    } catch (e) {
      _set(state.copyWith(busy: false, error: e, pendingFiles: [...state.pendingFiles, ...uploaded]));
      return;
    }
    _set(state.copyWith(busy: false, pendingFiles: [...state.pendingFiles, ...uploaded]));
    for (final f in uploaded) {
      if (f.hasSheets) {
        await startMapping(f);
        break;
      }
    }
  }

  void removePending(String fileId) =>
      _set(state.copyWith(pendingFiles: [for (final f in state.pendingFiles) if (f.id != fileId) f]));

  /// Guesses the kind from the file name: a staff list, vendors, stock, else a menu.
  static String guessKind(String fileName) {
    final n = fileName.toLowerCase();
    if (n.contains('staff') || n.contains('employee') || n.contains('team')) return AiKinds.staff;
    if (n.contains('vendor') || n.contains('supplier')) return AiKinds.vendors;
    if (n.contains('stock') || n.contains('inventory')) return AiKinds.inventoryItems;
    return AiKinds.menu;
  }

  /// Asks for the column mapping of [file] (first sheet, or [sheet]).
  Future<void> startMapping(AiFileRef file, {String? sheet, String? kind}) async {
    final useKind = kind ?? guessKind(file.name);
    final useSheet = sheet ?? file.sheets.first.name;
    _set(state.copyWith(
      busy: true,
      file: file,
      sheet: useSheet,
      kind: useKind,
      clearError: true,
      clearPreview: true,
      clearResult: true,
      mappingSaved: false,
      skipIssues: false,
      createCategories: false,
    ));
    try {
      final s = await _repo.suggestMapping(fileId: file.id, sheet: useSheet, kind: useKind);
      _set(state.copyWith(busy: false, mapping: s.columns));
    } catch (e) {
      _set(state.copyWith(busy: false, error: e));
    }
  }

  Future<void> setKind(String kind) async {
    final f = state.file;
    if (f == null || kind == state.kind) return;
    await startMapping(f, sheet: state.sheet, kind: kind);
  }

  void setTarget(int index, String? target) {
    final m = state.mapping;
    if (m == null || index < 0 || index >= m.length) return;
    final next = [...m];
    next[index] = next[index].withTarget(target);
    _set(state.copyWith(mapping: next, mappingSaved: false));
  }

  Map<String, String?> _mappingMap() => {for (final c in state.mapping ?? const <AiMappingColumn>[]) c.header: c.target};

  Future<bool> saveMapping() async {
    final f = state.file;
    final m = state.mapping;
    if (f == null || m == null) return false;
    try {
      await _repo.saveMappingProfile(
        kind: state.kind,
        name: f.name,
        headers: [for (final c in m) c.header],
        mapping: _mappingMap(),
      );
      _set(state.copyWith(mappingSaved: true, clearError: true));
      return true;
    } catch (e) {
      _set(state.copyWith(error: e));
      return false;
    }
  }

  /// Builds the change set from the file and the mapping, then loads its preview.
  Future<void> build() async {
    final f = state.file;
    final sheet = state.sheet;
    if (f == null || sheet == null || state.mapping == null) return;
    _set(state.copyWith(busy: true, clearError: true, clearPreview: true, clearResult: true));
    try {
      final cs = await _repo.buildChangeSet(kind: state.kind, fileId: f.id, sheet: sheet, mapping: _mappingMap());
      await _loadPreview(cs.id);
    } catch (e) {
      _set(state.copyWith(busy: false, error: e));
    }
  }

  /// Opens a change set proposed in the chat or listed in the history.
  Future<void> open(String changeSetId) async {
    _set(state.copyWith(busy: true, clearError: true, clearMapping: true, clearPreview: true, clearResult: true));
    try {
      await _loadPreview(changeSetId);
    } catch (e) {
      _set(state.copyWith(busy: false, error: e));
    }
  }

  /// All pages of the change set (the server pages by an unknown size).
  Future<void> _loadPreview(String id) async {
    final items = <AiChangeItem>[];
    AiChangeSetPage? first;
    for (var page = 1; page <= 40; page++) {
      final p = await _repo.changeSet(id, filter: 'all', page: page);
      first ??= p;
      if (p.items.isEmpty) break;
      items.addAll(p.items);
      final total = p.total;
      if (total != null && items.length >= total) break;
    }
    final head = first!;
    _set(state.copyWith(
      busy: false,
      changeSetId: id,
      preview: AiChangeSetPage(
        summary: head.summary,
        items: items,
        status: head.status,
        kind: head.kind,
        title: head.title,
        total: items.length,
      ),
      tab: head.summary.created > 0 ? AiPreviewTab.created : AiPreviewTab.all,
      skipIssues: false,
      createCategories: false,
    ));
  }

  void setTab(AiPreviewTab t) => _set(state.copyWith(tab: t));
  void setSkipIssues(bool v) => _set(state.copyWith(skipIssues: v));
  void setCreateCategories(bool v) => _set(state.copyWith(createCategories: v));

  /// Saves an edited row; the server revalidates it and the row is replaced by its answer.
  Future<bool> editRow(String itemId, {Map<String, dynamic>? data, String? action}) async {
    final id = state.changeSetId;
    final p = state.preview;
    if (id == null || p == null) return false;
    try {
      final updated = await _repo.patchItem(id, itemId, data: data, action: action);
      // The PATCH answer has no row or entity; keep those of the old row.
      final items = [
        for (final i in p.items)
          i.id == itemId ? i.copyWith(data: updated.data, action: updated.action, state: updated.state, issues: updated.issues) : i,
      ];
      _set(state.copyWith(
        clearError: true,
        preview: AiChangeSetPage(
          summary: p.summary,
          items: items,
          status: p.status,
          kind: p.kind,
          title: p.title,
          total: p.total,
        ),
      ));
      return true;
    } catch (e) {
      _set(state.copyWith(error: e));
      return false;
    }
  }

  Future<void> apply() async {
    final id = state.changeSetId;
    if (id == null || !state.canApply) return;
    _set(state.copyWith(busy: true, clearError: true));
    try {
      final r = await _repo.apply(id, skipIssues: state.skipIssues, createMissingCategories: state.createCategories);
      _set(state.copyWith(busy: false, result: r, resultSetId: id, undone: false, clearPreview: true, clearMapping: true));
      _refreshSide();
    } catch (e) {
      _set(state.copyWith(busy: false, error: e));
    }
  }

  /// Undoes the whole change set (from the result card or the history).
  Future<bool> undo(String changeSetId) async {
    _set(state.copyWith(busy: true, clearError: true));
    try {
      await _repo.undo(changeSetId);
      _set(state.copyWith(busy: false, undone: changeSetId == state.resultSetId ? true : state.undone));
      _refreshSide();
      return true;
    } catch (e) {
      _set(state.copyWith(busy: false, error: e));
      return false;
    }
  }

  /// Leaves the preview or result and returns to the thread.
  void closeWork() => _set(state.copyWith(clearMapping: true, clearPreview: true, clearResult: true));

  Future<void> _ensureSession() async {
    if (state.sessionId != null) return;
    final id = await _repo.createSession();
    _set(state.copyWith(sessionId: id));
  }

  /// Sends a message with the pending files. Returns true when it went through.
  Future<bool> send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty && state.pendingFiles.isEmpty) return false;
    _set(state.copyWith(busy: true, clearError: true));
    try {
      await _ensureSession();
      final r = await _repo.sendMessage(
        state.sessionId!,
        trimmed,
        fileIds: [for (final f in state.pendingFiles) f.id],
      );
      _set(state.copyWith(busy: false, messages: [...state.messages, ...r.messages], pendingFiles: const []));
      _refreshSide();
      return true;
    } catch (e) {
      _set(state.copyWith(busy: false, error: e));
      _ref.invalidate(aiCreditsProvider);
      return false;
    }
  }
}
