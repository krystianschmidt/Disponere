import 'package:disponere/core/di/active_job_provider.dart';
import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/l10n/date_text.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/core/theme/app_palette.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/l10n/app_localizations.dart';
import 'package:disponere/domain/models/journal_entry.dart';
import 'package:disponere/features/capture/processing_screen.dart';
import 'package:disponere/features/capture/result_screen.dart';
import 'package:disponere/features/journal/detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

  // Filtert nach Kategorie, Jahr/Monat und Suchbegriff (Kategorie-Namen,
  // bereinigter Text/Rohtext, Zusammenfassung).
  List<JournalEntry> _applyFilters(
      List<JournalEntry> entries, Map<String, Category> catMap) {
    final q = _query.trim().toLowerCase();
    return entries.where((e) {
      if (_catId != null && !e.categoryIds.contains(_catId)) return false;
      if (_sub != null && !e.subcategories.contains(_sub)) return false;
      final dt = e.recording.createdAt;
      if (_year != null && dt.year != _year) return false;
      if (_month != null && dt.month != _month) return false;
      if (q.isNotEmpty) {
        final names =
            e.categoryIds.map((id) => catMap[id]?.name.toLowerCase() ?? '').join(' ');
        final text = (e.recording.cleanedText ?? e.recording.rawTranscript).toLowerCase();
        final summ = e.recording.summary.map((b) => b.text.toLowerCase()).join(' ');
        if (!names.contains(q) && !text.contains(q) && !summ.contains(q)) return false;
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
        _query.trim().isNotEmpty || _catId != null || _sub != null || _year != null;
    // Unterkategorien der gewählten Kategorie (für die Filterzeile).
    final selectedCat = _catId == null ? null : catMap[_catId];
    final subOptions = selectedCat?.subcategories ?? const <String>[];

    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _JournalHeader(count: all.length),
            _SearchBar(onChanged: (v) => setState(() => _query = v)),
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
            Expanded(
              child: entriesAsync.when(
                loading: () => const _EmptyJournal(),
                error: (e, st) => const _EmptyJournal(),
                data: (_) {
                  // Laufender Job (Ladeprozess minimieren) erscheint IMMER
                  // oben unter „Gerade eben" — unabhängig von Filtern/leerer
                  // Liste, er ist noch kein regulärer Eintrag.
                  final job = ref.watch(activeJobProvider);
                  if (all.isEmpty && job == null) return const _EmptyJournal();
                  if (filtered.isEmpty && job == null) {
                    return _NoResults(onClear: hasFilter ? _clearFilters : null);
                  }
                  return _TimelineList(entries: filtered, catMap: catMap, job: job);
                },
              ),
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
          Text(l10n.journalTitle,
              style: TextStyle(
                  fontSize: 26, fontWeight: FontWeight.w600,
                  letterSpacing: -0.3, color: context.colors.text)),
          const SizedBox(height: 2),
          Text(subtitle,
              style: TextStyle(fontSize: 14, color: context.colors.textMut)),
        ],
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
                  hintStyle: TextStyle(fontSize: 15, color: context.colors.textDim),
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
                  child: Icon(Icons.close_rounded, size: 17, color: context.colors.textMut),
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
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.15) : Colors.transparent,
          border: Border.all(
              color: selected ? color.withValues(alpha: 0.5) : context.colors.border2),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!selected) ...[
              Container(width: 7, height: 7,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 6),
            ],
            Text(label,
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600,
                    color: selected ? color : context.colors.text2)),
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
      Text(AppLocalizations.of(context)!.timeLabel,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
              color: context.colors.textFaint, letterSpacing: 0.4)),
      const SizedBox(width: 8),
    ];

    if (year == null) {
      final years = <int>{for (final e in entries) e.recording.createdAt.year}
          .toList()
        ..sort((a, b) => b.compareTo(a));
      for (final y in years) {
        children.add(_pill(context: context, label: '$y', selected: false, onTap: () => onYear(y)));
      }
    } else {
      children.add(_pill(
          context: context, label: '$year', selected: true, onTap: onClearYear, back: true));
      final months = <int>{
        for (final e in entries)
          if (e.recording.createdAt.year == year) e.recording.createdAt.month
      }.toList()
        ..sort();
      for (final m in months) {
        children.add(_pill(
            context: context,
            label: monthShort(DateTime(2000, m), locale),
            selected: month == m,
            onTap: () => onMonth(month == m ? null : m)));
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
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? context.colors.text.withValues(alpha: 0.14) : Colors.transparent,
            border: Border.all(
                color: selected
                    ? context.colors.text.withValues(alpha: 0.4)
                    : context.colors.border2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (back) ...[
              Icon(Icons.chevron_left_rounded, size: 14, color: context.colors.text),
              const SizedBox(width: 2),
            ],
            Text(label,
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w600,
                    color: selected ? context.colors.text : context.colors.text2)),
          ]),
        ),
      ),
    );
  }
}

