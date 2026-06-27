import 'package:flutter/material.dart';

/// Themebare Farb-Tokens der App als [ThemeExtension].
///
/// Hintergrund: Das Design-Mockup ([Stimme.dc.html]) ist komplett auf
/// CSS-Design-Tokens (`--bg`, `--text3`, …) aufgebaut und tauscht fürs Theming
/// nur den Token-Satz aus (`{{ themeVars }}`). Diese Klasse ist das Flutter-
/// Äquivalent: dieselben Token-Namen als Felder, pro Erscheinungsbild eine
/// Instanz. Zugriff im Widget über `context.colors.bg` (siehe [ColorsX]).
///
/// Die 5 Basis-Paletten (dark/light/paper/mood/calm) sind 1:1 aus dem Mockup-
/// `PALETTES`-Block übernommen. `dark` ist byte-identisch zum früheren
/// `AppColors` (kein Pixel-Versatz zum abgenommenen Dark-Design).
///
/// NICHT hier: `coral`, `offlineGreen` und die Kategorie-Farben — die variiert
/// das Mockup bewusst nicht (Farbe = Bedeutung bleibt stabil); sie bleiben als
/// `const` in [AppColors]. Für den Ruhe-Modus desättigt ein globaler
/// Graustufen-Filter ohnehin die ganze App.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.brightness,
    required this.bg,
    required this.deep,
    required this.inset,
    required this.surface,
    required this.surface2,
    required this.border,
    required this.border2,
    required this.border3,
    required this.text,
    required this.textSoft,
    required this.text2,
    required this.text3,
    required this.textMut,
    required this.textDim2,
    required this.textDim,
    required this.textFaint,
    required this.accent,
    required this.onAccent,
    required this.greenSurf,
    required this.greenBorder,
    required this.coralSurf,
    required this.coralBorder,
  });

  /// Hell/Dunkel-Kennung fürs `ThemeData` (Systemleisten, Text-Selektion …).
  final Brightness brightness;

  // backgrounds
  final Color bg;
  final Color deep;
  final Color inset;
  final Color surface;
  final Color surface2;

  // borders
  final Color border;
  final Color border2;
  final Color border3;

  // text
  final Color text;
  final Color textSoft;
  final Color text2;
  final Color text3;
  final Color textMut;
  final Color textDim2;
  final Color textDim;
  final Color textFaint;

  // accent (aus der Akzent-Auswahl gesetzt)
  final Color accent;
  final Color onAccent;

  // semantische Flächen (variieren pro Palette)
  final Color greenSurf;
  final Color greenBorder;
  final Color coralSurf;
  final Color coralBorder;

  /// Neue Palette mit überschriebenem Akzent (Akzent-Auswahl / Auto-Themes).
  AppPalette withAccent(Color a) => copyWith(accent: a);

  @override
  AppPalette copyWith({
    Brightness? brightness,
    Color? bg,
    Color? deep,
    Color? inset,
    Color? surface,
    Color? surface2,
    Color? border,
    Color? border2,
    Color? border3,
    Color? text,
    Color? textSoft,
    Color? text2,
    Color? text3,
    Color? textMut,
    Color? textDim2,
    Color? textDim,
    Color? textFaint,
    Color? accent,
    Color? onAccent,
    Color? greenSurf,
    Color? greenBorder,
    Color? coralSurf,
    Color? coralBorder,
  }) {
    return AppPalette(
      brightness: brightness ?? this.brightness,
      bg: bg ?? this.bg,
      deep: deep ?? this.deep,
      inset: inset ?? this.inset,
      surface: surface ?? this.surface,
      surface2: surface2 ?? this.surface2,
      border: border ?? this.border,
      border2: border2 ?? this.border2,
      border3: border3 ?? this.border3,
      text: text ?? this.text,
      textSoft: textSoft ?? this.textSoft,
      text2: text2 ?? this.text2,
      text3: text3 ?? this.text3,
      textMut: textMut ?? this.textMut,
      textDim2: textDim2 ?? this.textDim2,
      textDim: textDim ?? this.textDim,
      textFaint: textFaint ?? this.textFaint,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      greenSurf: greenSurf ?? this.greenSurf,
      greenBorder: greenBorder ?? this.greenBorder,
      coralSurf: coralSurf ?? this.coralSurf,
      coralBorder: coralBorder ?? this.coralBorder,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      bg: c(bg, other.bg),
      deep: c(deep, other.deep),
      inset: c(inset, other.inset),
      surface: c(surface, other.surface),
      surface2: c(surface2, other.surface2),
      border: c(border, other.border),
      border2: c(border2, other.border2),
      border3: c(border3, other.border3),
      text: c(text, other.text),
      textSoft: c(textSoft, other.textSoft),
      text2: c(text2, other.text2),
      text3: c(text3, other.text3),
      textMut: c(textMut, other.textMut),
      textDim2: c(textDim2, other.textDim2),
      textDim: c(textDim, other.textDim),
      textFaint: c(textFaint, other.textFaint),
      accent: c(accent, other.accent),
      onAccent: c(onAccent, other.onAccent),
      greenSurf: c(greenSurf, other.greenSurf),
      greenBorder: c(greenBorder, other.greenBorder),
      coralSurf: c(coralSurf, other.coralSurf),
      coralBorder: c(coralBorder, other.coralBorder),
    );
  }

  // ── Basis-Paletten (1:1 aus Stimme.dc.html PALETTES) ───────────────────────
  // Der Akzent ist hier ein Platzhalter (amber) und wird beim Auflösen aus der
  // Akzent-Auswahl bzw. dem Auto-Theme überschrieben.

  static const dark = AppPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF1A1713), deep: Color(0xFF14110D), inset: Color(0xFF201D18),
    surface: Color(0xFF232019), surface2: Color(0xFF2A2620),
    border: Color(0xFF2E2A25), border2: Color(0xFF34302A), border3: Color(0xFF3A352D),
    text: Color(0xFFEFE9E0), textSoft: Color(0xFFE7E1D7), text2: Color(0xFFCFC8BD),
    text3: Color(0xFFB3ACA1), textMut: Color(0xFF9D968B), textDim2: Color(0xFF8F897E),
    textDim: Color(0xFF6E685F), textFaint: Color(0xFF5C574F),
    accent: _amber, onAccent: Color(0xFF1A1713),
    greenSurf: Color(0xFF1F2A20), greenBorder: Color(0xFF2D3A2E),
    coralSurf: Color(0xFF3A201C), coralBorder: Color(0xFF45302C),
  );

  static const light = AppPalette(
    brightness: Brightness.light,
    bg: Color(0xFFEFE9E0), deep: Color(0xFFE0D9CB), inset: Color(0xFFF5F1EA),
    surface: Color(0xFFFFFFFF), surface2: Color(0xFFF4EFE6),
    border: Color(0xFFE2DCCF), border2: Color(0xFFD6CFC0), border3: Color(0xFFCBC3B3),
    text: Color(0xFF2A2620), textSoft: Color(0xFF3A342C), text2: Color(0xFF4A443B),
    text3: Color(0xFF5C574F), textMut: Color(0xFF7A746A), textDim2: Color(0xFF938B7E),
    textDim: Color(0xFF9D968B), textFaint: Color(0xFFB8B1A4),
    accent: _amber, onAccent: Color(0xFF2A2620),
    greenSurf: Color(0xFFE7EFE2), greenBorder: Color(0xFFD2E0CB),
    coralSurf: Color(0xFFF6E1DC), coralBorder: Color(0xFFECCCC5),
  );

  static const paper = AppPalette(
    brightness: Brightness.light,
    bg: Color(0xFFE7DDC7), deep: Color(0xFFD8CBAC), inset: Color(0xFFEFE6D0),
    surface: Color(0xFFF4EAD4), surface2: Color(0xFFECE1C8),
    border: Color(0xFFDCCDAB), border2: Color(0xFFCDBD97), border3: Color(0xFFC0AE85),
    text: Color(0xFF4A3F2C), textSoft: Color(0xFF5A4E38), text2: Color(0xFF6B5D43),
    text3: Color(0xFF7D6E50), textMut: Color(0xFF8F8060), textDim2: Color(0xFF9C8D6B),
    textDim: Color(0xFFA89876), textFaint: Color(0xFFB8A883),
    accent: _amber, onAccent: Color(0xFF4A3F2C),
    greenSurf: Color(0xFFE3E6CD), greenBorder: Color(0xFFCFD6AE),
    coralSurf: Color(0xFFF0DDC6), coralBorder: Color(0xFFDDC7A4),
  );

  static const mood = AppPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF17191C), deep: Color(0xFF101216), inset: Color(0xFF1E2125),
    surface: Color(0xFF1E2125), surface2: Color(0xFF262A30),
    border: Color(0xFF2B2F34), border2: Color(0xFF363B42), border3: Color(0xFF42474F),
    text: Color(0xFFEEF0F2), textSoft: Color(0xFFDFE2E6), text2: Color(0xFFC4C8CD),
    text3: Color(0xFFA8ACB2), textMut: Color(0xFF8F949B), textDim2: Color(0xFF787D84),
    textDim: Color(0xFF646970), textFaint: Color(0xFF52565C),
    accent: _sage, onAccent: Color(0xFF14171A),
    greenSurf: Color(0xFF1A2620), greenBorder: Color(0xFF273A30),
    coralSurf: Color(0xFF2E1E22), coralBorder: Color(0xFF45303A),
  );

  static const calm = AppPalette(
    brightness: Brightness.light,
    bg: Color(0xFFE7E5E0), deep: Color(0xFFD3D0CA), inset: Color(0xFFF0EEEA),
    surface: Color(0xFFF5F4F1), surface2: Color(0xFFEBE9E4),
    border: Color(0xFFD9D7D1), border2: Color(0xFFC9C6BF), border3: Color(0xFFBBB8B1),
    text: Color(0xFF2A2824), textSoft: Color(0xFF3A3833), text2: Color(0xFF4D4B46),
    text3: Color(0xFF5E5C56), textMut: Color(0xFF7A7872), textDim2: Color(0xFF8C8A84),
    textDim: Color(0xFF9A978F), textFaint: Color(0xFFB0ADA6),
    accent: _calmGray, onAccent: Color(0xFF2A2824),
    greenSurf: Color(0xFFE4E2DD), greenBorder: Color(0xFFD3D0CA),
    coralSurf: Color(0xFFE4E2DD), coralBorder: Color(0xFFD3D0CA),
  );

  // Bewusst nur die 4 Leit-Tokens: alle Paletten unterscheiden sich im bg (+ die
  // Akzent-Auswahl im accent), daher genügt das, um einen Theme-Wechsel zu
  // erkennen (Flutter lerpt/rebuildet dann). Ein vollständiger Feldvergleich wäre
  // korrekter, aber unnötig verbose. TODO(phase2): auf equatable/alle Felder, falls
  // je zwei Paletten mit gleichem bg/accent/surface/text existieren.
  @override
  bool operator ==(Object other) =>
      other is AppPalette && other.bg == bg && other.text == text && other.accent == accent && other.surface == surface;

  @override
  int get hashCode => Object.hash(bg, text, accent, surface);
}

// ── Akzentfarben (aus Stimme.dc.html ACCENTS) ────────────────────────────────
const Color _amber = Color(0xFFD4B483);
const Color _sage = Color(0xFF8FB98A);
const Color _calmGray = Color(0xFF9A978F);

/// Eine wählbare Akzentfarbe.
class AccentOption {
  const AccentOption(this.id, this.color);
  final String id;
  final Color color;
}

const List<AccentOption> kAccents = [
  AccentOption('amber', _amber),
  AccentOption('terra', Color(0xFFC87E54)),
  AccentOption('sage', _sage),
  AccentOption('ocean', Color(0xFF6F9BC4)),
  AccentOption('plum', Color(0xFFB39AD4)),
  AccentOption('slate', Color(0xFF8A8F9C)),
];

Color accentColorFor(String id) =>
    kAccents.firstWhere((a) => a.id == id, orElse: () => kAccents.first).color;

// ── Themes (Metadaten + Vorschau-Farben für den Darstellung-Screen) ──────────

/// Ein wählbares Erscheinungsbild. `auto` = App setzt den Akzent selbst
/// (Auswahl gesperrt). Die `preview*`-Werte sind die Mini-Vorschau der Kachel.
class ThemeOption {
  const ThemeOption({
    required this.id,
    required this.name,
    required this.desc,
    this.auto = false,
    required this.pOuter,
    required this.pCard,
    required this.pBorder,
    required this.pTitle,
    required this.bar,
    required this.d1,
    required this.d2,
    required this.d3,
    required this.checkBg,
    required this.checkFg,
  });
  final String id;
  final String name;
  final String desc;
  final bool auto;
  final Color pOuter, pCard, pBorder, pTitle, bar, d1, d2, d3, checkBg, checkFg;
}

