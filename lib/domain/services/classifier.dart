import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';

class ClassificationResult {
  const ClassificationResult({
    required this.categoryId,
    required this.confidence,
  });

  final String categoryId;
  final double confidence; // Gap Top-1 zu Top-2; < Schwelle → Nutzer fragen
}

abstract interface class Classifier {
  Future<Result<ClassificationResult>> classify(
    String statement,
    List<Category> categories,
  );
  Future<void> warmUp(List<Category> categories);
}
