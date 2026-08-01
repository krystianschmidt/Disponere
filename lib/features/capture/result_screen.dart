import 'dart:async';
import 'package:disponere/core/theme/app_palette.dart';

import 'package:disponere/core/di/active_job_provider.dart';
import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/core/text/rich_marks.dart';
import 'package:disponere/core/text/text_utils.dart';
import 'package:disponere/core/widgets/pressable_scale.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/domain/models/task.dart';
import 'package:disponere/features/journal/detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/date_text.dart';
import '../../core/theme/app_colors.dart';
import '../../l10n/app_localizations.dart';

enum _Tab { summary, clean, raw }

class ResultScreen extends ConsumerStatefulWidget {
  const ResultScreen({
    super.key,
    required this.jobId,
    required this.recording,
    required this.statements,
    required this.categories,
    this.restrictCategory,
  });

  /// Der Job, dessen Ergebnis hier gezeigt wird — Speichern/Verwerfen räumen
  /// genau diesen Job aus der Queue ab (`activeJobProvider.clear`).
  final String jobId;

  /// Die Aufnahme als Paket (Fließtext + Stichpunkte + Roh).
  final Recording recording;

  /// Klassifizierte Phrasen (Kategorie-Marks) für Inline-Farben + Tags.
  final List<Statement> statements;
  final List<Category> categories;

  /// War die Aufnahme auf eine Kategorie beschränkt? Dann Hinweis-Banner.
  final Category? restrictCategory;

