/// Erkennt Sprechpausen aus dem RMS-Pegel je Audio-Chunk — das
/// Voice-Activity-Signal für die Live-Vorschau-Segmentierung.
///
/// Warum: Whisper ist auf **vollständige Äußerungen** trainiert. Schneidet man
/// Audio mitten im Wort (willkürliche Zeitfenster), gehen Wörter verloren und die
/// Erkennung wird schlecht. Deshalb committen wir die Vorschau nur an
/// **natürlichen Grenzen (Sprechpausen)** — dann endet jede Phrase an einer
/// Wortgrenze. (Etablierter VAD-Ansatz, s. Faster-Whisper/whisper_streaming.)
///
/// Rein & deterministisch (kein Audio, kein Modell) → host-testbar. Der Pegel
/// kommt aus dem schon vorhandenen `pcmChunkLevel` (RMS, 0..1; Sprache ~0,3–1,0,
/// Ruhe ~0,01).
class SilenceTracker {
  SilenceTracker({this.levelThreshold = 0.10, this.pauseMs = 300});

  /// Pegel darunter gilt als Stille.
  final double levelThreshold;

  /// So lange zusammenhängende Stille (nach Sprache) = natürliche Schnittgrenze.
  final int pauseMs;

  int _silenceMs = 0;
  bool _hadSpeech = false;

  /// Ob seit dem letzten [reset] überhaupt Sprache kam. Guard gegen
  /// Whisper-Halluzination auf reiner Stille.
  bool get hadSpeech => _hadSpeech;

  /// Füttert einen Chunk-Pegel (0..1) + dessen Dauer in ms.
  void add(double level, int ms) {
    if (level >= levelThreshold) {
      _hadSpeech = true;
      _silenceMs = 0;
    } else {
      _silenceMs += ms;
    }
  }

  /// True, sobald nach Sprache genug Stille kam → die aktuelle Phrase ist fertig
  /// und kann sauber (an einer Wortgrenze) festgeschrieben werden.
  bool get atPause => _hadSpeech && _silenceMs >= pauseMs;

  /// Nach einem Commit aufrufen: nächste Phrase beginnt frisch.
  void reset() {
    _silenceMs = 0;
    _hadSpeech = false;
  }
}