const List<ThemeOption> kThemes = [
  ThemeOption(
    id: 'dark', name: 'Dunkel', desc: 'Warmes Dunkel, wie jetzt.',
    pOuter: Color(0xFF1A1713), pCard: Color(0xFF232019), pBorder: Color(0xFF312C25),
    pTitle: Color(0xFF3A342C), bar: Color(0xFF322C25),
    d1: Color(0xFFD4B483), d2: Color(0xFFB39AD4), d3: Color(0xFF7F9BCF),
    checkBg: Color(0xFFEFE9E0), checkFg: Color(0xFF1A1713),
  ),
  ThemeOption(
    id: 'light', name: 'Hell', desc: 'Heller, klarer Tagmodus.',
    pOuter: Color(0xFFEFE9E0), pCard: Color(0xFFFFFFFF), pBorder: Color(0xFFE4DED2),
    pTitle: Color(0xFFD6D0C4), bar: Color(0xFFE6E0D4),
    d1: Color(0xFFBB8A3E), d2: Color(0xFF9B7FC0), d3: Color(0xFF5F86B8),
    checkBg: Color(0xFF2A2620), checkFg: Color(0xFFFFFFFF),
  ),
  ThemeOption(
    id: 'paper', name: 'Papier', desc: 'Tinte auf cremefarbenem Papier.',
    pOuter: Color(0xFFE7DDC7), pCard: Color(0xFFF4EAD4), pBorder: Color(0xFFDCCDAB),
    pTitle: Color(0xFFCDBD97), bar: Color(0xFFDCCCA6),
    d1: Color(0xFFD8A93F), d2: Color(0xFFC5896A), d3: Color(0xFF94AD84),
    checkBg: Color(0xFF4A3F2C), checkFg: Color(0xFFF4EAD4),
  ),
  ThemeOption(
    id: 'mood', name: 'Stimmungsfarbe', desc: 'Akzent passt sich deiner Stimmung an.', auto: true,
    pOuter: Color(0xFF17191C), pCard: Color(0xFF1E2125), pBorder: Color(0xFF2B2F34),
    pTitle: Color(0xFF3A342C), bar: Color(0xFF2C3036),
    d1: Color(0xFF8FB98A), d2: Color(0xFFD4B483), d3: Color(0xFFC98F9A),
    checkBg: Color(0xFFEFE9E0), checkFg: Color(0xFF17191C),
  ),
  ThemeOption(
    id: 'calm', name: 'Ruhe', desc: 'Reduziert, ganz ohne Farben (E-Ink).', auto: true,
    pOuter: Color(0xFFE7E5E0), pCard: Color(0xFFF5F4F1), pBorder: Color(0xFFD9D7D1),
    pTitle: Color(0xFFC4C1BA), bar: Color(0xFFD3D0CA),
    d1: Color(0xFF9A978F), d2: Color(0xFF9A978F), d3: Color(0xFF9A978F),
    checkBg: Color(0xFF2A2824), checkFg: Color(0xFFFFFFFF),
  ),
  ThemeOption(
    id: 'daynight', name: 'Tagesverlauf', desc: 'Folgt der Uhr — hell bei Tag, dunkel bei Nacht.', auto: true,
    pOuter: Color(0xFFF1E8D6), pCard: Color(0x33807662), pBorder: Color(0xFFDCD2BE),
    pTitle: Color(0xFFB4A890), bar: Color(0xFF968C78),
    d1: Color(0xFFD4B483), d2: Color(0xFFB39AD4), d3: Color(0xFF7F9BCF),
    checkBg: Color(0xFFEFE9E0), checkFg: Color(0xFF26211A),
  ),
];

