import 'dart:async';

import 'package:disponere/core/di/active_job_provider.dart';
import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/l10n/date_text.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/core/share/markdown_share.dart';
import 'package:disponere/core/text/entry_markdown.dart';
import 'package:disponere/core/theme/app_colors.dart';
import 'package:disponere/core/theme/app_palette.dart';
import 'package:disponere/core/widgets/pressable_scale.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/l10n/app_localizations.dart';
import 'package:disponere/domain/models/journal_entry.dart';
import 'package:disponere/features/capture/processing_screen.dart';
import 'package:disponere/features/capture/result_screen.dart';
import 'package:disponere/features/journal/detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Mehrfachauswahl im Journal: `null` = kein Auswahl-Modus; sonst die gewählten
/// recording-IDs (auch leer = Modus aktiv, nichts gewählt). Als Provider (nicht
/// lokaler State), damit der Shell-`PopScope` „Zurück" in den Auswahl-Modus
/// abfangen kann (Muster wie `tasksOpenListProvider`) — sonst würde derselbe
/// Back-Gesture zusätzlich den Tab wechseln.
final journalSelectionProvider = StateProvider<Set<String>?>((_) => null);

class JournalScreen extends ConsumerStatefulWidget {
  const JournalScreen({super.key});

  @override
  ConsumerState<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends ConsumerState<JournalScreen> {
  String _query = '';
  String? _catId; // null = alle Kategorien
  String? _sub; // gewählte Unterkategorie (nur mit gewählter Kategorie)
  int? _year; // null = alle Jahre
  int? _month; // nur mit gewähltem Jahr

  void _clearFilters() => setState(() {
    _query = '';
    _catId = null;
    _sub = null;
    _year = null;
    _month = null;
  });

  // ── Mehrfachauswahl (Zustand in journalSelectionProvider) ───────────────────
  // Immer NEUE Sets zuweisen (Set-Identität ändert sich → Provider rebuildet).

  Set<String>? get _selection => ref.read(journalSelectionProvider);
  set _selection(Set<String>? v) =>
      ref.read(journalSelectionProvider.notifier).state = v;

  void _exitSelection() => _selection = null;

  // Langdruck auf eine Karte: Auswahl-Modus starten (falls nicht aktiv) und die
  // Karte hinein-/heraustoggeln.
  void _onLongPress(String id) {
    HapticFeedback.mediumImpact();
    _toggle(id, ensureMode: true);
  }

  // Tap im Auswahl-Modus (oder Langdruck): toggelt die Karte.
  void _toggle(String id, {bool ensureMode = false}) {
    final sel = {...?_selection};
    if (!ensureMode && _selection == null) return;
    sel.contains(id) ? sel.remove(id) : sel.add(id);
    _selection = sel;
  }

  void _toggleAll(List<JournalEntry> filtered) {
    final ids = filtered.map((e) => e.recording.id).toSet();
    final sel = {...?_selection};
    // Sind schon alle sichtbaren gewählt → Auswahl leeren, sonst alle wählen.
    _selection = ids.every(sel.contains) ? <String>{} : ids;
  }

  Future<void> _deleteSelected(List<JournalEntry> filtered) async {
    final ids = (_selection ?? const {}).toList();
    if (ids.isEmpty) return;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmDeleteDialog(
        title: l10n.deleteSelectedTitle(ids.length),
        body: l10n.deleteSelectedBody,
      ),
    );
    if (confirmed != true) return;
    final repo = ref.read(repositoryProvider);
    for (final id in ids) {
      await repo.deleteRecording(id);
    }
    if (mounted) _exitSelection();
  }

  Future<void> _shareSelected(
    List<JournalEntry> filtered,
    Map<String, Category> catMap,
  ) async {
    final sel = _selection ?? const <String>{};
    // Reihenfolge der sichtbaren Liste (neueste zuerst) beibehalten.
    final chosen = filtered.where((e) => sel.contains(e.recording.id)).toList();
    if (chosen.isEmpty) return;
    final l10n = AppLocalizations.of(context)!;
    final labels = EntryMarkdownLabels(
      date: l10n.mdDateLabel,
      categories: l10n.categoriesLabel,
      entry: l10n.mdEntryLabel,
      summary: l10n.tabSummary,
      cleaned: l10n.tabCleaned,
      timeSuffix: l10n.mdTimeSuffix,
    );
    final md = chosen
        .map((e) {
          final cats = e.categoryIds
              .map((id) => catMap[id])
              .whereType<Category>()
              .toList();
          return buildEntryMarkdown(
            recording: e.recording,
            categories: cats,
            language: e.recording.language,
            labels: labels,
          );
        })
        .join('\n\n---\n\n');
    final today = DateTime.now().toIso8601String().split('T').first;
    await ref.read(markdownShareProvider)(
      md,
      fileName: 'disponere-$today.md',
      subject: 'Disponere',
    );
    if (mounted) _exitSelection();
  }

  // Filtert nach Kategorie, Jahr/Monat und Suchbegriff (Kategorie-Namen,
  // bereinigter Text/Rohtext, Zusammenfassung).
  List<JournalEntry> _applyFilters(
    List<JournalEntry> entries,
    Map<String, Category> catMap,
  ) {
    final q = _query.trim().toLowerCase();
    return entries.where((e) {
      if (_catId != null && !e.categoryIds.contains(_catId)) return false;
      if (_sub != null && !e.subcategories.contains(_sub)) return false;
      final dt = e.recording.createdAt;
      if (_year != null && dt.year != _year) return false;
      if (_month != null && dt.month != _month) return false;
      if (q.isNotEmpty) {
        final names = e.categoryIds
            .map((id) => catMap[id]?.name.toLowerCase() ?? '')
            .join(' ');
        final text = (e.recording.cleanedText ?? e.recording.rawTranscript)
            .toLowerCase();
        final summ = e.recording.summary
            .map((b) => b.text.toLowerCase())
            .join(' ');
        if (!names.contains(q) && !text.contains(q) && !summ.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final entriesAsync = ref.watch(journalEntriesProvider);
    final catsAsync = ref.watch(categoriesListProvider);
    final cats = catsAsync.valueOrNull ?? const <Category>[];
    final catMap = {for (final c in cats) c.id: c};
    final all = entriesAsync.valueOrNull ?? const <JournalEntry>[];
    final filtered = _applyFilters(all, catMap);
    final hasFilter =
        _query.trim().isNotEmpty ||
        _catId != null ||
        _sub != null ||
        _year != null;
    // Unterkategorien der gewählten Kategorie (für die Filterzeile).
    final selectedCat = _catId == null ? null : catMap[_catId];
    final subOptions = selectedCat?.subcategories ?? const <String>[];

    final selection = ref.watch(journalSelectionProvider);
    final selecting = selection != null;
    final selectedCount = selection?.length ?? 0;
    final allSelected =
        filtered.isNotEmpty &&
        filtered.every((e) => selection?.contains(e.recording.id) ?? false);

    // „Zurück" im Auswahl-Modus wird vom Shell-PopScope abgefangen (Muster wie
    // tasksOpenListProvider) und ruft _exitSelection über den Provider auf.
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Kopfzeile: der Wechsel normal ↔ Auswahl-Modus blendet + resized
            // weich, statt hart umzuspringen.
            //
            // Bewusst AnimatedSwitcher (+AnimatedSize) statt AnimatedCrossFade:
            // CrossFade hält BEIDE Kopfzeilen dauerhaft im Baum — die unsichtbare
            // läge (Opacity 0 hit-testet weiterhin!) über der sichtbaren und
            // könnte deren Taps abfangen. Der Switcher hält im Ruhezustand nur
            // eine. Der layoutBuilder positioniert die ausblendende Kopfzeile
            // absolut, damit die Höhe der NEUEN folgt (sonst bliebe die Box
            // während der Blende auf der größeren stehen).
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeInOut,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    for (final c in previousChildren)
                      Positioned(top: 0, left: 0, right: 0, child: c),
                    ?currentChild,
                  ],
                ),
                child: selecting
                    ? _SelectionHeader(
                        key: const ValueKey('selectionHeader'),
                        count: selectedCount,
                        allSelected: allSelected,
                        onClose: _exitSelection,
                        onToggleAll: () => _toggleAll(filtered),
                      )
                    : Column(
                        key: const ValueKey('normalHeader'),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _JournalHeader(count: all.length),
                          _SearchBar(
                            onChanged: (v) => setState(() => _query = v),
                          ),
                          _CategoryFilterRow(
                            categories: cats,
                            selectedId: _catId,
                            // Kategoriewechsel setzt die Unterkategorie-Auswahl zurück.
                            onSelect: (id) => setState(() {
                              _catId = id;
                              _sub = null;
                            }),
                          ),
                          if (subOptions.isNotEmpty)
                            _SubcategoryFilterRow(
                              subcategories: subOptions,
                              selected: _sub,
                              color: Color(selectedCat!.colorValue),
                              onSelect: (s) => setState(() => _sub = s),
                            ),
                          _TimeFilterBar(
                            entries: all,
                            year: _year,
                            month: _month,
                            onYear: (y) => setState(() {
                              _year = y;
                              _month = null;
                            }),
                            onClearYear: () => setState(() {
                              _year = null;
                              _month = null;
                            }),
                            onMonth: (m) => setState(() => _month = m),
                          ),
                        ],
                      ),
              ),
            ),
            Expanded(
              child: entriesAsync.when(
                loading: () => const _EmptyJournal(),
                error: (e, st) => const _EmptyJournal(),
                data: (_) {
                  // Laufende/fertige Jobs (Ladeprozess minimieren) erscheinen
                  // IMMER oben unter „Gerade eben" — außer im Auswahl-Modus
                  // (Jobs sind keine auswählbaren Einträge).
                  final jobs = selecting
                      ? const <ActiveJob>[]
                      : ref.watch(activeJobProvider);
                  final Widget content;
                  if (all.isEmpty && jobs.isEmpty) {
                    content = const _EmptyJournal();
                  } else if (filtered.isEmpty && jobs.isEmpty) {
                    content = _NoResults(
                      onClear: hasFilter ? _clearFilters : null,
                    );
                  } else {
                    content = _TimelineList(
                      entries: filtered,
                      catMap: catMap,
                      jobs: jobs,
                      selectedIds: selection,
                      onEntryTap: _toggle,
                      onEntryLongPress: _onLongPress,
                    );
                  }
                  // Ruhiger Übergang beim Filtern/Suchen: ändert sich die
                  // TREFFERMENGE, blendet das Ergebnis weich über statt hart
                  // umzuspringen. Key = nur die Treffer-IDs — NICHT Jobs/Auswahl:
                  // so bleibt beim Ein-/Austoggeln einer Auswahl oder einem
                  // Job-Update die Liste (inkl. Scroll-Position) stehen und
                  // aktualisiert sich an Ort und Stelle; nur echte Such-/Filter-
                  // Änderungen überblenden.
                  final sig = filtered.map((e) => e.recording.id).join(',');
                  return AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    child: KeyedSubtree(key: ValueKey(sig), child: content),
                  );
                },
              ),
            ),
            // Aktionsleiste unten wächst weich mit (statt hart zu erscheinen).
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeInOut,
              alignment: Alignment.bottomCenter,
              child: selecting
                  ? _SelectionActionBar(
                      enabled: selectedCount > 0,
                      onShare: () =>
                          unawaited(_shareSelected(filtered, catMap)),
                      onDelete: () => unawaited(_deleteSelected(filtered)),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}

