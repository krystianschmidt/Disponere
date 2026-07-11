import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/theme/app_palette.dart';
import 'package:disponere/core/diagnostics.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/date_text.dart';
import '../../core/theme/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../capture/recording_screen.dart';
import '../capture/typing_screen.dart';
import '../journal/journal_screen.dart';
import '../spikes/spikes_shell.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseScale;
  late final Animation<double> _pulseOpacity;
  bool _fanOpen = false;
  // „Auf Kategorie beschränken": nur diese Kategorie wird bei der nächsten
  // Aufnahme berücksichtigt (null = alle Kategorien).
  Category? _restrict;
  // Optionale Unterkategorie der Beschränkung (nur mit gesetzter Kategorie).
  String? _restrictSub;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat();

    _pulseScale = Tween<double>(begin: 1.0, end: 2.1).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeOut),
    );
    _pulseOpacity = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 0.5, end: 0.0), weight: 70),
      TweenSequenceItem(tween: ConstantTween(0.0), weight: 30),
    ]).animate(_pulseCtrl);
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  String get _greeting {
    final l10n = AppLocalizations.of(context)!;
    final h = DateTime.now().hour;
    if (h < 11) return l10n.greetingMorning;
    if (h < 18) return l10n.greetingDay;
    return l10n.greetingEvening;
  }

  String get _today {
    final now = DateTime.now();
    final locale = Localizations.localeOf(context).languageCode;
    return '${weekdayLong(now, locale)}, ${dayMonthLong(now, locale)}';
  }

  void _startRecording() {
    if (_fanOpen) { setState(() => _fanOpen = false); return; }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
          builder: (_) =>
              RecordingScreen(restrictCategory: _restrict, restrictSubcategory: _restrictSub)),
    );
  }

  Future<void> _openRestrictPicker(List<Category> cats) async {
    final choice = await showModalBottomSheet<_RestrictChoice>(
      context: context,
      backgroundColor: context.colors.inset,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _RestrictPickerSheet(categories: cats, selectedId: _restrict?.id),
    );
    if (choice == null) return; // Sheet weggewischt → unverändert
    setState(() {
      _restrict = choice.category;
      _restrictSub = choice.subcategory;
    });
  }

  void _startTyping() {
    setState(() => _fanOpen = false);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
          builder: (_) =>
              TypingScreen(restrictCategory: _restrict, restrictSubcategory: _restrictSub)),
    );
  }

  // Dokument-Scan (OCR) ist Phase 2 — vorerst Platzhalter, damit der Fan schon
  // wie im Design zwei Aktionen zeigt.
  // TODO(phase2): OCR-Dokumentscan umsetzen (Kamera + on-device Texterkennung,
  //   Mockup: Scannen-Screen mit Sucher/Auslöser).
  void _startScan() {
    setState(() => _fanOpen = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.scanComingSoon)),
    );
  }

  // Versteckter Dev-Zugang zu den Phase-0-Spikes (Long-Press aufs Offline-Badge)
  // — nur bei aktiven Diagnose-Logs (kVerboseLog), damit ein Produktions-Build
  // (--dart-define=DISPONERE_VERBOSE=false) keinen Zugriff auf die Spike-Screens
  // hat. Die Spike-Implementierungen bleiben als verifizierte Referenz im Code
  // (sherpa/e5-Kommentare verweisen darauf).
  // TODO(phase3): Spikes vor dem Store-Release komplett entfernen (lib/features/spikes/).
  void _openSpikes() {
    if (!kVerboseLog) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SpikesShell()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: GestureDetector(
          onTap: _fanOpen ? () => setState(() => _fanOpen = false) : null,
          behavior: HitTestBehavior.translucent,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Header(greeting: _greeting, today: _today, onBadgeLongPress: _openSpikes),
                Expanded(child: _MicArea(
                  pulseScale: _pulseScale,
                  pulseOpacity: _pulseOpacity,
                  fanOpen: _fanOpen,
                  onMicDown: () {
                    if (!_fanOpen) _startRecording();
                  },
                  onLongPress: () => setState(() => _fanOpen = true),
                  onTyping: _startTyping,
                  onScan: _startScan,
                  onFanClose: () => setState(() => _fanOpen = false),
                )),
                Consumer(builder: (context, ref, _) {
                  final cats = ref.watch(categoriesListProvider).valueOrNull ??
                      const <Category>[];
                  return _RestrictBar(
                    selected: _restrict,
                    subcategory: _restrictSub,
                    onOpen: cats.isEmpty ? null : () => _openRestrictPicker(cats),
                    onClear: () => setState(() {
                      _restrict = null;
                      _restrictSub = null;
                    }),
                  );
                }),
                const SizedBox(height: 20),
                _RecentEntries(),
                const SizedBox(height: 10),
                const _BuildBadge(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kleine Build-Kennung am unteren Rand der Startseite — damit man sofort sieht,
/// ob die neue Version wirklich auf dem Gerät ist. Zeigt [kBuildLabel]
/// (Tag-Nummer + injizierter Build-Zeitstempel). Der Zeitstempel ist in die
/// Binärdatei einkompiliert (siehe [kBuildTime]): erscheint hier ein alter Wert,
/// ist der Build alt — eine reine UI-Änderung kann ihn nicht vortäuschen.
class _BuildBadge extends StatelessWidget {
  const _BuildBadge();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        'Build $kBuildLabel',
        style: TextStyle(
            fontSize: 10.5, color: context.colors.textFaint, letterSpacing: 0.2),
      ),
    );
  }
}

