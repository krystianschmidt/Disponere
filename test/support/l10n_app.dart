import 'package:disponere/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// MaterialApp mit Lokalisierungs-Delegates für Widget-Tests. Die App-Texte
/// kommen seit dem Mehrsprachigkeits-Umbau aus ARB (gen_l10n) — ohne Delegates
/// würde `AppLocalizations.of(context)!` in jedem Screen werfen.
///
/// Locale fest **de**: Deutsch ist die Quellsprache; die bestehenden
/// `find.text('…')`-Assertions prüfen bewusst die deutschen Texte (deren
/// ARB-Werte exakt den früheren Code-Literalen entsprechen).
Widget l10nApp(Widget home) => MaterialApp(
      locale: const Locale('de'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );
