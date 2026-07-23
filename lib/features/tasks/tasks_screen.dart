import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/identity/user_identity.dart';
import 'package:disponere/core/theme/app_palette.dart';
import 'package:disponere/core/widgets/pressable_scale.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/journal_entry.dart';
import 'package:disponere/domain/models/task.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../l10n/app_localizations.dart';
import '../journal/detail_screen.dart';

// Aufgaben-Tab (Phase 2) — nach Kategorie gruppiert (wie im Design-Mockup):
// ÜBERSICHT (eine Liste je Kategorie) → DETAIL (Offen/Erledigt einer Kategorie)
// → EDIT-Sheet (Text + Kategorie + optionale Unterkategorie). Aufgaben entstehen
// manuell ODER automatisch aus Einträgen (Hybrid-LLM-Task-Schritt extractTasks;
// die Aufgabe erbt Kategorie/Unterkategorie ihres Quell-Segments; Herkunft in
// task.recordingId).

const _uuid = Uuid();

// Sentinel-Listen-ID für Aufgaben ohne (gültige) Kategorie.
const _noneListId = '__none__';

/// Offene Aufgaben-Liste (Kategorie-Detail) als GETEILTER Zustand - damit die
/// Shell (Android-Zurueck / Re-Tap auf den Aufgaben-Tab) die Unteransicht
/// zuerst schliessen kann, statt direkt auf Aufnehmen zu springen.
/// null = Uebersicht.
final tasksOpenListProvider = StateProvider<String?>((_) => null);

