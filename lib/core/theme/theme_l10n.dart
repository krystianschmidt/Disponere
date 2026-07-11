// Lokalisierte Anzeige-Namen/-Beschreibungen der Themes. Die [kThemes]-Liste
// (app_palette.dart) bleibt reine Farb-/ID-Daten; die deutschen name/desc dort
// sind nur noch Fallback für unbekannte IDs. Anzeige läuft über diese Lookups.

import 'package:disponere/l10n/app_localizations.dart';

import 'app_palette.dart';

String themeDisplayName(AppLocalizations l10n, ThemeOption t) => switch (t.id) {
      'dark' => l10n.themeDark,
      'light' => l10n.themeLight,
      'paper' => l10n.themePaper,
      'mood' => l10n.themeMood,
      'calm' => l10n.themeCalm,
      'daynight' => l10n.themeDaynight,
      _ => t.name,
    };

String themeDisplayDesc(AppLocalizations l10n, ThemeOption t) => switch (t.id) {
      'dark' => l10n.themeDarkDesc,
      'light' => l10n.themeLightDesc,
      'paper' => l10n.themePaperDesc,
      'mood' => l10n.themeMoodDesc,
      'calm' => l10n.themeCalmDesc,
      'daynight' => l10n.themeDaynightDesc,
      _ => t.desc,
    };
