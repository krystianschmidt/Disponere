import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/di/active_job_provider.dart';
import 'core/lang/language_controller.dart';
import 'core/theme/app_palette.dart';
import 'core/theme/theme_controller.dart';
import 'features/bootstrap/bootstrap_screen.dart';
import 'l10n/app_localizations.dart';

// Lokal gebündelte Schrift (siehe pubspec.yaml) — bewusst KEIN google_fonts,
// das die Schrift zur Laufzeit von fonts.gstatic.com nachladen würde. Das
// verstößt gegen die On-Device-/Offline-Regel und crasht offline.
const _fontFamily = 'HankenGrotesk';

// Graustufen (Luminanz-gewichtet) für den Ruhe-/E-Ink-Modus — global über die
// ganze App gelegt (entspricht `filter:grayscale(1)` im Mockup).
const ColorFilter _grayscale = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0, //
]);

class DisponereApp extends ConsumerStatefulWidget {
  const DisponereApp({super.key});

  @override
  ConsumerState<DisponereApp> createState() => _DisponereAppState();
}

class _DisponereAppState extends ConsumerState<DisponereApp>
    with WidgetsBindingObserver {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    // App-Lebenszyklus beobachten: verlässt der Nutzer die App, während Notizen
    // verarbeitet werden, muss ein Foreground-Service anspringen (sonst friert
    // Android den Prozess ein und die Verarbeitung pausiert). Im Vordergrund
    // braucht es ihn nicht — und vor allem keine Benachrichtigung.
    WidgetsBinding.instance.addObserver(this);
    // Auto-Theme „Tagesverlauf" hängt an der Uhrzeit → periodisch neu auflösen,
    // damit der Wechsel Tag/Nacht ohne Neustart greift.
    // TODO(phase3): exakt auf die 7-/19-Uhr-Grenze legen statt fixem Intervall.
    _clock = Timer.periodic(const Duration(minutes: 10), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // `resumed` = sichtbar/bedienbar. Alles andere (inactive/hidden/paused/
    // detached) behandeln wir als „nicht im Vordergrund" — der Service wird
    // beim Verlassen gestartet, solange die App noch starten DARF (Android
    // verbietet das Starten aus dem echten Hintergrund heraus).
    ref
        .read(activeJobProvider.notifier)
        .setAppForeground(state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(themeSettingsProvider);
    final resolved = resolvePalette(settings.themeId, settings.accentId, DateTime.now());
    final language = ref.watch(languageProvider);

    return MaterialApp(
      onGenerateTitle: (ctx) => AppLocalizations.of(ctx)!.appTitle,
      debugShowCheckedModeBanner: false,
      // Sprachwechsel greift sofort (ohne Neustart): locale steuert ARB-Texte,
      // Material-Widgets und intl-Datumsformate app-weit.
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: _buildTheme(resolved.palette),
      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        return resolved.grayscale
            ? ColorFiltered(colorFilter: _grayscale, child: child)
            : child;
      },
      home: const BootstrapScreen(),
    );
  }

  ThemeData _buildTheme(AppPalette p) {
    final isDark = p.brightness == Brightness.dark;
    final base = (isDark ? ThemeData.dark() : ThemeData.light())
        .textTheme
        .apply(fontFamily: _fontFamily, bodyColor: p.text, displayColor: p.text);

    return ThemeData(
      brightness: p.brightness,
      scaffoldBackgroundColor: p.bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: p.accent,
        brightness: p.brightness,
      ).copyWith(
        primary: p.accent,
        surface: p.surface,
        onSurface: p.text,
        onPrimary: p.onAccent,
      ),
      textTheme: base,
      appBarTheme: AppBarTheme(
        backgroundColor: p.bg,
        foregroundColor: p.text,
        elevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: _fontFamily,
          color: p.text,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      useMaterial3: true,
      // Die aktive Palette als ThemeExtension — greifbar via context.colors.
      extensions: [p],
    );
  }
}
