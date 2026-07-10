// SilenceTracker erkennt Sprechpausen aus dem RMS-Pegel je Chunk — das
// Segmentierungs-Signal für die Live-Vorschau (an Pausen committen, nie mitten
// im Wort). Host-abgesichert.

import 'package:disponere/core/audio/silence_tracker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SilenceTracker tracker() =>
      SilenceTracker(levelThreshold: 0.08, pauseMs: 500);

  test('frisch: keine Sprache, keine Pause', () {
    final t = tracker();
    expect(t.hadSpeech, isFalse);
    expect(t.atPause, isFalse);
  });

  test('reine Stille von Anfang an ergibt NIE atPause', () {
    final t = tracker();
    for (var i = 0; i < 10; i++) {
      t.add(0.01, 200); // 2 s Stille
    }
    expect(t.hadSpeech, isFalse);
    expect(t.atPause, isFalse); // ohne vorherige Sprache kein Commit
  });

  test('Sprache setzt hadSpeech und hält atPause zurück', () {
    final t = tracker();
    t.add(0.5, 200); // Sprache
    expect(t.hadSpeech, isTrue);
    expect(t.atPause, isFalse);
  });

  test('nach Sprache genug Stille → atPause', () {
    final t = tracker();
    t.add(0.5, 200); // Sprache
    t.add(0.02, 200); // 200 ms Stille (< 500)
    expect(t.atPause, isFalse);
    t.add(0.02, 200); // insgesamt 400 ms
    expect(t.atPause, isFalse);
    t.add(0.02, 200); // insgesamt 600 ms ≥ 500
    expect(t.atPause, isTrue);
  });

  test('Sprache mittendrin setzt den Stille-Zähler zurück', () {
    final t = tracker();
    t.add(0.5, 200); // Sprache
    t.add(0.02, 400); // fast an der Grenze
    t.add(0.5, 200); // wieder Sprache → Reset des Stille-Zählers
    expect(t.atPause, isFalse);
    t.add(0.02, 400); // erneut Stille, aber erst 400 ms
    expect(t.atPause, isFalse);
  });

  test('reset() setzt alles zurück', () {
    final t = tracker();
    t.add(0.5, 200);
    t.add(0.02, 600);
    expect(t.atPause, isTrue);
    t.reset();
    expect(t.hadSpeech, isFalse);
    expect(t.atPause, isFalse);
  });

  test('Pegel genau auf der Schwelle zählt als Sprache', () {
    final t = tracker();
    t.add(0.08, 200); // == levelThreshold → Sprache
    expect(t.hadSpeech, isTrue);
  });
}