// ---- Sub-widgets ----

class _Header extends StatelessWidget {
  const _Header({required this.greeting, required this.today, required this.onBadgeLongPress});
  final String greeting;
  final String today;
  final VoidCallback onBadgeLongPress;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(greeting,
                    style: TextStyle(
                        fontSize: 26, fontWeight: FontWeight.w600,
                        letterSpacing: -0.3, color: context.colors.text)),
                const SizedBox(height: 3),
                Text(today,
                    style: TextStyle(fontSize: 14, color: context.colors.textMut)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _OfflineBadge(onLongPress: onBadgeLongPress),
        ],
      ),
    );
  }
}

class _OfflineBadge extends StatelessWidget {
  const _OfflineBadge({required this.onLongPress});
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: onLongPress,
      child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border.all(color: context.colors.border2),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7, height: 7,
            decoration: BoxDecoration(
              color: AppColors.offlineGreen,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(AppLocalizations.of(context)!.localOfflineBadge,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600,
                  color: context.colors.textMut, letterSpacing: 0.2)),
        ],
      ),
      ),
    );
  }
}

class _MicArea extends StatelessWidget {
  const _MicArea({
    required this.pulseScale,
    required this.pulseOpacity,
    required this.fanOpen,
    required this.onMicDown,
    required this.onLongPress,
    required this.onTyping,
    required this.onScan,
    required this.onFanClose,
  });

  final Animation<double> pulseScale;
  final Animation<double> pulseOpacity;
  final bool fanOpen;
  final VoidCallback onMicDown;
  final VoidCallback onLongPress;
  final VoidCallback onTyping;
  final VoidCallback onScan;
  final VoidCallback onFanClose;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
        // Breiter/höher als die Mic-Taste, damit die aufgeklappten Satelliten
        // (Tippen · Scannen) INNERHALB der Box liegen — sonst kämen sie zwar
        // ins Bild, würden aber keine Taps empfangen (Hit-Test endet an der Box).
        SizedBox(
          width: 264, height: 210,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none, // nur fürs Malen des Puls-Rings
            children: [
              // pulse ring
              AnimatedBuilder(
                animation: pulseScale,
                builder: (context, _) => Transform.scale(
                  scale: pulseScale.value,
                  child: Opacity(
                    opacity: pulseOpacity.value,
                    child: Container(
                      width: 118, height: 118,
                      decoration: BoxDecoration(
                        color: context.colors.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
              // mic button
              GestureDetector(
                onTap: onMicDown,
                onLongPress: onLongPress,
                child: Container(
                  width: 128, height: 128,
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: context.colors.border3, width: 1.5),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x99000000),
                        blurRadius: 30, offset: Offset(0, 8)),
                    ],
                  ),
                  child: Icon(Icons.mic_rounded,
                      size: 42, color: context.colors.text),
                ),
              ),
              // fan satellites: Tippen (links) · Scannen (rechts), wie im Design
              // — flankierend über der Mic, innerhalb der Box (voll tappbar).
              if (fanOpen) ...[
                Positioned(
                  top: 2, left: 4,
                  child: _FanSatellite(
                    icon: Icons.keyboard_rounded,
                    label: AppLocalizations.of(context)!.typeAction,
                    onTap: onTyping,
                  ),
                ),
                Positioned(
                  top: 2, right: 4,
                  child: _FanSatellite(
                    icon: Icons.document_scanner_outlined,
                    label: AppLocalizations.of(context)!.scanAction,
                    onTap: onScan,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(AppLocalizations.of(context)!.tapToRecord,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500,
                color: context.colors.textMut)),
        const SizedBox(height: 2),
        Text(AppLocalizations.of(context)!.holdForTypeScan,
            style: TextStyle(fontSize: 12.5, color: context.colors.textDim)),
      ],
    ),
    );
  }
}

