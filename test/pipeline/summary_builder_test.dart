// Unit-Tests für die Bullet-AUSWAHL in buildSummaryBullets (Pipeline-Kontrakt
// Stufe 4). Fokus: welche Segmente werden zu Stichpunkten? Der FakeCleanupService
// verdichtet deterministisch (Satzzeichen weg, gleiche Anzahl), sodass der Test
// die AUSWAHL prüft, nicht die LLM-Verdichtung.

import 'package:disponere/pipeline/summary_builder.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  final cleanup = FakeCleanupService();

  Future<List<String>> bulletsFor(
    List<String> segments, {
    Map<int, String> cats = const {},
  }) async {
    final res = await buildSummaryBullets(
      cleanup: cleanup,
      segments: segments,
      catByIndex: cats,
      confByIndex: {for (final k in cats.keys) k: 1.0},
    );
    return [for (final b in res) b.text];
  }

  test('triviale Neutral-Sätze (<5 Wörter) füllen NICHT auf', () async {
    // „Das war schön." (3 Wörter) darf kein eigener Stichpunkt werden.
    final bullets = await bulletsFor([
      'Heute war viel los im Büro.', // 6 Wörter, eingeordnet
      'Das war schön.', // 3 Wörter, neutral → NICHT als Bullet
      'Er geht gut.', // 3 Wörter, neutral → NICHT
    ], cats: {0: 'arbeit'});
    expect(bullets, ['Heute war viel los im Büro']);
  });

  test('substanzielle Neutral-Sätze (≥5 Wörter) füllen weiterhin auf', () async {
    final bullets = await bulletsFor([
      'Heute war viel los im Büro.', // eingeordnet
      'Danach bin ich noch lange spazieren gegangen.', // 7 Wörter, neutral → auffüllen
    ], cats: {0: 'arbeit'});
    expect(bullets, hasLength(2));
    expect(bullets, contains('Danach bin ich noch lange spazieren gegangen'));
  });

  test('eingeordnete kurze Segmente bleiben Kandidaten (Kategorie zählt)', () async {
    // „Ich war joggen." (3 Wörter) ABER eingeordnet → bleibt Bullet.
    final bullets = await bulletsFor([
      'Ich war joggen.',
    ], cats: {0: 'gesundheit'});
    expect(bullets, ['Ich war joggen']);
  });
}
