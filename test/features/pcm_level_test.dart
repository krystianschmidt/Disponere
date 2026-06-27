// Beweist, dass die Wellenform auf echtes Audio reagiert: pcmChunkLevel rechnet
// den Pegel deterministisch aus den PCM-Samples (RMS) — laut → hoher Pegel,
// Stille → 0. Damit hängt die Anzeige NICHT mehr am flakigen onAmplitudeChanged.

import 'dart:typed_data';

import 'package:disponere/features/capture/recording_screen.dart';
import 'package:flutter_test/flutter_test.dart';

// Chunk mit konstantem 16-Bit-Sample-Wert (LE), `samples` Samples.
Uint8List _constChunk(int value, int samples) {
  final b = Uint8List(samples * 2);
  final v = value & 0xffff;
  for (var i = 0; i < samples; i++) {
    b[i * 2] = v & 0xff;
    b[i * 2 + 1] = (v >> 8) & 0xff;
  }
  return b;
}

void main() {
  test('Stille ergibt Pegel 0', () {
    expect(pcmChunkLevel(Uint8List(320)), 0); // 160 Samples, alle 0
    expect(pcmChunkLevel(Uint8List(0)), 0); // leerer Chunk crasht nicht
  });

  test('lautes Signal ergibt hohen Pegel', () {
    expect(pcmChunkLevel(_constChunk(20000, 160)), greaterThan(0.9));
  });

  test('Pegel steigt monoton mit der Lautstärke', () {
    final silence = pcmChunkLevel(Uint8List(320));
    final quiet = pcmChunkLevel(_constChunk(300, 160));
    // Mid bewusst niedrig, damit es bei der Verstärkung (×14) nicht schon
    // sättigt und der Monotonie-Vergleich mit „loud" aussagekräftig bleibt.
    final mid = pcmChunkLevel(_constChunk(1000, 160));
    final loud = pcmChunkLevel(_constChunk(20000, 160));
    expect(quiet, greaterThan(silence));
    expect(mid, greaterThan(quiet));
    expect(loud, greaterThan(mid));
    expect(loud, lessThanOrEqualTo(1.0));
  });

  test('negative Samples zählen wie positive (Betrag)', () {
    // -20000 als LE s16.
    final neg = _constChunk(-20000 & 0xffff, 160);
    expect(pcmChunkLevel(neg), greaterThan(0.9));
  });
}
