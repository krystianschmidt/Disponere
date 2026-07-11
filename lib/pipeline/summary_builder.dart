// Zusammenfassung (Pipeline-Kontrakt Stufe 4) als geteilter Baustein: die
// Pipeline nutzt ihn nach der Klassifikation, der Bearbeiten-Modus für
// „Zusammenfassung neu generieren" nach Text-/Kategorie-Änderungen. Beide
// Pfade verdichten IDENTISCH — Kandidaten sind die inhaltlichen Segmente,
// eingeordnete bevorzugt (sie tragen Kategorie/Farbe pro Bullet), nicht
// eingeordnete füllen auf. Verdichtung per LLM (cleanup.summarize) mit
// Deutsch-/Anzahl-/Echo-Guard; bei Fehler wörtliche Sätze (faithful) —
// die Funktion liefert daher IMMER ein Ergebnis, nie einen Fehler.

import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/services/cleanup_service.dart';

/// Baut die Stichpunkt-Zusammenfassung aus den [segments] des bereinigten
/// Texts. [catByIndex]/[confByIndex] tragen Kategorie und Confidence der
/// eingeordneten Segmente (Schlüssel = Segment-Index). [language] = Sprache
/// der Aufnahme (recording.language) — steuert den Summary-Prompt + Guards.
Future<List<SummaryBullet>> buildSummaryBullets({
  required CleanupService cleanup,
  required List<String> segments,
  required Map<int, String> catByIndex,
  required Map<int, double> confByIndex,
  int maxBullets = 5,
  String language = 'de',
}) async {
  int words(int i) => segments[i].trim().split(RegExp(r'\s+')).length;
  // Fragmente (sehr kurze Segmente) meiden — sie wirken zusammenhanglos.
  final meatyIdx = [
    for (var i = 0; i < segments.length; i++)
      if (words(i) >= 3) i,
  ];
  final poolIdx = meatyIdx.isNotEmpty
      ? meatyIdx
      : [for (var i = 0; i < segments.length; i++) i];
  final classifiedIdx = poolIdx.where(catByIndex.containsKey).toList()
    ..sort((a, b) => (confByIndex[b] ?? 0).compareTo(confByIndex[a] ?? 0));
  final chosen = classifiedIdx.take(maxBullets).toList();
  // Nicht eingeordnete Segmente füllen NUR auf, wenn sie substanziell sind
  // (≥ 5 Wörter). Triviale Neutral-Sätze wie „Das war schön." / „Das war
  // nervig." / „Er geht gut." gehören nicht als eigener Stichpunkt in die
  // Zusammenfassung (Geräte-Feedback 2026-07-07). Eingeordnete Segmente tragen
  // Kategorie/Farbe und bleiben immer Kandidaten, egal wie kurz.
  for (final i in poolIdx) {
    if (chosen.length >= maxBullets) break;
    if (!catByIndex.containsKey(i) && words(i) >= 5) chosen.add(i);
  }
  chosen.sort();

  final sumRes = await cleanup
      .summarize([for (final i in chosen) segments[i]], language: language);
  final texts = (sumRes.isOk && sumRes.value.length == chosen.length)
      ? sumRes.value
      : [for (final i in chosen) segments[i]];
  return [
    for (var j = 0; j < chosen.length; j++)
      SummaryBullet(text: texts[j], categoryId: catByIndex[chosen[j]]),
  ];
}
