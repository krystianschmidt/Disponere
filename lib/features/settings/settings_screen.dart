import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/di/active_job_provider.dart';
import '../../core/di/providers.dart';
import '../../core/diagnostics.dart';
import '../../core/identity/user_identity.dart';
import '../../core/lang/language_controller.dart';
import '../../core/result.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/theme/theme_l10n.dart';
import '../../core/widgets/pressable_scale.dart';
import '../../domain/models/category.dart';
import '../../l10n/app_localizations.dart';
import '../onboarding/onboarding_screen.dart';
import 'appearance_screen.dart';
import 'language_screen.dart';

// Einstellungen-Tab — gruppierte Struktur wie im Design-Mockup (Stimme.dc.html).
// Kategorien + Hilfe + Einführung + Erscheinungsbild sind echt; Backup bleibt Platzhalter.
// TODO(phase2/3): Backup & Export (E2EE/.dpn).

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  void _placeholder(BuildContext context, String title, String body) {
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _PlaceholderScreen(title: title, body: body)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final themeName = themeDisplayName(
        l10n,
        kThemes.firstWhere(
            (t) => t.id == ref.watch(themeSettingsProvider).themeId,
            orElse: () => kThemes.first));
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
          children: [
            Text(l10n.settingsTitle,
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600,
                    letterSpacing: -0.3, color: context.colors.text)),
            const SizedBox(height: 18),

            // Privacy-Banner (grün) wie im Mockup.
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
              decoration: BoxDecoration(
                color: context.colors.greenSurf,
                border: Border.all(color: context.colors.greenBorder),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(children: [
                Icon(Icons.lock_outline_rounded, size: 20, color: AppColors.offlineGreen),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.privacyBannerTitle,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFFBCD6B5))),
                      const SizedBox(height: 1),
                      Text(l10n.privacyBannerBody,
                          style: const TextStyle(fontSize: 13, color: Color(0xFF8AA085))),
                    ],
                  ),
                ),
              ]),
            ),

            _Section(label: l10n.sectionAppearance, rows: [
              _SettingsTile(
                label: l10n.appearanceTile,
                value: themeName,
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const AppearanceScreen())),
              ),
            ]),

            _Section(label: l10n.sectionProcessing, rows: [
              _SettingsTile(
                label: l10n.settingsLanguage,
                value: kLanguageNames[ref.watch(languageProvider)] ?? 'Deutsch',
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const LanguageScreen())),
              ),
              _SettingsTile(label: l10n.aiModelTile, value: l10n.aiModelValue),
              _SettingsTile(
                label: l10n.manageCategories,
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const CategoriesScreen())),
              ),
            ]),

            _Section(label: l10n.sectionDataSecurity, rows: [
              _SettingsTile(
                label: l10n.encryptionTile,
                trailing: const _OnBadge(),
              ),
              _SettingsTile(
                label: l10n.backupTile,
                value: 'E2E',
                onTap: () => _placeholder(
                    context, l10n.backupTile, l10n.backupPlaceholderBody),
              ),
              _SettingsTile(label: l10n.localStorageTile, value: l10n.onDeviceValue),
            ]),

            _Section(label: l10n.sectionHelp, rows: [
              _SettingsTile(
                label: l10n.howItWorksTile,
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const HelpScreen())),
              ),
              _SettingsTile(
                label: l10n.viewIntroTile,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (ctx) => OnboardingScreen(onDone: () => Navigator.of(ctx).pop()))),
              ),
            ]),

            // Test-Werkzeuge — NUR bei aktiven Diagnose-Logs (kVerboseLog), also
            // im Test-Build. Ein Produktions-Build (--dart-define=DISPONERE_VERBOSE
            // =false) zeigt diesen Abschnitt nicht. Für die Geräte-Qualitätsprüfung:
            // Einträge/Aufgaben leeren OHNE die Modelle neu laden zu müssen.
            if (kVerboseLog)
              _Section(label: 'Test-Werkzeuge', rows: [
                const _ClearEntriesTile(),
              ]),

            const SizedBox(height: 24),
            Center(
              child: Text(l10n.settingsFooter,
                  style: TextStyle(fontSize: 12, color: context.colors.textFaint)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dev-Werkzeug (nur [kVerboseLog]): löscht ALLE Einträge + Aufgaben, damit man
/// die Qualitätsprüfung mit sauberem Stand starten kann. Kategorien und die
/// heruntergeladenen Modelle bleiben (kein `pm clear` → keine 2,2 GB Re-Download).
class _ClearEntriesTile extends ConsumerStatefulWidget {
  const _ClearEntriesTile();

  @override
  ConsumerState<_ClearEntriesTile> createState() => _ClearEntriesTileState();
}

class _ClearEntriesTileState extends ConsumerState<_ClearEntriesTile> {
  bool _busy = false;

  Future<void> _clear() async {
    if (_busy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: context.colors.inset,
        title: Text('Alle Einträge löschen?'),
        content: Text(
            'Löscht alle Aufnahmen, deren Textstellen und alle Aufgaben. '
            'Kategorien und Modelle bleiben. Nicht rückgängig machbar.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Abbrechen', style: TextStyle(color: context.colors.text2)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Löschen', style: TextStyle(color: AppColors.coral)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    final repo = ref.read(repositoryProvider);
    final userId = ref.read(currentUserIdProvider);
    var recs = 0, tasks = 0;
    try {
      final recordings = await repo.watchRecordings(userId: userId).first;
      for (final r in recordings) {
        final res = await repo.deleteRecording(r.id);
        if (res.isOk) recs++;
      }
      final taskList = await repo.watchTasks(userId: userId).first;
      for (final t in taskList) {
        final res = await repo.deleteTask(t.id);
        if (res.isOk) tasks++;
      }
      // Auch die aktiven Job-Karten (laufend/wartend/„fertig zur Ansicht")
      // abräumen — ihre Einträge sind jetzt weg; sonst blieben tote Karten.
      await ref.read(activeJobProvider.notifier).clearAll();
    } catch (_) {/* best-effort */}
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Gelöscht: $recs Einträge, $tasks Aufgaben.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _busy ? null : _clear,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        child: Row(children: [
          const Expanded(
            child: Text('Alle Einträge & Aufgaben löschen',
                style: TextStyle(fontSize: 16, color: AppColors.coral)),
          ),
          if (_busy)
            const SizedBox(
                width: 16, height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.coral))
          else
            Icon(Icons.delete_sweep_outlined, size: 19, color: AppColors.coral),
        ]),
      ),
    );
  }
}

// Ein Abschnitt: Label + gerahmte Karte mit Zeilen (Trenner dazwischen).
class _Section extends StatelessWidget {
  const _Section({required this.label, required this.rows});
  final String label;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      children.add(rows[i]);
      if (i < rows.length - 1) {
        children.add(Divider(height: 1, thickness: 1, color: context.colors.surface2));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 24, bottom: 10),
          child: Text(label.toUpperCase(),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                  letterSpacing: 0.5, color: context.colors.textDim)),
        ),
        Container(
          decoration: BoxDecoration(
            color: context.colors.surface,
            border: Border.all(color: context.colors.border),
            borderRadius: BorderRadius.circular(16),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        ),
      ],
    );
  }
}