// ---- Header ----

class _JournalHeader extends StatelessWidget {
  const _JournalHeader({this.count});
  final int? count;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final subtitle = count == null || count == 0
        ? l10n.noEntriesYet
        : l10n.entriesByMonth(count!);
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.journalTitle,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.3,
              color: context.colors.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(fontSize: 14, color: context.colors.textMut),
          ),
        ],
      ),
    );
  }
}

// ---- Auswahl-Kopfzeile (ersetzt den Header im Mehrfachauswahl-Modus) ----

class _SelectionHeader extends StatelessWidget {
  const _SelectionHeader({
    super.key,
    required this.count,
    required this.allSelected,
    required this.onClose,
    required this.onToggleAll,
  });
  final int count;
  final bool allSelected;
  final VoidCallback onClose;
  final VoidCallback onToggleAll;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      child: Row(
        children: [
          IconButton(
            onPressed: onClose,
            icon: Icon(Icons.close_rounded, color: context.colors.text2),
            tooltip: MaterialLocalizations.of(context).cancelButtonLabel,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              l10n.selectedCount(count),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: context.colors.text,
              ),
            ),
          ),
          GestureDetector(
            onTap: onToggleAll,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Text(
                allSelected ? l10n.clearSelection : l10n.selectAll,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: context.colors.accent,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---- Aktionsleiste unten (Teilen / Löschen) im Auswahl-Modus ----

class _SelectionActionBar extends StatelessWidget {
  const _SelectionActionBar({
    required this.enabled,
    required this.onShare,
    required this.onDelete,
  });
  final bool enabled;
  final VoidCallback onShare;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      decoration: BoxDecoration(
        color: context.colors.bg,
        border: Border(top: BorderSide(color: context.colors.border)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Row(
        children: [
          Expanded(
            child: _ActionButton(
              enabled: enabled,
              icon: Icons.ios_share_rounded,
              label: l10n.selectionShare,
              color: context.colors.text,
              onTap: onShare,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _ActionButton(
              enabled: enabled,
              icon: Icons.delete_outline_rounded,
              label: l10n.selectionDelete,
              color: AppColors.coral,
              onTap: onDelete,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.enabled,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
  final bool enabled;
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1.0 : 0.4,
      child: PressableScale(
        enabled: enabled,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            border: Border.all(color: context.colors.border3),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- Sammel-Löschen-Bestätigung ----

class _ConfirmDeleteDialog extends StatelessWidget {
  const _ConfirmDeleteDialog({required this.title, required this.body});
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Dialog(
      backgroundColor: context.colors.inset,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: context.colors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: context.colors.coralSurf,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.delete_outline_rounded,
                size: 24,
                color: AppColors.coral,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: context.colors.textMut,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: PressableScale(
                    onTap: () => Navigator.of(context).pop(false),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        border: Border.all(color: context.colors.border3),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Text(
                        l10n.cancel,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: context.colors.text2,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PressableScale(
                    onTap: () => Navigator.of(context).pop(true),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: AppColors.coral,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Text(
                        l10n.selectionDelete,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: context.colors.text,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---- Suche (durchsucht Kategorie-Namen, Text und Zusammenfassung) ----

class _SearchBar extends StatefulWidget {
  const _SearchBar({required this.onChanged});
  final ValueChanged<String> onChanged;

  @override
  State<_SearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends State<_SearchBar> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: context.colors.inset,
          border: Border.all(color: context.colors.border),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          children: [
            Icon(Icons.search_rounded, size: 18, color: context.colors.textDim),
            const SizedBox(width: 9),
            Expanded(
              child: TextField(
                controller: _controller,
                onChanged: (v) {
                  widget.onChanged(v);
                  setState(() {}); // Clear-Button ein-/ausblenden
                },
                cursorColor: context.colors.accent,
                style: TextStyle(fontSize: 15, color: context.colors.text),
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: AppLocalizations.of(context)!.searchHint,
                  hintStyle: TextStyle(
                    fontSize: 15,
                    color: context.colors.textDim,
                  ),
                ),
              ),
            ),
            if (_controller.text.isNotEmpty)
              GestureDetector(
                onTap: () {
                  _controller.clear();
                  widget.onChanged('');
                  setState(() {});
                },
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.close_rounded,
                    size: 17,
                    color: context.colors.textMut,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---- Kategorie-Filter (Chip antippen filtert die Timeline) ----

class _CategoryFilterRow extends StatelessWidget {
  const _CategoryFilterRow({
    required this.categories,
    required this.selectedId,
    required this.onSelect,
  });
  final List<Category> categories;
  final String? selectedId;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
      child: Row(
        children: [
          _Chip(
            label: AppLocalizations.of(context)!.allFilter,
            color: context.colors.accent,
            selected: selectedId == null,
            onTap: () => onSelect(null),
          ),
          const SizedBox(width: 8),
          for (final c in categories)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _Chip(
                label: c.name,
                color: Color(c.colorValue),
                selected: selectedId == c.id,
                onTap: () => onSelect(selectedId == c.id ? null : c.id),
              ),
            ),
        ],
      ),
    );
  }
}

// ---- Unterkategorie-Filter (erscheint bei gewählter Kategorie) ----

class _SubcategoryFilterRow extends StatelessWidget {
  const _SubcategoryFilterRow({
    required this.subcategories,
    required this.selected,
    required this.color,
    required this.onSelect,
  });
  final List<String> subcategories;
  final String? selected;
  final Color color;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(22, 9, 22, 0),
      child: Row(
        children: [
          _Chip(
            label: AppLocalizations.of(context)!.allFilter,
            color: color,
            selected: selected == null,
            onTap: () => onSelect(null),
          ),
          const SizedBox(width: 8),
          for (final s in subcategories)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _Chip(
                label: '› $s',
                color: color,
                selected: selected == s,
                onTap: () => onSelect(selected == s ? null : s),
              ),
            ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.15) : Colors.transparent,
          border: Border.all(
            color: selected
                ? color.withValues(alpha: 0.5)
                : context.colors.border2,
          ),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!selected) ...[
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: selected ? color : context.colors.text2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---- Zeit-Filter: Jahr wählen → Monate dieses Jahres ----

class _TimeFilterBar extends StatelessWidget {
  const _TimeFilterBar({
    required this.entries,
    required this.year,
    required this.month,
    required this.onYear,
    required this.onClearYear,
    required this.onMonth,
  });
  final List<JournalEntry> entries;
  final int? year;
  final int? month;
  final ValueChanged<int> onYear;
  final VoidCallback onClearYear;
  final ValueChanged<int?> onMonth;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();
    final locale = Localizations.localeOf(context).languageCode;

    final children = <Widget>[
      Icon(Icons.schedule_rounded, size: 13, color: context.colors.textFaint),
      const SizedBox(width: 4),
      Text(
        AppLocalizations.of(context)!.timeLabel,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: context.colors.textFaint,
          letterSpacing: 0.4,
        ),
      ),
      const SizedBox(width: 8),
    ];

    if (year == null) {
      final years = <int>{
        for (final e in entries) e.recording.createdAt.year,
      }.toList()..sort((a, b) => b.compareTo(a));
      for (final y in years) {
        children.add(
          _pill(
            context: context,
            label: '$y',
            selected: false,
            onTap: () => onYear(y),
          ),
        );
      }
    } else {
      children.add(
        _pill(
          context: context,
          label: '$year',
          selected: true,
          onTap: onClearYear,
          back: true,
        ),
      );
      final months = <int>{
        for (final e in entries)
          if (e.recording.createdAt.year == year) e.recording.createdAt.month,
      }.toList()..sort();
      for (final m in months) {
        children.add(
          _pill(
            context: context,
            label: monthShort(DateTime(2000, m), locale),
            selected: month == m,
            onTap: () => onMonth(month == m ? null : m),
          ),
        );
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: children),
      ),
    );
  }

  Widget _pill({
    required BuildContext context,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    bool back = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: PressableScale(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? context.colors.text.withValues(alpha: 0.14)
                : Colors.transparent,
            border: Border.all(
              color: selected
                  ? context.colors.text.withValues(alpha: 0.4)
                  : context.colors.border2,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (back) ...[
                Icon(
                  Icons.chevron_left_rounded,
                  size: 14,
                  color: context.colors.text,
                ),
                const SizedBox(width: 2),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected ? context.colors.text : context.colors.text2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- Timeline list (grouped by month, one card per recording) ----

class _TimelineList extends StatelessWidget {
  const _TimelineList({
    required this.entries,
    required this.catMap,
    this.jobs = const [],
    this.selectedIds,
    this.onEntryTap,
    this.onEntryLongPress,
  });
  final List<JournalEntry> entries;
  final Map<String, Category> catMap;

  /// Laufende/fertige Ladeprozesse (Minimieren/Queue) — erscheinen als eigene
  /// Gruppe „Gerade eben" oberhalb der Monatsgruppen, neueste zuerst.
  final List<ActiveJob> jobs;

  /// Mehrfachauswahl: null = kein Auswahl-Modus; sonst die gewählten
  /// recording-IDs (auch leer).
  final Set<String>? selectedIds;
  final void Function(String recordingId)? onEntryTap;
  final void Function(String recordingId)? onEntryLongPress;

  @override
  Widget build(BuildContext context) {
    final selecting = selectedIds != null;
    final locale = Localizations.localeOf(context).languageCode;
    // Nach Monat gruppieren (entries kommen bereits neueste-zuerst sortiert).
    final groups = <String, List<JournalEntry>>{};
    for (final e in entries) {
      final dt = e.recording.createdAt;
      groups
          .putIfAbsent('${monthLong(dt, locale)} ${dt.year}', () => [])
          .add(e);
    }

    final children = <Widget>[];
    if (jobs.isNotEmpty) {
      children.add(
        _MonthSeparator(label: AppLocalizations.of(context)!.justNowLabel),
      );
      // Neueste Aufnahme oben — nach Aufnahmezeit, nicht nach Einreih-Position
      // (s. jobsNewestFirst).
      for (final job in jobsNewestFirst(jobs)) {
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 11),
            child: JobCard(job: job),
          ),
        );
      }
    }
    for (final key in groups.keys) {
      children.add(_MonthSeparator(label: key));
      for (final entry in groups[key]!) {
        final id = entry.recording.id;
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 11),
            child: JournalEntryCard(
              entry: entry,
              catMap: catMap,
              selectionMode: selecting,
              selected: selectedIds?.contains(id) ?? false,
              onTap: selecting ? () => onEntryTap?.call(id) : null,
              onLongPress: onEntryLongPress == null
                  ? null
                  : () => onEntryLongPress!(id),
            ),
          ),
        );
      }
    }

    return ListView(
      padding: const EdgeInsets.only(top: 18, bottom: 32),
      children: children,
    );
  }
}

class _MonthSeparator extends StatelessWidget {
  const _MonthSeparator({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 2, 22, 12),
      child: Row(
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: context.colors.textDim,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Container(height: 1, color: context.colors.inset)),
        ],
      ),
    );
  }
}

// ---- Empty state ----

class _EmptyJournal extends StatelessWidget {
  const _EmptyJournal();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.auto_stories_outlined,
            size: 36,
            color: context.colors.border3,
          ),
          SizedBox(height: 12),
          Text(
            AppLocalizations.of(context)!.noEntriesYet,
            style: TextStyle(fontSize: 15, color: context.colors.textMut),
          ),
          const SizedBox(height: 4),
          Text(
            AppLocalizations.of(context)!.recordSomethingHint,
            style: TextStyle(fontSize: 13, color: context.colors.textFaint),
          ),
        ],
      ),
    );
  }
}

// ---- Kein-Treffer-Zustand (Suche/Filter aktiv, nichts passt) ----

class _NoResults extends StatelessWidget {
  const _NoResults({this.onClear});
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.search_off_rounded,
            size: 36,
            color: context.colors.border3,
          ),
          const SizedBox(height: 12),
          Text(
            AppLocalizations.of(context)!.noEntriesFound,
            style: TextStyle(fontSize: 15, color: context.colors.textMut),
          ),
          const SizedBox(height: 4),
          Text(
            AppLocalizations.of(context)!.tryOtherSearch,
            style: TextStyle(fontSize: 13, color: context.colors.textFaint),
          ),
          if (onClear != null) ...[
            const SizedBox(height: 16),
            GestureDetector(
              onTap: onClear,
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: context.colors.border3),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  AppLocalizations.of(context)!.resetFilter,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.colors.text2,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---- JournalEntryCard (one card per recording, shared with Home) ----

class JournalEntryCard extends StatelessWidget {
  const JournalEntryCard({
    super.key,
    required this.entry,
    required this.catMap,
    this.showBullets = true,
    this.selectionMode = false,
    this.selected = false,
    this.onTap,
    this.onLongPress,
  });
  final JournalEntry entry;
  final Map<String, Category> catMap;

  /// Journal-Timeline: Stichpunkte (true). Home „Zuletzt": bereinigter Text (false).
  final bool showBullets;

  /// Mehrfachauswahl im Journal aktiv? Dann zeigt die Karte eine Auswahl-Markierung.
  final bool selectionMode;
  final bool selected;

  /// Überschreibt den Standard-Tap (Detail öffnen) — im Auswahl-Modus = toggeln.
  final VoidCallback? onTap;

  /// Langdruck: Auswahl-Modus starten / diese Karte hinein-/heraustoggeln.
  final VoidCallback? onLongPress;

  // Karten-Datum wie im Mockup: „Do · 19." (Heute/Gestern/Wochentag · Tag).
  static String _cardDate(BuildContext context, DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(dt.year, dt.month, dt.day);
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).languageCode;
    final rel = day == today
        ? l10n.todayLabel
        : day == today.subtract(const Duration(days: 1))
        ? l10n.yesterdayLabel
        : weekdayShort(dt, locale);
    return '$rel · ${dt.day}.';
  }

  @override
  Widget build(BuildContext context) {
    final cats = entry.categoryIds
        .map((id) => catMap[id])
        .whereType<Category>()
        .toList();
    final bullets = entry.recording.summary;

    // Press-Feedback (Tap + Langdruck) über das geteilte PressableScale —
    // sofort sichtbar auch in der scrollenden Liste.
    return PressableScale(
      onTap:
          onTap ??
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => DetailScreen(recordingId: entry.recording.id),
            ),
          ),
      onLongPress: onLongPress,
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: selected
              ? context.colors.accent.withValues(alpha: 0.10)
              : context.colors.inset,
          border: Border.all(
            color: selected
                ? context.colors.accent.withValues(alpha: 0.55)
                : context.colors.surface2,
          ),
          borderRadius: BorderRadius.circular(18),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Mehrfarbige Gutter-Leiste — je ein Segment pro Kategorie des Eintrags.
              _Gutter(cats: cats),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 15, 16, 15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (selectionMode) ...[
                            _SelectDot(selected: selected),
                            const SizedBox(width: 10),
                          ],
                          Expanded(child: _CategoryNames(cats: cats)),
                          const SizedBox(width: 8),
                          Text(
                            _cardDate(context, entry.recording.createdAt),
                            style: TextStyle(
                              fontSize: 12,
                              color: context.colors.textDim,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Titel als gedämpfte zweite Zeile (Design „Notiz-Titel
                      // Optionen", finale Lösung 2a): Scan-Hilfe beim Blättern —
                      // immer kursiv/gedimmt (bestätigt wirkt nur im Detail),
                      // eine Zeile, nicht antippbar; leer ⇒ Zeile verborgen.
                      if ((entry.recording.title ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            entry.recording.title!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontStyle: FontStyle.italic,
                              color: context.colors.textDim2,
                            ),
                          ),
                        ),
                      if (showBullets && bullets.isNotEmpty)
                        for (final b in bullets.take(3))
                          _BulletRow(
                            text: b.text,
                            color: catMap[b.categoryId] != null
                                ? Color(catMap[b.categoryId]!.colorValue)
                                : context.colors.textDim,
                          )
                      else
                        Text(
                          _preview(entry),
                          style: TextStyle(
                            fontSize: 14.5,
                            height: 1.45,
                            color: context.colors.text2,
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _preview(JournalEntry e) {
    final t = e.recording.cleanedText?.trim();
    return (t != null && t.isNotEmpty) ? t : e.recording.rawTranscript.trim();
  }
}

// ---- JobCard (Ladeprozess minimieren): Karte für einen laufenden/fertigen
// Job in der „Zuletzt"-Position (Home) bzw. unter „Gerade eben" (Journal).
// Tippen öffnet den vollen Ladeschirm (läuft noch) oder das Ergebnis (fertig).

class JobCard extends ConsumerWidget {
  const JobCard({super.key, required this.job});
  final ActiveJob job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final done = job.status == JobStatus.done;
    final isError = job.status == JobStatus.error;
    final queued = job.status == JobStatus.queued;

    final accent = done ? context.colors.accent : context.colors.border3;
    final titleColor = done
        ? context.colors.accent
        : isError
        ? AppColors.coral
        : context.colors.text2;
    final title = done
        ? l10n.jobDoneTitle
        : isError
        ? l10n.processingFailed
        : queued
        ? l10n.jobQueuedTitle
        : '${stepLabels(l10n, isText: job.isText)[job.step.clamp(0, job.totalSteps - 1)]} …';
    final subtitle = done
        ? l10n.jobDoneSubtitle
        : isError
        ? l10n.jobErrorSubtitle
        : queued
        ? l10n.jobQueuedSubtitle
        : l10n.jobActiveSubtitle;

    return PressableScale(
      onTap: () => _openJob(context, ref, job),
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: context.colors.inset,
          border: Border.all(
            color: done
                ? accent.withValues(alpha: 0.35)
                : isError
                ? AppColors.coral.withValues(alpha: 0.35)
                : context.colors.border2,
          ),
          borderRadius: BorderRadius.circular(18),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 3, color: isError ? AppColors.coral : accent),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(13, 15, 16, 15),
                  child: Row(
                    children: [
                      _JobIcon(status: job.status),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: titleColor,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: context.colors.textMut,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (done || isError)
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: context.colors.textFaint,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JobIcon extends StatelessWidget {
  const _JobIcon({required this.status});
  final JobStatus status;

  @override
  Widget build(BuildContext context) {
    Widget inner;
    switch (status) {
      case JobStatus.done:
        inner = Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: context.colors.accent,
          ),
          child: Icon(
            Icons.check_rounded,
            size: 18,
            color: context.colors.onAccent,
          ),
        );
      case JobStatus.error:
        inner = Icon(
          Icons.error_outline_rounded,
          size: 20,
          color: AppColors.coral,
        );
      case JobStatus.queued:
        // Wartet auf einen freien Slot — statisches Symbol (kein Spinner, es
        // läuft ja noch nichts).
        inner = Icon(
          Icons.schedule_rounded,
          size: 20,
          color: context.colors.textMut,
        );
      case JobStatus.retrying:
      case JobStatus.running:
        inner = SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            valueColor: AlwaysStoppedAnimation(context.colors.accent),
          ),
        );
    }
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: context.colors.surface,
      ),
      alignment: Alignment.center,
      child: inner,
    );
  }
}

// Reopen: läuft der Job noch (oder wartet/Fehler), geht's zurück auf den vollen
// Ladeschirm (beobachtet nur diesen Job, startet nichts neu); ist er fertig,
// direkt ins Ergebnis.
Future<void> _openJob(
  BuildContext context,
  WidgetRef ref,
  ActiveJob job,
) async {
  if (job.status != JobStatus.done) {
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ProcessingScreen(jobId: job.id),
        ),
      ),
    );
    return;
  }
  final repo = ref.read(repositoryProvider);
  final recResult = await repo.getRecording(job.recordingId!);
  if (!context.mounted) return;
  if (recResult.isErr) {
    // Der Eintrag existiert nicht mehr (z. B. „Alles löschen" in den
    // Einstellungen hat ihn entfernt, während die „Fertig"-Karte noch im
    // Speicher stand). Selbstheilung: die tote Karte abräumen, damit sie nicht
    // reaktionslos hängen bleibt.
    ref.read(activeJobProvider.notifier).clear(job.id);
    return;
  }
  final restrictCategory = job.restrictCategoryId == null
      ? null
      : job.categories.where((c) => c.id == job.restrictCategoryId).firstOrNull;
  unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ResultScreen(
          jobId: job.id,
          recording: recResult.value,
          statements: job.statements,
          categories: job.categories,
          restrictCategory: restrictCategory,
        ),
      ),
    ),
  );
}

// Farbige Gutter-Leiste links: ein Segment pro Kategorie des Eintrags
// (mehrfarbig, wenn mehrere Kategorien) — sonst eine Farbe bzw. ein Fallback.
class _Gutter extends StatelessWidget {
  const _Gutter({required this.cats});
  final List<Category> cats;

  @override
  Widget build(BuildContext context) {
    if (cats.isEmpty) {
      return Container(width: 6, color: context.colors.textFaint);
    }
    return SizedBox(
      width: 6,
      child: Column(
        children: [
          for (final c in cats)
            Expanded(child: Container(color: Color(c.colorValue))),
        ],
      ),
    );
  }
}

// Kategorie-Namen einer Karte, farbig, mit „·" getrennt (Mockup: „Gefühle · Arbeit").
class _CategoryNames extends StatelessWidget {
  const _CategoryNames({required this.cats});
  final List<Category> cats;

  @override
  Widget build(BuildContext context) {
    if (cats.isEmpty) {
      return Text(
        '—',
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: context.colors.textFaint,
        ),
      );
    }
    final spans = <TextSpan>[];
    for (var i = 0; i < cats.length; i++) {
      if (i > 0) {
        spans.add(
          TextSpan(
            text: '  ·  ',
            style: TextStyle(color: context.colors.textFaint),
          ),
        );
      }
      spans.add(
        TextSpan(
          text: cats[i].name,
          style: TextStyle(color: Color(cats[i].colorValue)),
        ),
      );
    }
    return Text.rich(
      TextSpan(children: spans),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
    );
  }
}

class _BulletRow extends StatelessWidget {
  const _BulletRow({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.only(top: 6, right: 9),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14.5,
                height: 1.4,
                color: context.colors.text2,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

// Auswahl-Markierung (Mehrfachauswahl im Journal): leerer Kreis / gefüllter
// Haken, links in der Kopfzeile der Karte.
class _SelectDot extends StatelessWidget {
  const _SelectDot({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? context.colors.accent : Colors.transparent,
        border: Border.all(
          color: selected ? context.colors.accent : context.colors.border3,
          width: 1.5,
        ),
      ),
      child: selected
          ? Icon(Icons.check_rounded, size: 13, color: context.colors.onAccent)
          : null,
    );
  }
}
