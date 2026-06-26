import 'dart:math';

import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/services/classifier.dart';

// TODO(Phase 1): Implementierung mit multilingual-e5-small (ONNX int8) über das
// onnxruntime-Paket — Entscheidung aus Spike 3 (NICHT EmbeddingGemma/LiteRT:
// dessen libLiteRtLm.so braucht Android 12+). Referenz-Implementierung der
// kompletten Pipeline (Download → XLM-R-Tokenizer → ONNX → Mean-Pooling →
// L2-Norm → Cosine) liegt in features/spikes/spike3_embed.dart.
// Kategorie-Prototypen (aus Category.description) einmalig in warmUp() cachen;
// bei Kategorieänderung neu bilden. Aussagen mit Präfix "query: ", Kategorien
// mit "passage: " einbetten. confidence = Gap Top-1↔Top-2.
class EmbeddingClassifier implements Classifier {
  // ignore: unused_field
  final Map<String, List<double>> _prototypes = {}; // Spike 3: Kategorie-Prototypen-Cache

  @override
  Future<void> warmUp(List<Category> categories) async {
    // TODO: Kategorie-Beschreibungen einbetten und in _prototypes cachen
  }

  @override
  Future<Result<ClassificationResult>> classify(
    String statement,
    List<Category> categories,
  ) async {
    throw UnimplementedError('Spike 3 abwarten: EmbeddingGemma-Implementierung');
  }

  // ignore: unused_element
  static double _cosine(List<double> a, List<double> b) {
    assert(a.length == b.length, 'Vektordimensionen müssen übereinstimmen');
    var dot = 0.0, normA = 0.0, normB = 0.0;
    for (var i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      normA += a[i] * a[i];
      normB += b[i] * b[i];
    }
    final denom = sqrt(normA) * sqrt(normB);
    return denom == 0 ? 0.0 : dot / denom;
  }
}