// Eine Zeile: Label + optionaler Wert/Trailing. onTap → Chevron (navigierbar).
class _SettingsTile extends StatelessWidget {
  const _SettingsTile({required this.label, this.value, this.trailing, this.onTap});
  final String label;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        child: Row(children: [
          Expanded(
            child: Text(label, style: TextStyle(fontSize: 16, color: context.colors.text)),
          ),
          if (value != null)
            Text(value!, style: TextStyle(fontSize: 15, color: context.colors.textMut)),
          ?trailing,
          if (onTap != null) ...[
            const SizedBox(width: 8),
            Icon(Icons.chevron_right_rounded, size: 18, color: context.colors.textDim),
          ],
        ]),
      ),
    );
  }
}

// „An"-Anzeige für die (immer aktive) Verschlüsselung.
class _OnBadge extends StatelessWidget {
  const _OnBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: context.colors.greenSurf,
        border: Border.all(color: context.colors.greenBorder),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(AppLocalizations.of(context)!.onBadge,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.offlineGreen)),
    );
  }
}

// ── Hilfe (FAQ-Akkordeon) ─────────────────────────────────────────────────────

class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  int? _open;

  List<(String, String)> _faq(AppLocalizations l10n) => [
        (l10n.faqQ1, l10n.faqA1),
        (l10n.faqQ2, l10n.faqA2),
        (l10n.faqQ3, l10n.faqA3),
        (l10n.faqQ4, l10n.faqA4),
        (l10n.faqQ5, l10n.faqA5),
        (l10n.faqQ6, l10n.faqA6),
      ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final faq = _faq(l10n);
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 28),
          children: [
            _BackHeader(label: l10n.settingsTitle),
            const SizedBox(height: 8),
            Text(l10n.helpTitle,
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600,
                    letterSpacing: -0.3, color: context.colors.text)),
            const SizedBox(height: 2),
            Text(l10n.helpSubtitle,
                style: TextStyle(fontSize: 14, color: context.colors.textMut)),
            const SizedBox(height: 16),
            for (var i = 0; i < faq.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: _FaqItem(
                  question: faq[i].$1,
                  answer: faq[i].$2,
                  open: _open == i,
                  onTap: () => setState(() => _open = _open == i ? null : i),
                ),
              ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
              decoration: BoxDecoration(
                color: context.colors.greenSurf,
                border: Border.all(color: context.colors.greenBorder),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                l10n.helpFooter,
                style: const TextStyle(fontSize: 13.5, height: 1.5, color: Color(0xFF8AA085)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FaqItem extends StatelessWidget {
  const _FaqItem({required this.question, required this.answer, required this.open, required this.onTap});
  final String question;
  final String answer;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border.all(color: context.colors.border),
        borderRadius: BorderRadius.circular(15),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PressableScale(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(
                  child: Text(question,
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, height: 1.4, color: context.colors.text)),
                ),
                const SizedBox(width: 12),
                Icon(open ? Icons.remove_rounded : Icons.add_rounded, size: 18, color: context.colors.textDim2),
              ]),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text(answer,
                  style: TextStyle(fontSize: 14.5, height: 1.62, color: context.colors.text3)),
            ),
        ],
      ),
    );
  }
}