class _FanSatellite extends StatelessWidget {
  const _FanSatellite({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 62, height: 62,
            decoration: BoxDecoration(
              color: context.colors.inset,
              shape: BoxShape.circle,
              border: Border.all(color: context.colors.border2),
              boxShadow: const [BoxShadow(color: Color(0xBF000000), blurRadius: 26, offset: Offset(0,10))],
            ),
            child: Icon(icon, size: 25, color: context.colors.text2),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: context.colors.textMut)),
      ],
    );
  }
}

/// Rückgabe des Beschränkungs-Pickers. Wrapper, um „keine Einschränkung gewählt"
/// (`category == null`) von „Sheet weggewischt" (Ergebnis `null`) zu unterscheiden.
class _RestrictChoice {
  const _RestrictChoice(this.category, {this.subcategory});
  final Category? category;
  final String? subcategory; // optionale Unterkategorie (nur mit Kategorie)
}

/// Design-Mockup: restrictInactive (Umriss-Pill) ↔ restrictActive (farbige
/// „Nur X"-Pill mit ×). Tippen öffnet den Picker; × hebt die Beschränkung auf.
class _RestrictBar extends StatelessWidget {
  const _RestrictBar({
    required this.selected,
    required this.onOpen,
    required this.onClear,
    this.subcategory,
  });
  final Category? selected;
  final String? subcategory;
  final VoidCallback? onOpen;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final c = selected;
    if (c == null) {
      return Center(
        child: GestureDetector(
          onTap: onOpen,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              border: Border.all(color: context.colors.border),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.filter_list_rounded, size: 15, color: context.colors.textMut),
                const SizedBox(width: 7),
                Text(AppLocalizations.of(context)!.restrictToCategory,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                        color: context.colors.textMut)),
              ],
            ),
          ),
        ),
      );
    }
    final color = Color(c.colorValue);
    return Center(
      child: GestureDetector(
        onTap: onOpen,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            border: Border.all(color: color.withValues(alpha: 0.35)),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Text(
                  subcategory == null
                      ? AppLocalizations.of(context)!.onlyCategory(c.name)
                      : AppLocalizations.of(context)!
                          .onlyCategory('${c.name} › $subcategory'),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
              const SizedBox(width: 4),
              GestureDetector(
                onTap: onClear,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(Icons.close_rounded, size: 15, color: context.colors.textMut),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom-Sheet zum Wählen der Beschränkung — farbige Kategorie-Pills + „ohne
/// Einschränkung" (Design-Mockup: restrict picker).
class _RestrictPickerSheet extends StatefulWidget {
  const _RestrictPickerSheet({required this.categories, required this.selectedId});
  final List<Category> categories;
  final String? selectedId;

  @override
  State<_RestrictPickerSheet> createState() => _RestrictPickerSheetState();
}

class _RestrictPickerSheetState extends State<_RestrictPickerSheet> {
  // Nicht-null → Schritt 2 (Unterkategorie der gewählten Kategorie).
  Category? _subStep;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 26),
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
            if (_subStep == null) ..._catStep(context) else ..._subStepView(context, _subStep!),
          ],
        ),
      ),
    );
  }

  // Schritt 1: Kategorie wählen (Chevron = hat Unterkategorien → Schritt 2).
  List<Widget> _catStep(BuildContext context) {
    final c = context.colors;
    return [
      Text(AppLocalizations.of(context)!.restrictRecordingTitle,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: c.text)),
      const SizedBox(height: 3),
      Text(AppLocalizations.of(context)!.restrictRecordingHint,
          style: TextStyle(fontSize: 14, color: c.textMut)),
      const SizedBox(height: 16),
      Wrap(
        spacing: 9,
        runSpacing: 9,
        children: [
          for (final cat in widget.categories)
            _RestrictOption(
              category: cat,
              selected: cat.id == widget.selectedId,
              hasSubs: cat.subcategories.isNotEmpty,
              onTap: () {
                if (cat.subcategories.isNotEmpty) {
                  setState(() => _subStep = cat);
                } else {
                  Navigator.of(context).pop(_RestrictChoice(cat));
                }
              },
            ),
        ],
      ),
      const SizedBox(height: 18),
      GestureDetector(
        onTap: () => Navigator.of(context).pop(const _RestrictChoice(null)),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Text(AppLocalizations.of(context)!.noRestriction,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: c.text2)),
        ),
      ),
    ];
  }

  // Schritt 2: optionale Unterkategorie der gewählten Kategorie.
  List<Widget> _subStepView(BuildContext context, Category cat) {
    final c = context.colors;
    final color = Color(cat.colorValue);
    return [
      GestureDetector(
        onTap: () => setState(() => _subStep = null),
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.chevron_left_rounded, size: 20, color: c.textMut),
            Text(AppLocalizations.of(context)!.categoriesLabel,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.textMut)),
          ]),
        ),
      ),
      Text(AppLocalizations.of(context)!.subcategoryOf(cat.name),
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: c.text)),
      const SizedBox(height: 4),
      Text(AppLocalizations.of(context)!.subcategoryOptionalHint,
          style: TextStyle(fontSize: 13, color: c.textMut)),
      const SizedBox(height: 16),
      Wrap(
        spacing: 9,
        runSpacing: 9,
        children: [
          for (final s in cat.subcategories)
            GestureDetector(
              onTap: () => Navigator.of(context).pop(_RestrictChoice(cat, subcategory: s)),
              child: Container(
                padding: const EdgeInsets.fromLTRB(15, 9, 15, 9),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  border: Border.all(color: color.withValues(alpha: 0.35)),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('›', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: color)),
                  const SizedBox(width: 6),
                  Text(s, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: color)),
                ]),
              ),
            ),
        ],
      ),
      const SizedBox(height: 18),
      GestureDetector(
        onTap: () => Navigator.of(context).pop(_RestrictChoice(cat)),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Text(AppLocalizations.of(context)!.wholeCategory,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: c.text2)),
        ),
      ),
    ];
  }
}