// ---- Timeline list (grouped by month, one card per recording) ----

class _TimelineList extends StatelessWidget {
  const _TimelineList({required this.entries, required this.catMap, this.job});
  final List<JournalEntry> entries;
  final Map<String, Category> catMap;

  /// Laufender/fertiger Ladeprozess (Minimieren) — erscheint als eigene
  /// Gruppe „Gerade eben" oberhalb der Monatsgruppen.
  final ActiveJob? job;

  @override
  Widget build(BuildContext context) {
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
    if (job != null) {
      children.add(_MonthSeparator(label: AppLocalizations.of(context)!.justNowLabel));
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 11),
        child: JobCard(job: job!),
      ));
    }
    for (final key in groups.keys) {
      children.add(_MonthSeparator(label: key));
      for (final entry in groups[key]!) {
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 11),
          child: JournalEntryCard(entry: entry, catMap: catMap),
        ));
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
          Text(label.toUpperCase(),
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700,
                  color: context.colors.textDim, letterSpacing: 0.6)),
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
          Icon(Icons.auto_stories_outlined, size: 36, color: context.colors.border3),
          SizedBox(height: 12),
          Text(AppLocalizations.of(context)!.noEntriesYet,
              style: TextStyle(fontSize: 15, color: context.colors.textMut)),
          const SizedBox(height: 4),
          Text(AppLocalizations.of(context)!.recordSomethingHint,
              style: TextStyle(fontSize: 13, color: context.colors.textFaint)),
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
          Icon(Icons.search_off_rounded, size: 36, color: context.colors.border3),
          const SizedBox(height: 12),
          Text(AppLocalizations.of(context)!.noEntriesFound,
              style: TextStyle(fontSize: 15, color: context.colors.textMut)),
          const SizedBox(height: 4),
          Text(AppLocalizations.of(context)!.tryOtherSearch,
              style: TextStyle(fontSize: 13, color: context.colors.textFaint)),
          if (onClear != null) ...[
            const SizedBox(height: 16),
            GestureDetector(
              onTap: onClear,
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                decoration: BoxDecoration(
                  border: Border.all(color: context.colors.border3),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(AppLocalizations.of(context)!.resetFilter,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.colors.text2)),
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
  });
  final JournalEntry entry;
  final Map<String, Category> catMap;

  /// Journal-Timeline: Stichpunkte (true). Home „Zuletzt": bereinigter Text (false).
  final bool showBullets;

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
    final cats =
        entry.categoryIds.map((id) => catMap[id]).whereType<Category>().toList();
    final bullets = entry.recording.summary;

    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DetailScreen(recordingId: entry.recording.id),
        ),
      ),
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: context.colors.inset,
          border: Border.all(color: context.colors.surface2),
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
                      Row(children: [
                        Expanded(child: _CategoryNames(cats: cats)),
                        const SizedBox(width: 8),
                        Text(_cardDate(context, entry.recording.createdAt),
                            style: TextStyle(fontSize: 12, color: context.colors.textDim)),
                      ]),
                      const SizedBox(height: 8),
                      if (showBullets && bullets.isNotEmpty)
                        for (final b in bullets.take(3))
                          _BulletRow(
                            text: b.text,
                            color: catMap[b.categoryId] != null
                                ? Color(catMap[b.categoryId]!.colorValue)
                                : context.colors.textDim,
                          )
                      else
                        Text(_preview(entry),
                            style: TextStyle(fontSize: 14.5, height: 1.45, color: context.colors.text2),
                            maxLines: 3, overflow: TextOverflow.ellipsis),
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
    final done = job.done && job.error == null;
    final accent = done ? context.colors.accent : context.colors.border3;
    final titleColor = done ? context.colors.accent : context.colors.text2;
    final title = done
        ? l10n.jobDoneTitle
        : '${stepLabels(l10n, isText: job.isText)[job.step.clamp(0, job.totalSteps - 1)]} …';
    final subtitle = done ? l10n.jobDoneSubtitle : l10n.jobActiveSubtitle;

    return GestureDetector(
      onTap: () => _openJob(context, ref, job),
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: context.colors.inset,
          border: Border.all(color: done ? accent.withValues(alpha: 0.35) : context.colors.border2),
          borderRadius: BorderRadius.circular(18),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 3, color: accent),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(13, 15, 16, 15),
                  child: Row(
                    children: [
                      _JobIcon(done: done),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title,
                                style: TextStyle(
                                    fontSize: 14.5, fontWeight: FontWeight.w700, color: titleColor)),
                            const SizedBox(height: 2),
                            Text(subtitle,
                                style: TextStyle(fontSize: 12.5, color: context.colors.textMut)),
                          ],
                        ),
                      ),
                      if (done)
                        Icon(Icons.chevron_right_rounded, size: 18, color: context.colors.textFaint),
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
  const _JobIcon({required this.done});
  final bool done;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(shape: BoxShape.circle, color: context.colors.surface),
      alignment: Alignment.center,
      child: done
          ? Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(shape: BoxShape.circle, color: context.colors.accent),
              child: Icon(Icons.check_rounded, size: 18, color: context.colors.onAccent),
            )
          : SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                valueColor: AlwaysStoppedAnimation(context.colors.accent),
              ),
            ),
    );
  }
}

