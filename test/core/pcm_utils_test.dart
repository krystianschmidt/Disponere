// pcm16leToFloat32 konvertiert rohes S16LE-PCM deterministisch in normalisierte
// Float32-Samples [-1, 1] — das Eingabeformat für Whisper. Wird vom vollen
// Stopp-Decode UND von der Live-Vorschau geteilt, daher host-abgesichert.

import 'dart:typed_data';

import 'package:disponere/core/audio/pcm_utils.dart';
import 'package:flutter_test/flutter_test.dart';

// Ein S16LE-Byte-Paar (little-endian) für einen Sample-Wert.
Uint8List _le(List<int> s16values) {
  final b = Uint8List(s16values.length * 2);
  for (var i = 0; i < s16values.length; i++) {
    final v = s16values[i] & 0xffff;
    b[i * 2] = v & 0xff;
    b[i * 2 + 1] = (v >> 8) & 0xff;
  }
  return b;
}

void main() {
  test('leerer Puffer ergibt leere Sample-Liste', () {
    expect(pcm16leToFloat32(Uint8List(0)), isEmpty);
  });

  test('Null-Samples sind 0.0', () {
    final out = pcm16leToFloat32(_le([0, 0, 0]));
    expect(out, hasLength(3));
    expect(out.every((s) => s == 0.0), isTrue);
  });

  test('positiver und negativer Vollausschlag normalisieren nach ±~1', () {
    final out = pcm16leToFloat32(_le([32767, -32768]));
    expect(out[0], closeTo(1.0, 0.0001));
    expect(out[1], closeTo(-1.0, 0.0001));
  });

  test('little-endian wird korrekt gelesen', () {
    // 0x1234 = 4660 → 4660/32768 ≈ 0.1422
    final out = pcm16leToFloat32(Uint8List.fromList([0x34, 0x12]));
    expect(out.single, closeTo(4660 / 32768.0, 0.0001));
  });

  test('ungerades Rest-Byte (halbes Sample) wird verworfen', () {
    // 3 Bytes → 1 vollständiges Sample, das letzte Byte fällt weg.
    final out = pcm16leToFloat32(Uint8List.fromList([0x00, 0x00, 0x7f]));
    expect(out, hasLength(1));
  });
}