// ── Kategorien-Screen (Liste; Bearbeiten ist Platzhalter) ─────────────────────

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(categoriesListProvider).valueOrNull ?? const <Category>[];
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 24),
          children: [
            _BackHeader(label: AppLocalizations.of(context)!.settingsTitle),
            const SizedBox(height: 8),
            Text(AppLocalizations.of(context)!.categoriesLabel,
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600,
                    letterSpacing: -0.3, color: context.colors.text)),
            const SizedBox(height: 2),
            Text(AppLocalizations.of(context)!.categoriesSubtitle,
                style: TextStyle(fontSize: 14, color: context.colors.textMut)),
            const SizedBox(height: 18),
            for (final c in cats) _CategoryRow(category: c),
            const SizedBox(height: 4),
            // Neue Kategorie: Name/Farbe/Unterkategorien; der Classifier-Prototyp
            // wird aus Name + Unterkategorien abgeleitet (leere description).
            _DashedButton(
              label: AppLocalizations.of(context)!.addCategoryTitle,
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const EditCategoryScreen())),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.category});
  final Category category;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.colorValue);
    return PressableScale(
      // Name, Farbe und Unterkategorien bearbeiten (EditCategoryScreen).
      onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => EditCategoryScreen(category: category))),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: context.colors.inset)),
        ),
        child: Row(
          children: [
            Container(
              width: 30, height: 30,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                border: Border.all(color: color.withValues(alpha: 0.35)),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Center(
                child: Container(width: 13, height: 13,
                    decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(category.name,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: context.colors.text)),
                  const SizedBox(height: 2),
                  Text(
                    category.subcategories.isEmpty
                        ? AppLocalizations.of(context)!.noSubcategoriesYet
                        : category.subcategories.map((s) => '› $s').join('  '),
                    style: TextStyle(fontSize: 13, color: context.colors.textDim),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: context.colors.textDim),
          ],
        ),
      ),
    );
  }
}