/// Das aufgelöste Erscheinungsbild: fertige Palette + ob Graustufe + ob der
/// Akzent gesperrt ist (Auto-Themes).
class ResolvedTheme {
  const ResolvedTheme({required this.palette, required this.grayscale, required this.accentLocked});
  final AppPalette palette;
  final bool grayscale;
  final bool accentLocked;
}

/// Portierung von `resolveTheme` (Stimme.dc.html): wählt Basis-Palette + Akzent
/// je nach Erscheinungsbild. Auto-Themes (Tagesverlauf/Stimmung/Ruhe) setzen den
/// Akzent selbst und sperren die Auswahl; Ruhe desättigt zusätzlich global.
ResolvedTheme resolvePalette(String themeId, String accentId, DateTime now) {
  var baseId = themeId;
  Color? forcedAccent;
  var grayscale = false;
  var locked = false;

  switch (themeId) {
    case 'daynight':
      final day = now.hour >= 7 && now.hour < 19;
      baseId = day ? 'light' : 'dark';
      forcedAccent = day ? _amber : const Color(0xFF7F9BCF);
      locked = true;
    case 'mood':
      baseId = 'mood';
      // TODO(phase2): echte Stimmungserkennung fehlt der App → fester Akzent
      //   (im Mockup ebenfalls fix). Bis dahin ist „Stimmungsfarbe" ein dunkles
      //   Theme mit Sage-Akzent, nicht wirklich stimmungsabhängig.
      forcedAccent = _sage;
      locked = true;
    case 'calm':
      baseId = 'calm';
      forcedAccent = _calmGray;
      grayscale = true;
      locked = true;
  }

  final base = _baseById(baseId);
  final accent = forcedAccent ?? accentColorFor(accentId);
  return ResolvedTheme(palette: base.withAccent(accent), grayscale: grayscale, accentLocked: locked);
}

AppPalette _baseById(String id) => switch (id) {
      'light' => AppPalette.light,
      'paper' => AppPalette.paper,
      'mood' => AppPalette.mood,
      'calm' => AppPalette.calm,
      _ => AppPalette.dark,
    };

/// Zugriff auf die aktive Palette im Widget-Baum. Fällt auf [AppPalette.dark]
/// zurück, wenn keine Extension registriert ist (z.B. in Widget-Tests, die ein
/// nacktes `MaterialApp` pumpen) — so bleiben bestehende Tests grün.
extension ColorsX on BuildContext {
  AppPalette get colors =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.dark;
}