class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  bool _showDone = false;

  // Zu welcher „Liste" gehört eine Aufgabe? Unbekannte/leere Kategorie → none.
  String _listIdOf(Task t, Map<String, Category> catMap) =>
      (t.categoryId != null && catMap.containsKey(t.categoryId))
          ? t.categoryId!
          : _noneListId;

  Future<void> _openEdit({Task? task, String? presetCat}) async {
    final cats = ref.read(categoriesListProvider).valueOrNull ?? const <Category>[];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.inset,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _TaskEditSheet(task: task, categories: cats, presetCategoryId: presetCat),
    );
  }

  // Herkunfts-Text einer Aufgabe (Mockup): manuell → „Selbst hinzugefügt",
  // aus einem Eintrag → „aus Eintrag · <Tag>.<Monat>." (oder nur „aus Eintrag",
  // wenn der Quell-Eintrag inzwischen gelöscht wurde — die Aufgabe überlebt das).
  String _sourceLabel(Task t, Map<String, DateTime> recDate) {
    final l10n = AppLocalizations.of(context)!;
    if (t.recordingId == null) return l10n.taskManualSource;
    final d = recDate[t.recordingId];
    if (d == null) return l10n.taskFromEntry;
    return l10n.taskFromEntryDated('${d.day}.${d.month}.');
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider).valueOrNull ?? const <Task>[];
    final cats = ref.watch(categoriesListProvider).valueOrNull ?? const <Category>[];
    final catMap = {for (final c in cats) c.id: c};
    final entries = ref.watch(journalEntriesProvider).valueOrNull ?? const <JournalEntry>[];
    final recDate = {for (final e in entries) e.recording.id: e.recording.createdAt};

    final openListId = ref.watch(tasksOpenListProvider);
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: openListId == null
            ? _overview(context, tasks, cats, catMap)
            : _detail(context, openListId, tasks, catMap, recDate),
      ),
    );
  }

  // ── Übersicht: eine Karte je Kategorie mit Aufgaben ────────────────────────
  Widget _overview(BuildContext context, List<Task> tasks, List<Category> cats,
      Map<String, Category> catMap) {
    final c = context.colors;
    // Aufgaben pro Liste gruppieren (Reihenfolge: Kategorie-sortOrder, none zuletzt).
    final byList = <String, List<Task>>{};
    for (final t in tasks) {
      byList.putIfAbsent(_listIdOf(t, catMap), () => []).add(t);
    }
    final orderedIds = [
      for (final cat in cats)
        if (byList.containsKey(cat.id)) cat.id,
      if (byList.containsKey(_noneListId)) _noneListId,
    ];
    final openTotal = tasks.where((t) => !t.done).length;
    final doneTotal = tasks.where((t) => t.done).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(AppLocalizations.of(context)!.navTasks,
                        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600,
                            letterSpacing: -0.3, color: c.text)),
                    const SizedBox(height: 2),
                    Text(
                      tasks.isEmpty
                          ? AppLocalizations.of(context)!.noTasksYet
                          : AppLocalizations.of(context)!
                              .openDoneCount(openTotal, doneTotal),
                      style: TextStyle(fontSize: 14, color: c.textMut),
                    ),
                  ],
                ),
              ),
              PressableScale(
                scale: 0.9,
                onTap: () => _openEdit(),
                child: Container(
                  width: 42, height: 42,
                  decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                  child: Icon(Icons.add_rounded, size: 22, color: c.onAccent),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: tasks.isEmpty
              ? const _EmptyOverview()
              : ListView(
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
                  children: [
                    for (final id in orderedIds)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 11),
                        child: _ListCard(
                          name: id == _noneListId
                              ? AppLocalizations.of(context)!.withoutCategory
                              : catMap[id]!.name,
                          color: id == _noneListId ? c.textMut : Color(catMap[id]!.colorValue),
                          open: byList[id]!.where((t) => !t.done).length,
                          done: byList[id]!.where((t) => t.done).length,
                          onOpen: () {
                            ref.read(tasksOpenListProvider.notifier).state = id;
                            setState(() => _showDone = false);
                          },
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  // ── Detail: Aufgaben EINER Kategorie, Offen/Erledigt ───────────────────────
  Widget _detail(BuildContext context, String listId, List<Task> tasks,
      Map<String, Category> catMap, Map<String, DateTime> recDate) {
    final c = context.colors;
    final isNone = listId == _noneListId;
    final cat = isNone ? null : catMap[listId];
    // Kategorie wurde evtl. gelöscht, während die Liste offen ist → zurück.
    if (!isNone && cat == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(tasksOpenListProvider.notifier).state = null;
      });
      return const SizedBox.shrink();
    }
    final color = isNone ? c.textMut : Color(cat!.colorValue);
    final listTasks = tasks.where((t) => _listIdOf(t, catMap) == listId).toList();
    final open = listTasks.where((t) => !t.done).toList();
    final done = listTasks.where((t) => t.done).toList();
    final shown = _showDone ? done : open;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PressableScale(
                onTap: () =>
                    ref.read(tasksOpenListProvider.notifier).state = null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.chevron_left_rounded, size: 22, color: c.textMut),
                    Text(AppLocalizations.of(context)!.navTasks,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: c.textMut)),
                  ]),
                ),
              ),
              const SizedBox(height: 4),
              Row(children: [
                Container(width: 13, height: 13,
                    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4))),
                const SizedBox(width: 11),
                Text(
                    isNone
                        ? AppLocalizations.of(context)!.withoutCategory
                        : cat!.name,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600,
                        letterSpacing: -0.3, color: c.text)),
              ]),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
          child: _Segmented(
            showDone: _showDone,
            openCount: open.length,
            doneCount: done.length,
            onTab: (d) => setState(() => _showDone = d),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
            children: [
              for (final t in shown)
                _TaskRow(
                  key: ValueKey('task-${t.id}'),
                  task: t,
                  accent: color,
                  source: _sourceLabel(t, recDate),
                  onToggle: () =>
                      ref.read(repositoryProvider).setTaskDone(t.id, done: !t.done),
                  onEdit: () => _openEdit(task: t),
                ),
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Text(
                        _showDone
                            ? AppLocalizations.of(context)!.nothingDone
                            : AppLocalizations.of(context)!.noTasksYet,
                        style: TextStyle(fontSize: 14, color: c.textMut)),
                  ),
                ),
              PressableScale(
                onTap: () => _openEdit(presetCat: isNone ? null : listId),
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 3),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    border: Border.all(color: c.border3),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.add_rounded, size: 18, color: c.textMut),
                    const SizedBox(width: 8),
                    Text(AppLocalizations.of(context)!.newTask,
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: c.textMut)),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Übersichts-Karte (eine Kategorie-Liste) ──────────────────────────────────
class _ListCard extends StatelessWidget {
  const _ListCard({
    required this.name,
    required this.color,
    required this.open,
    required this.done,
    required this.onOpen,
  });
  final String name;
  final Color color;
  final int open;
  final int done;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = AppLocalizations.of(context)!;
    final label = open > 0
        ? (done > 0
            ? l10n.openDoneCount(open, done)
            : l10n.openCount(open))
        : (done > 0 ? l10n.doneCount(done) : l10n.noTasksShort);
    return PressableScale(
      onTap: onOpen,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: c.inset,
          border: Border.all(color: c.surface2),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(children: [
          Container(
            width: 34, height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Container(width: 12, height: 12,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4))),
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600,
                        letterSpacing: -0.2, color: c.text)),
                const SizedBox(height: 2),
                Text(label, style: TextStyle(fontSize: 13, color: c.textDim2)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 18, color: c.textFaint),
        ]),
      ),
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({
    required this.showDone,
    required this.openCount,
    required this.doneCount,
    required this.onTab,
  });
  final bool showDone;
  final int openCount;
  final int doneCount;
  final ValueChanged<bool> onTab;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget btn(String label, bool done) {
      final active = done == showDone;
      return Expanded(
        child: PressableScale(
          onTap: () => onTab(done),
          // Aktiv-Hintergrund ohne Animation (s. Detail-TabBar): sonst leuchtet
          // das zuletzt gewählte Segment nach und der Wechsel wirkt träge.
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: active ? c.surface2 : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(label, textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                    color: active ? c.text : c.textMut)),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.inset,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        btn(AppLocalizations.of(context)!.openTab(openCount), false),
        btn(AppLocalizations.of(context)!.doneTab(doneCount), true),
      ]),
    );
  }
}