// ── Kategorie anlegen / bearbeiten (Name + Farbe + Unterkategorien) ────────────
// `category == null` → NEUE Kategorie: die `description` bleibt leer, der
// Classifier leitet den Prototyp aus Name + Unterkategorien ab (prototypeTextFor).
// Beim BEARBEITEN bleibt die getunte Default-`description` unangetastet →
// Klassifikation der Default-Kategorien unverändert. Layout 1:1 zum Design-Mockup.

const _uuid = Uuid();

const _palette = <int>[
  0xFFEC9AB8, 0xFF6BA3D6, 0xFF7BC47F, 0xFF9B7EC8, 0xFF4DBDBD,
  0xFFCCBB44, 0xFF888888, 0xFFCF6A5C, 0xFFD4B483, 0xFF8FB98A,
];

class EditCategoryScreen extends ConsumerStatefulWidget {
  const EditCategoryScreen({super.key, this.category});

  /// `null` = neue Kategorie anlegen.
  final Category? category;

  @override
  ConsumerState<EditCategoryScreen> createState() => _EditCategoryScreenState();
}

class _EditCategoryScreenState extends ConsumerState<EditCategoryScreen> {
  late final TextEditingController _name;
  late int _color;
  late final List<TextEditingController> _subs;
  bool _saving = false;

  bool get _isNew => widget.category == null;

  @override
  void initState() {
    super.initState();
    final c = widget.category;
    _name = TextEditingController(text: c?.name ?? '');
    _color = c?.colorValue ?? _palette.first;
    _subs = [
      for (final s in c?.subcategories ?? const <String>[])
        TextEditingController(text: s),
    ];
  }

  @override
  void dispose() {
    _name.dispose();
    for (final s in _subs) {
      s.dispose();
    }
    super.dispose();
  }

  void _addSub() => setState(() => _subs.add(TextEditingController()));

  void _removeSub(int i) => setState(() => _subs.removeAt(i).dispose());