  @override
  ConsumerState<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends ConsumerState<ResultScreen> {
  _Tab _tab = _Tab.clean;
  bool _actionBusy = false;

  /// Bestätigt den Eintrag: `ready` → `done`. ERST damit wird er ein normaler
  /// Timeline-Eintrag. Vorher (ready) bleibt er die „fertig zur Ansicht"-Karte —
  /// auch über ein App-Schließen hinweg (der Zustand ist persistent).
  Future<Result<void>> _confirm() async {
    final rec = widget.recording;
    if (rec.status == ProcessingStatus.done) return const Ok(null);
    return ref
        .read(repositoryProvider)
        .saveRecording(
          rec.copyWith(
            status: ProcessingStatus.done,
            updatedAt: DateTime.now(),
          ),
        );
  }

  void _showActionError(String action, Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppLocalizations.of(context)!.actionFailed(action, '$error'),
        ),
      ),
    );
  }

  // Speichern beendet den Job (Home/Journal zeigen den fertigen Eintrag
  // fortan ganz normal statt der Job-Karte, s. activeJobProvider).
  Future<void> _save() async {
    if (_actionBusy) return;
    setState(() => _actionBusy = true);
    final result = await _confirm();
    if (!mounted) return;
    if (result.isErr) {
      setState(() => _actionBusy = false);
      _showActionError(AppLocalizations.of(context)!.save, result.error);
      return;
    }
    ref.read(activeJobProvider.notifier).clear(widget.jobId);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  // Speichern (Eintrag ist bereits persistiert) und direkt die Detail-Ansicht
  // öffnen — dort lässt sich korrigieren. Ersetzt den Result-Screen im Stack,
  // sodass „Zurück" aus dem Detail zur Startseite führt.
  Future<void> _saveAndEdit() async {
    if (_actionBusy) return;
    setState(() => _actionBusy = true);
    final result = await _confirm();
    if (!mounted) return;
    if (result.isErr) {
      setState(() => _actionBusy = false);
      _showActionError(AppLocalizations.of(context)!.save, result.error);
      return;
    }
    ref.read(activeJobProvider.notifier).clear(widget.jobId);
    unawaited(
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => DetailScreen(recordingId: widget.recording.id),
        ),
      ),
    );
  }

  void _showDiscardDialog() {
    showDialog<void>(
      context: context,
      builder: (_) => _DiscardDialog(onConfirm: () => unawaited(_doDiscard())),
    );
  }

  Future<void> _doDiscard() async {
    if (_actionBusy) return;
    setState(() => _actionBusy = true);
    final result = await ref
        .read(repositoryProvider)
        .deleteRecording(widget.recording.id);
    if (!mounted) return;
    if (result.isErr) {
      setState(() => _actionBusy = false);
      _showActionError(AppLocalizations.of(context)!.discard, result.error);
      return;
    }
    ref.read(activeJobProvider.notifier).clear(widget.jobId);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  // Minimieren: nur diesen Screen schließen, der Job bleibt fertig/aktiv in
  // activeJobProvider — die Job-Karte in Home/Journal bleibt tippbar.
  void _minimize() => Navigator.of(context).pop();

  Category? _catFor(String? id) {
    if (id == null) return null;
    try {
      return widget.categories.firstWhere((c) => c.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ResultHeader(
                createdAt: widget.recording.createdAt,
                onMinimize: _minimize,
              ),
              // Auto-Titel (frisch generiert = unbestätigt → kursiv/gedimmt,
              // wie im Detail-Kopf; leer ⇒ Zeile verborgen). Nur Anzeige — das
              // Bearbeiten des Titels passiert im Detail-Bearbeiten-Modus.
              if ((widget.recording.title ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  widget.recording.title!.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    fontStyle: FontStyle.italic,
                    letterSpacing: -0.1,
                    color: context.colors.text3,
                  ),
                ),
              ],
              // TODO(phase3): Bei Beschränkung auf eine Unterkategorie hier „› Sub"
              //   mit anzeigen (restrictSubcategory bis hierher durchreichen — der
              //   Eintrag ist bereits korrekt getaggt, rein kosmetisch).
              if (widget.restrictCategory case final r?) ...[
                const SizedBox(height: 16),
                _RestrictBanner(category: r),
              ],
              const SizedBox(height: 16),
              _CategoryRow(
                statements: widget.statements,
                categories: widget.categories,
              ),
              const SizedBox(height: 22),
              _TabBar(selected: _tab, onTab: (t) => setState(() => _tab = t)),
              const SizedBox(height: 18),
              Expanded(
                child: SingleChildScrollView(
                  child: switch (_tab) {
                    _Tab.summary => _SummaryContent(
                      summary: widget.recording.summary,
                      catFor: _catFor,
                    ),
                    _Tab.clean => _CleanContent(
                      cleanedText:
                          widget.recording.cleanedText ??
                          widget.recording.rawTranscript,
                      statements: widget.statements,
                      // Auto-Aufgaben dieser Notiz unterstreichen — wie in der
                      // Detail-Ansicht (fehlte hier; Geräte-Feedback 2026-07-24).
                      tasks: [
                        for (final t
                            in ref.watch(tasksProvider).valueOrNull ??
                                const <Task>[])
                          if (t.recordingId == widget.recording.id) t,
                      ],
                      catFor: _catFor,
                    ),
                    _Tab.raw => _RawContent(
                      rawTranscript: widget.recording.rawTranscript,
                    ),
                  },
                ),
              ),
              const SizedBox(height: 20),
              _ActionButtons(
                onSave: _save,
                onSaveAndEdit: _saveAndEdit,
                onDiscard: _showDiscardDialog,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Header ────────────────────────────────────────────────────────────────────

class _ResultHeader extends StatelessWidget {
  const _ResultHeader({required this.createdAt, required this.onMinimize});
  final DateTime createdAt;
  final VoidCallback onMinimize;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).languageCode;
    final time = timeHm(createdAt, locale);
    final date =
        '${createdAt.day}. ${monthShort(createdAt, locale)} ${createdAt.year}';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          PressableScale(
            scale: 0.9,
            onTap: onMinimize,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.colors.surface,
                border: Border.all(color: context.colors.border2),
              ),
              child: Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 20,
                color: context.colors.text2,
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Label bleibt IMMER vollständig sichtbar (kurz, konstant) — der
          // Minimieren-Button nimmt der Zeile Platz weg, das variable Datum
          // (kann je nach Sprache/Datum länger werden) weicht stattdessen aus.
          Text(
            AppLocalizations.of(context)!.newEntryLabel,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.colors.textDim,
              letterSpacing: 0.5,
            ),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              '$time · $date',
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 13, color: context.colors.textMut),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Restrict banner (Aufnahme war auf eine Kategorie beschränkt) ──────────────

class _RestrictBanner extends StatelessWidget {
  const _RestrictBanner({required this.category});
  final Category category;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.colorValue);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.filter_list_rounded, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)!.restrictedTo(category.name),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  AppLocalizations.of(context)!.onlyThisCategoryHint,
                  style: TextStyle(fontSize: 12, color: context.colors.textMut),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Category row (distinct entry tags) ────────────────────────────────────────

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.statements, required this.categories});
  final List<Statement> statements;
  final List<Category> categories;

  @override
  Widget build(BuildContext context) {
    if (statements.isEmpty) {
      return Text(
        AppLocalizations.of(context)!.autoSortedNone,
        style: TextStyle(fontSize: 12, color: context.colors.textDim),
      );
    }

    final seen = <String>{};
    final distinctIds = <String>[];
    for (final s in statements) {
      if (seen.add(s.categoryId)) distinctIds.add(s.categoryId);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context)!.autoSorted,
          style: TextStyle(fontSize: 12, color: context.colors.textDim),
        ),
        const SizedBox(height: 9),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: distinctIds.map((id) {
            final cat = categories.where((c) => c.id == id).firstOrNull;
            if (cat == null) return const SizedBox.shrink();
            // In Phase 1 werden Kategorien nicht dynamisch angelegt → jede hier
            // wurde dem Eintrag ZUGEORDNET (nie „neu angelegt"). Badge zeigt das
            // ehrlich als „hinzugefügt".
            // TODO(phase3): echtes NEU vs. HINZUGEFÜGT — markieren, welche
            //   Kategorie durch DIESE Aufnahme erstmals entstanden ist (Mockup: „NEU").
            return _CategoryChip(
              label: cat.name,
              color: Color(cat.colorValue),
              badge: AppLocalizations.of(context)!.addedBadge,
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.label, required this.color, this.badge});
  final String label;
  final Color color;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(11, 6, badge == null ? 12 : 8, 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          if (badge != null) ...[
            const SizedBox(width: 7),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                badge!.toUpperCase(),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                  color: color,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Tab bar ───────────────────────────────────────────────────────────────────

class _TabBar extends StatelessWidget {
  const _TabBar({required this.selected, required this.onTab});
  final _Tab selected;
  final ValueChanged<_Tab> onTab;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: context.colors.inset,
        border: Border.all(color: context.colors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          _TabBtn(
            label: AppLocalizations.of(context)!.tabSummary,
            tab: _Tab.summary,
            selected: selected,
            onTap: onTab,
          ),
          _TabBtn(
            label: AppLocalizations.of(context)!.tabCleaned,
            tab: _Tab.clean,
            selected: selected,
            onTap: onTab,
          ),
          _TabBtn(
            label: AppLocalizations.of(context)!.tabRaw,
            tab: _Tab.raw,
            selected: selected,
            onTap: onTab,
          ),
        ],
      ),
    );
  }
}