// Reopen: läuft der Job noch, geht's zurück auf den vollen Ladeschirm
// (beobachtet nur, startet nichts neu); ist er fertig, direkt ins Ergebnis.
Future<void> _openJob(BuildContext context, WidgetRef ref, ActiveJob job) async {
  if (!job.done) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ProcessingScreen()),
    );
    return;
  }
  final repo = ref.read(repositoryProvider);
  final recResult = await repo.getRecording(job.recordingId!);
  if (!context.mounted) return;
  if (recResult.isErr) return;
  final restrictCategory = job.restrictCategoryId == null
      ? null
      : job.categories.where((c) => c.id == job.restrictCategoryId).firstOrNull;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ResultScreen(
        recording: recResult.value,
        statements: job.statements,
        categories: job.categories,
        restrictCategory: restrictCategory,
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
      return Text('—',
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: context.colors.textFaint));
    }
    final spans = <TextSpan>[];
    for (var i = 0; i < cats.length; i++) {
      if (i > 0) {
        spans.add(TextSpan(text: '  ·  ', style: TextStyle(color: context.colors.textFaint)));
      }
      spans.add(TextSpan(text: cats[i].name, style: TextStyle(color: Color(cats[i].colorValue))));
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
            width: 6, height: 6,
            margin: const EdgeInsets.only(top: 6, right: 9),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          Expanded(
            child: Text(text,
                style: TextStyle(fontSize: 14.5, height: 1.4, color: context.colors.text2),
                maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }
}