  List<String> _collectSubs() =>
      _subs.map((c) => c.text.trim()).where((t) => t.isNotEmpty).toList();

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _saving) return;
    setState(() => _saving = true);
    final subs = _collectSubs();
    final repo = ref.read(repositoryProvider);

    final Category toSave;
    if (_isNew) {
      // sort_order ans Ende hängen; description leer lassen → Prototyp aus
      // Name + Unterkategorien (prototypeTextFor). So klassifiziert die neue
      // Kategorie sofort mit. Reihenfolge direkt aus dem Repo (immer aktuell),
      // nicht aus dem evtl. noch nicht aufgelösten FutureProvider-Cache.
      final userId = ref.read(currentUserIdProvider);
      final existingRes = await repo.getCategories(userId: userId);
      if (!mounted) return;
      final existing = existingRes.isOk ? existingRes.value : const <Category>[];
      final maxOrder =
          existing.fold<int>(-1, (m, c) => c.sortOrder > m ? c.sortOrder : m);
      toSave = Category(
        id: _uuid.v4(),
        userId: userId,
        name: name,
        colorValue: _color,
        description: '',
        sortOrder: maxOrder + 1,
        subcategories: subs,
      );
    } else {
      toSave = widget.category!
          .copyWith(name: name, colorValue: _color, subcategories: subs);
    }

    final res = await repo.saveCategory(toSave);
    if (!mounted) return;
    if (res.isErr) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(AppLocalizations.of(context)!
                .actionFailed(AppLocalizations.of(context)!.save, '${res.error}'))),
      );
      return;
    }
    ref.invalidate(categoriesListProvider);
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final cat = widget.category;
    if (cat == null || _saving) return;
    final catsRes = await ref
        .read(repositoryProvider)
        .getCategories(userId: ref.read(currentUserIdProvider));
    if (!mounted) return;
    final cats = catsRes.isOk ? catsRes.value : const <Category>[];
    final others = cats.where((c) => c.id != cat.id).toList();
    if (others.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.lastCategoryHint)),
      );
      return;
    }
    // Ersatz: „Alltag" falls vorhanden, sonst die erste andere Kategorie.
    final fallback =
        others.firstWhere((c) => c.name == 'Alltag', orElse: () => others.first);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteCatDialog(name: cat.name, fallbackName: fallback.name),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    final res = await ref
        .read(repositoryProvider)
        .deleteCategory(cat.id, reassignToId: fallback.id);
    if (!mounted) return;
    if (res.isErr) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(AppLocalizations.of(context)!
                .actionFailed(AppLocalizations.of(context)!.delete, '${res.error}'))),
      );
      return;
    }
    ref.invalidate(categoriesListProvider);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final color = Color(_color);
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 24),
          children: [
            _BackHeader(label: AppLocalizations.of(context)!.categoriesLabel),
            const SizedBox(height: 8),
            Text(
                _isNew
                    ? AppLocalizations.of(context)!.newCategoryTitle
                    : AppLocalizations.of(context)!.editCategoryTitle,
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600,
                    letterSpacing: -0.3, color: context.colors.text)),
            const SizedBox(height: 20),
            Row(children: [
              Container(
                width: 42, height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  border: Border.all(color: color.withValues(alpha: 0.4)),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Center(
                  child: Container(width: 18, height: 18,
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                  decoration: BoxDecoration(
                    color: context.colors.inset,
                    border: Border.all(color: context.colors.border),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: TextField(
                    controller: _name,
                    cursorColor: context.colors.accent,
                    style: TextStyle(fontSize: 16, color: context.colors.text),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: AppLocalizations.of(context)!.categoryNameHint,
                      hintStyle: TextStyle(color: context.colors.textDim),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 24),
            Text(AppLocalizations.of(context)!.colorFieldLabel,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                    letterSpacing: 0.5, color: context.colors.textDim)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final c in _palette)
                  PressableScale(
                    scale: 0.88,
                    onTap: () => setState(() => _color = c),
                    child: Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: c == _color ? context.colors.text : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: c == _color
                          ? Icon(Icons.check_rounded, size: 20, color: context.colors.onAccent)
                          : null,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            Text(AppLocalizations.of(context)!.subcategoriesFieldLabel,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                    letterSpacing: 0.5, color: context.colors.textDim)),
            const SizedBox(height: 12),
            for (var i = 0; i < _subs.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Row(children: [
                  Text('›', style: TextStyle(fontSize: 15, color: color)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                      decoration: BoxDecoration(
                        color: context.colors.inset,
                        border: Border.all(color: context.colors.border),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: TextField(
                        controller: _subs[i],
                        cursorColor: context.colors.accent,
                        style: TextStyle(fontSize: 15, color: context.colors.text),
                        decoration: InputDecoration(
                          isCollapsed: true,
                          border: InputBorder.none,
                          hintText:
                              AppLocalizations.of(context)!.subcategoryHint,
                          hintStyle: TextStyle(color: context.colors.textDim),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  PressableScale(
                    scale: 0.9,
                    onTap: () => _removeSub(i),
                    child: Container(
                      width: 36, height: 36,
                      decoration: BoxDecoration(
                        color: context.colors.surface,
                        border: Border.all(color: context.colors.border),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.close_rounded, size: 16, color: context.colors.textMut),
                    ),
                  ),
                ]),
              ),
            PressableScale(
              onTap: _addSub,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  border: Border.all(color: context.colors.border3),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.add_rounded, size: 16, color: context.colors.textMut),
                  const SizedBox(width: 7),
                  Text(AppLocalizations.of(context)!.addSubcategory,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: context.colors.textMut)),
                ]),
              ),
            ),
            const SizedBox(height: 28),
            PressableScale(
              enabled: _name.text.trim().isNotEmpty && !_saving,
              onTap: _name.text.trim().isEmpty || _saving ? null : _save,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 15),
                decoration: BoxDecoration(
                  color: _name.text.trim().isEmpty ? context.colors.surface2 : context.colors.text,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Text(
                    _saving
                        ? AppLocalizations.of(context)!.savingLabel
                        : AppLocalizations.of(context)!.save,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600,
                        color: _name.text.trim().isEmpty ? context.colors.textDim : context.colors.bg)),
              ),
            ),
            if (!_isNew) ...[
              const SizedBox(height: 11),
              PressableScale(
                enabled: !_saving,
                onTap: _saving ? null : _delete,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.delete_outline_rounded, size: 17, color: AppColors.coral),
                    const SizedBox(width: 7),
                    Text(AppLocalizations.of(context)!.deleteCategoryLabel,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.coral)),
                  ]),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DeleteCatDialog extends StatelessWidget {
  const _DeleteCatDialog({required this.name, required this.fallbackName});
  final String name;
  final String fallbackName;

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
              width: 48, height: 48,
              decoration: BoxDecoration(color: context.colors.coralSurf, shape: BoxShape.circle),
              child: Icon(Icons.delete_outline_rounded, size: 24, color: AppColors.coral),
            ),
            const SizedBox(height: 14),
            Text(AppLocalizations.of(context)!.deleteCategoryTitle(name),
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: context.colors.text)),
            const SizedBox(height: 6),
            Text(AppLocalizations.of(context)!.deleteCategoryBody(fallbackName),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, height: 1.5, color: context.colors.textMut)),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: PressableScale(
                  onTap: () => Navigator.of(context).pop(false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      border: Border.all(color: context.colors.border3),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Text(AppLocalizations.of(context)!.cancel,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: context.colors.text2)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PressableScale(
                  onTap: () => Navigator.of(context).pop(true),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(color: AppColors.coral, borderRadius: BorderRadius.circular(13)),
                    child: Text(AppLocalizations.of(context)!.delete,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: context.colors.onAccent)),
                  ),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

// ── Generischer Platzhalter-Screen ────────────────────────────────────────────

class _PlaceholderScreen extends StatelessWidget {
  const _PlaceholderScreen({required this.title, required this.body});
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 0),
              child: _BackHeader(label: AppLocalizations.of(context)!.settingsTitle),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 0),
              child: Text(title,
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600,
                      letterSpacing: -0.3, color: context.colors.text)),
            ),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.construction_rounded, size: 36, color: context.colors.border3),
                      const SizedBox(height: 14),
                      Text(body,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 14, height: 1.5, color: context.colors.textMut)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Kleinteile ────────────────────────────────────────────────────────────────

class _BackHeader extends StatelessWidget {
  const _BackHeader({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: () => Navigator.of(context).pop(),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.chevron_left_rounded, size: 22, color: context.colors.textMut),
          Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: context.colors.textMut)),
        ]),
      ),
    );
  }
}

class _DashedButton extends StatelessWidget {
  const _DashedButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border.all(color: context.colors.border3),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_rounded, size: 18, color: context.colors.textMut),
            const SizedBox(width: 8),
            Text(label,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: context.colors.textMut)),
          ],
        ),
      ),
    );
  }
}