class _RestrictOption extends StatelessWidget {
  const _RestrictOption({
    required this.category,
    required this.selected,
    required this.onTap,
    this.hasSubs = false,
  });
  final Category category;
  final bool selected;
  final bool hasSubs;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.colorValue);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(15, 9, 15, 9),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          border: Border.all(color: color.withValues(alpha: selected ? 0.7 : 0.35)),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Text(category.name,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: color)),
            if (selected) ...[
              const SizedBox(width: 6),
              Icon(Icons.check_rounded, size: 15, color: color),
            ] else if (hasSubs) ...[
              const SizedBox(width: 5),
              Icon(Icons.chevron_right_rounded, size: 16, color: color.withValues(alpha: 0.7)),
            ],
          ],
        ),
      ),
    );
  }
}

class _RecentEntries extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entriesAsync = ref.watch(journalEntriesProvider);
    final cats = ref.watch(categoriesListProvider).valueOrNull ?? <Category>[];
    final catMap = {for (final c in cats) c.id: c};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(AppLocalizations.of(context)!.recentLabel,
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w600,
                color: context.colors.textDim, letterSpacing: 0.5)),
        const SizedBox(height: 11),
        entriesAsync.when(
          loading: () => const _EmptyRecentCard(),
          error: (e, st) => const _EmptyRecentCard(),
          data: (entries) {
            if (entries.isEmpty) return const _EmptyRecentCard();
            // Design „ZULETZT": nur der jüngste Eintrag.
            // Home „Zuletzt": bereinigter Text statt Stichpunkte (wie im Design).
            return JournalEntryCard(entry: entries.first, catMap: catMap, showBullets: false);
          },
        ),
      ],
    );
  }
}

class _EmptyRecentCard extends StatelessWidget {
  const _EmptyRecentCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border.all(color: context.colors.border),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        AppLocalizations.of(context)!.emptyRecentHint,
        style: TextStyle(fontSize: 15, height: 1.5, color: context.colors.text2),
      ),
    );
  }
}
