import 'dart:typed_data';

/// Konvertiert rohes PCM (S16LE, little-endian signed 16-bit) in normalisierte
/// `Float32`-Samples im Bereich [-1, 1] — das Eingabeformat, das Whisper
/// (sherpa_onnx `acceptWaveform`) erwartet.
///
/// Rein & deterministisch → host-testbar. Wird sowohl vom vollständigen
/// Stopp-Decode als auch von der Live-Vorschau genutzt (ein Format, eine
/// Konvertierung). Erwartet KEINEN WAV-Header — nur die reinen Sample-Bytes.
/// Ein ungerades Rest-Byte am Ende (halbes Sample) wird verworfen.
Float32List pcm16leToFloat32(Uint8List pcm) {
  final total = pcm.length ~/ 2; // 2 Byte pro Sample
  final samples = Float32List(total);
  for (var i = 0; i < total; i++) {
    final s16 = (pcm[i * 2 + 1] << 8) | pcm[i * 2]; // little-endian s16
    samples[i] = (s16 > 32767 ? s16 - 65536 : s16) / 32768.0;
  }
  return samples;
}