class _TabBtn extends StatelessWidget {
  const _TabBtn({
    required this.label,
    required this.tab,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final _Tab tab;
  final _Tab selected;
  final ValueChanged<_Tab> onTap;

  @override
  Widget build(BuildContext context) {
    final active = tab == selected;
    return Expanded(
      child: PressableScale(
        onTap: () => onTap(tab),
        // Aktiv-Hintergrund ohne Animation (s. Detail-TabBar).
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? context.colors.surface2 : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: active ? context.colors.text : context.colors.textMut,
            ),
          ),
        ),
      ),
    );
  }
}

// ── Zusammenfassung: kurze Stichpunkte, je farbig nach Kategorie ──────────────

class _SummaryContent extends StatelessWidget {
  const _SummaryContent({required this.summary, required this.catFor});
  final List<SummaryBullet> summary;
  final Category? Function(String?) catFor;

  @override
  Widget build(BuildContext context) {
    if (summary.isEmpty) {
      return Text(
        AppLocalizations.of(context)!.noSummaryCreated,
        style: TextStyle(
          fontSize: 16,
          height: 1.5,
          color: context.colors.textMut,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: summary.map((b) {
        final cat = catFor(b.categoryId);
        final color = cat != null
            ? Color(cat.colorValue)
            : context.colors.textDim;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  b.text,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.5,
                    color: context.colors.textSoft,
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

// ── Bereinigt: EIN Fließtext, Kategorie-Phrasen farbig inline ─────────────────

class _CleanContent extends StatelessWidget {
  const _CleanContent({
    required this.cleanedText,
    required this.statements,
    required this.tasks,
    required this.catFor,
  });
  final String cleanedText;
  final List<Statement> statements;

  /// Aufgaben dieser Notiz — ihre Quellstelle wird unterstrichen (wie im Detail).
  final List<Task> tasks;
  final Category? Function(String?) catFor;

  @override
  Widget build(BuildContext context) {
    if (cleanedText.isEmpty) {
      return Text(
        AppLocalizations.of(context)!.noCleanedText,
        style: TextStyle(
          fontSize: 16,
          height: 1.72,
          color: context.colors.textDim,
        ),
      );
    }

    // Kategorie-Farben (Cursor-Matching: doppelt vorkommende Segmente treffen
    // ihr jeweiliges Vorkommen) + Aufgaben-Unterstreichung, verschmolzen in
    // [TextMarks] — dieselbe Mechanik wie die Detail-Ansicht.
    final marks = TextMarks(cleanedText);
    for (final r in matchPhrasesInOrder(cleanedText, [
      for (final s in statements) s.text,
    ])) {
      final cat = catFor(statements[r.phraseIndex].categoryId);
      if (cat != null) marks.setColor(r.start, r.end, Color(cat.colorValue));
    }
    for (final r in taskRangesIn(
      cleanedText,
      tasks,
      catFor,
      fallback: context.colors.textDim,
    )) {
      marks.setUnderline(r.start, r.end, r.color);
    }

    return Text.rich(
      marks.build(),
      style: TextStyle(
        fontSize: 17,
        height: 1.72,
        color: context.colors.textSoft,
      ),
    );
  }
}

// ── Roh ───────────────────────────────────────────────────────────────────────

class _RawContent extends StatelessWidget {
  const _RawContent({required this.rawTranscript});
  final String rawTranscript;

  @override
  Widget build(BuildContext context) {
    return Text(
      rawTranscript.isEmpty
          ? AppLocalizations.of(context)!.noTranscript
          : rawTranscript,
      style: TextStyle(
        fontSize: 16,
        height: 1.7,
        color: context.colors.textDim2,
        fontStyle: FontStyle.italic,
      ),
    );
  }
}

// ── Action buttons ────────────────────────────────────────────────────────────

class _ActionButtons extends StatelessWidget {
  const _ActionButtons({
    required this.onSave,
    required this.onSaveAndEdit,
    required this.onDiscard,
  });
  final VoidCallback onSave;
  final VoidCallback onSaveAndEdit;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        PressableScale(
          onTap: onSaveAndEdit,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 15),
            decoration: BoxDecoration(
              border: Border.all(color: context.colors.border3),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.edit_rounded, size: 17, color: context.colors.text),
                const SizedBox(width: 8),
                Text(
                  AppLocalizations.of(context)!.saveAndEdit,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: context.colors.text,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 11),
        PressableScale(
          onTap: onSave,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: context.colors.text,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Text(
              AppLocalizations.of(context)!.saveToJournal,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                // Label auf dem c.text-gefüllten Button = c.bg (Inverses).
                // onAccent kollidierte auf hellen Themes (dunkel auf dunkel).
                color: context.colors.bg,
              ),
            ),
          ),
        ),
        const SizedBox(height: 11),
        PressableScale(
          onTap: onDiscard,
          child: SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                AppLocalizations.of(context)!.discard,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: context.colors.textMut,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Discard dialog ────────────────────────────────────────────────────────────

class _DiscardDialog extends StatelessWidget {
  const _DiscardDialog({required this.onConfirm});
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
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
              AppLocalizations.of(context)!.discardRecordingTitle,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              AppLocalizations.of(context)!.discardRecordingBody,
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
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        border: Border.all(color: context.colors.border3),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Text(
                        AppLocalizations.of(context)!.cancel,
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
                    onTap: () {
                      Navigator.of(context).pop();
                      onConfirm();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: AppColors.coral,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Text(
                        AppLocalizations.of(context)!.discard,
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
