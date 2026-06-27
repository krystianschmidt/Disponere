import 'package:flutter/material.dart';

/// Konstante, theme-UNABHÄNGIGE Marken-/Semantik-Farben.
///
/// Die themebaren Chrome-Tokens (bg, text, surface, border, accent, …) leben
/// jetzt in [AppPalette] und werden über `context.colors` gelesen — sie wechseln
/// mit dem Erscheinungsbild. Hier bleiben nur die Farben, die das Design-Mockup
/// bewusst über alle Themes hinweg konstant hält:
///
/// - `coral` / `offlineGreen`: semantische Signalfarben (Löschen/Fehler,
///   Offline/OK). Im Ruhe-/E-Ink-Modus desättigt der globale Graustufen-Filter
///   sie ohnehin.
/// - `cat*`: Default-/Seed-Farben der Lebensbereiche. Farbe = Bedeutung muss
///   stabil bleiben; die tatsächlich angezeigte Kategorie-Farbe kommt aus dem
///   Datenmodell (`Category.colorValue`, nutzer-editierbar), nicht von hier.
abstract final class AppColors {
  // semantische Signalfarben (theme-übergreifend konstant)
  static const offlineGreen  = Color(0xFF8FB98A);
  static const coral         = Color(0xFFCF6A5C);

  // categories (übereinstimmend mit domain/models/category.dart defaultCategories)
  static const catMentalHealth = Color(0xFFEC9AB8);
  static const catWork         = Color(0xFF6BA3D6);
  static const catFamily       = Color(0xFF7BC47F);
  static const catRelations    = Color(0xFF9B7EC8);
  static const catBody         = Color(0xFF4DBDBD);
  static const catFinance      = Color(0xFFCCBB44);
  static const catMisc         = Color(0xFF888888);
}