// ── Aufgaben-Zeile (Checkbox · Text · Unterkategorie-Chip · Herkunft) ─────────
//
// Erledigen/Zurückholen: Beim Antippen der Checkbox zeigt die Zeile SOFORT den
// neuen Zustand (Häkchen poppt, Text durchgestrichen), federt kurz ein und
// blendet dann aus, während sie in den anderen Abschnitt (Offen/Erledigt)
// wandert — erst NACH der Animation wird `onToggle` (Persistenz) ausgelöst, das
// die Zeile aus der aktuellen Liste entfernt. So ist die Aktion klar sichtbar.
class _TaskRow extends StatefulWidget {
  const _TaskRow({
    super.key,
    required this.task,
    required this.accent,
    required this.source,
    required this.onToggle,
    required this.onEdit,
  });
  final Task task;
  final Color accent;
  final String source;
  final VoidCallback onToggle;
  final VoidCallback onEdit;

  @override
  State<_TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends State<_TaskRow> {
  bool _leaving = false;

  void _toggle() {
    if (_leaving) return;
    HapticFeedback.selectionClick();
    setState(() => _leaving = true);
    // onToggle folgt am Ende der Ausblend-Animation (AnimatedOpacity.onEnd).
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final task = widget.task;
    final accent = widget.accent;
    // Während des Ausblendens die Checkbox/den Text schon im NEUEN Zustand zeigen.
    final showDone = _leaving ? !task.done : task.done;

    return AnimatedOpacity(
      opacity: _leaving ? 0.0 : 1.0,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
      onEnd: () {
        if (_leaving) widget.onToggle();
      },
      child: AnimatedScale(
        scale: _leaving ? 0.95 : 1.0,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
        child: Container(
          margin: const EdgeInsets.only(bottom: 9),
          decoration: BoxDecoration(
            color: c.inset,
            border: Border.all(color: c.surface2),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GestureDetector(
              key: ValueKey('toggle-${task.id}'),
              onTap: _toggle,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(15, 14, 6, 14),
                child: AnimatedScale(
                  // Kleiner „Pop" beim Umschalten (fällt mit dem Ausblenden zusammen).
                  scale: _leaving ? 1.18 : 1.0,
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  child: Container(
                    width: 23, height: 23,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: showDone ? accent : Colors.transparent,
                      border: Border.all(color: showDone ? accent : c.border3, width: 1.8),
                    ),
                    child: showDone ? Icon(Icons.check_rounded, size: 14, color: c.onAccent) : null,
                  ),
                ),
              ),
            ),
            Expanded(
              child: GestureDetector(
                key: ValueKey('edit-${task.id}'),
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onEdit();
                },
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 13, 14, 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.text,
                        style: TextStyle(
                          fontSize: 15.5, height: 1.4,
                          color: showDone ? c.textDim : c.text,
                          decoration: showDone ? TextDecoration.lineThrough : null,
                          decorationColor: c.textDim,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(children: [
                        if (task.subcategory != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.12),
                              border: Border.all(color: accent.withValues(alpha: 0.35)),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(task.subcategory!,
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: accent)),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Icon(Icons.notes_rounded, size: 12, color: c.textDim),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(widget.source,
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: c.textDim)),
                        ),
                      ]),
                    ],
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ── Edit-/Neu-Sheet (Text + Kategorie + optionale Unterkategorie) ─────────────
class _TaskEditSheet extends ConsumerStatefulWidget {
  const _TaskEditSheet({required this.task, required this.categories, this.presetCategoryId});
  final Task? task; // null = neu
  final List<Category> categories;
  final String? presetCategoryId;

  @override
  ConsumerState<_TaskEditSheet> createState() => _TaskEditSheetState();
}

class _TaskEditSheetState extends ConsumerState<_TaskEditSheet> {
  late final TextEditingController _text;
  String? _catId;
  String? _sub;
  bool _busy = false;

  bool get _isNew => widget.task == null;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: widget.task?.text ?? '');
    // Vorbelegung: bestehende Kategorie → Preset → erste Kategorie.
    final valid = {for (final c in widget.categories) c.id};
    final existing = widget.task?.categoryId;
    _catId = (existing != null && valid.contains(existing))
        ? existing
        : (widget.presetCategoryId != null && valid.contains(widget.presetCategoryId)
            ? widget.presetCategoryId
            : (widget.categories.isNotEmpty ? widget.categories.first.id : null));
    _sub = widget.task?.subcategory;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Category? get _selectedCat =>
      widget.categories.where((c) => c.id == _catId).firstOrNull;

  // Öffnet den Quell-Eintrag der Aufgabe (die Notiz, aus der sie entstand).
  // Erst das Sheet schließen, dann die Detailseite pushen — den Navigator
  // vorher greifen, weil der Sheet-Context nach dem Pop weg ist.
  void _openSource(String recordingId) {
    final nav = Navigator.of(context);
    nav.pop();
    nav.push(MaterialPageRoute<void>(
      builder: (_) => DetailScreen(recordingId: recordingId),
    ));
  }

  Future<void> _save() async {
    final text = _text.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() => _busy = true);
    final now = DateTime.now();
    final repo = ref.read(repositoryProvider);
    final t = widget.task;
    final task = Task(
      id: t?.id ?? _uuid.v4(),
      // AP-0: NICHT das harte 'local' aus Phase 1 — die Aufgabenliste
      // (tasksProvider) filtert auf die stabile User-ID. Mit 'local' wären neu
      // angelegte Aufgaben am Gerät unsichtbar (Geräte-Befund 2026-07-16).
      userId: t?.userId ?? ref.read(currentUserIdProvider),
      text: text,
      done: t?.done ?? false,
      recordingId: t?.recordingId,
      categoryId: _catId,
      subcategory: _sub,
      createdAt: t?.createdAt ?? now,
      updatedAt: now,
    );
    await repo.saveTask(task);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final t = widget.task;
    if (t == null || _busy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteTaskDialog(),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    await ref.read(repositoryProvider).deleteTask(t.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final subs = _selectedCat?.subcategories ?? const <String>[];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38, height: 4,
                  decoration: BoxDecoration(color: c.border3, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 16),
              Builder(builder: (context) {
                // „Zur Notiz"-Link nur, wenn die Aufgabe aus einem Eintrag stammt
                // UND dieser noch existiert (die Aufgabe überlebt das Löschen).
                final recId = widget.task?.recordingId;
                final entries = ref.watch(journalEntriesProvider).valueOrNull ??
                    const <JournalEntry>[];
                final hasSource =
                    recId != null && entries.any((e) => e.recording.id == recId);
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                          _isNew
                              ? AppLocalizations.of(context)!.newTask
                              : AppLocalizations.of(context)!.editTask,
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w600, color: c.text)),
                    ),
                    if (hasSource)
                      GestureDetector(
                        onTap: () => _openSource(recId),
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 12),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.article_outlined, size: 14, color: c.accent),
                            const SizedBox(width: 4),
                            Text(AppLocalizations.of(context)!.toNoteLink,
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: c.accent)),
                            Icon(Icons.chevron_right_rounded, size: 16, color: c.accent),
                          ]),
                        ),
                      )
                    // Aufgabe stammt aus einem Eintrag, der inzwischen gelöscht
                    // wurde (die Aufgabe überlebt das). Statt des „Zur Notiz"-
                    // Links ein dezenter Hinweis an derselben Stelle.
                    else if (recId != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.link_off_rounded, size: 13, color: c.textFaint),
                          const SizedBox(width: 4),
                          Text(AppLocalizations.of(context)!.taskNoteDeleted,
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontStyle: FontStyle.italic,
                                  color: c.textDim)),
                        ]),
                      ),
                  ],
                );
              }),
              const SizedBox(height: 16),
              _label(context, AppLocalizations.of(context)!.taskFieldLabel),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: c.deep,
                  border: Border.all(color: c.border),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: TextField(
                  controller: _text,
                  autofocus: _isNew,
                  minLines: 2,
                  maxLines: 4,
                  cursorColor: c.accent,
                  // Rebuild bei Eingabe → Speichern-Button aktiviert sich live.
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(fontSize: 15.5, height: 1.4, color: c.text),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: AppLocalizations.of(context)!.taskHint,
                    hintStyle: TextStyle(color: c.textDim),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              _label(context, AppLocalizations.of(context)!.listFieldLabel),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final cat in widget.categories)
                    _CatPill(
                      name: cat.name,
                      color: Color(cat.colorValue),
                      selected: cat.id == _catId,
                      onTap: () => setState(() {
                        _catId = cat.id;
                        _sub = null; // Kategoriewechsel setzt Unterkategorie zurück
                      }),
                    ),
                ],
              ),
              if (subs.isNotEmpty) ...[
                const SizedBox(height: 18),
                Row(children: [
                  _label(context, AppLocalizations.of(context)!.subcategoryFieldLabel),
                  const SizedBox(width: 6),
                  Text(AppLocalizations.of(context)!.optionalSuffix,
                      style: TextStyle(fontSize: 12, color: c.textFaint)),
                ]),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in subs)
                      _CatPill(
                        name: s,
                        color: Color(_selectedCat!.colorValue),
                        selected: _sub == s,
                        onTap: () => setState(() => _sub = _sub == s ? null : s),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 22),
              Row(children: [
                if (!_isNew) ...[
                  PressableScale(
                    enabled: !_busy,
                    onTap: _busy ? null : _delete,
                    child: Container(
                      width: 50, height: 48,
                      decoration: BoxDecoration(
                        color: c.coralSurf,
                        border: Border.all(color: c.coralBorder),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.delete_outline_rounded, size: 19, color: Color(0xFFCF6A5C)),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: PressableScale(
                    enabled: _text.text.trim().isNotEmpty && !_busy,
                    onTap: _text.text.trim().isEmpty || _busy ? null : _save,
                    child: Container(
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _text.text.trim().isEmpty ? c.surface2 : c.accent,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(AppLocalizations.of(context)!.save,
                          style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600,
                              color: _text.text.trim().isEmpty ? c.textDim : c.onAccent)),
                    ),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(BuildContext context, String text) => Text(text,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
          letterSpacing: 0.5, color: context.colors.textDim));
}

class _CatPill extends StatelessWidget {
  const _CatPill({required this.name, required this.color, required this.selected, required this.onTap});
  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.16) : Colors.transparent,
          border: Border.all(color: selected ? color.withValues(alpha: 0.55) : context.colors.border2),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 9, height: 9,
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 7),
          Text(name,
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500,
                  color: selected ? color : context.colors.text2)),
        ]),
      ),
    );
  }
}

class _DeleteTaskDialog extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Dialog(
      backgroundColor: c.inset,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: c.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(AppLocalizations.of(context)!.deleteTaskTitle,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: c.text)),
          const SizedBox(height: 6),
          Text(AppLocalizations.of(context)!.deleteTaskBody,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.45, color: c.textMut)),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(
              child: PressableScale(
                onTap: () => Navigator.of(context).pop(false),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  decoration: BoxDecoration(
                    border: Border.all(color: c.border3),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Text(AppLocalizations.of(context)!.cancel,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: c.text2)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PressableScale(
                onTap: () => Navigator.of(context).pop(true),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  decoration: BoxDecoration(
                      color: const Color(0xFFCF6A5C), borderRadius: BorderRadius.circular(13)),
                  child: Text(AppLocalizations.of(context)!.delete,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: c.onAccent)),
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _EmptyOverview extends StatelessWidget {
  const _EmptyOverview();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.check_circle_outline_rounded, size: 34, color: c.border3),
          const SizedBox(height: 12),
          Text(AppLocalizations.of(context)!.noTasksYet,
              style: TextStyle(fontSize: 15, color: c.textMut)),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Text(AppLocalizations.of(context)!.tasksEmptyHint,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: c.textFaint)),
          ),
        ],
      ),
    );
  }
}
