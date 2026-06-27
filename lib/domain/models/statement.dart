// Sentinel für copyWith: erlaubt es, `subcategory` gezielt auf null zu setzen
// (Unterkategorie entfernen) statt „unverändert lassen".
const Object _noChange = Object();

class Statement {
  const Statement({
    required this.id,
    required this.recordingId,
    required this.userId,
    required this.text,
    required this.categoryId,
    required this.confidence,
    required this.userConfirmed,
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
    this.subcategory,
  });

  final String id;
  final String recordingId;
  final String userId;
  final String text;
  final String categoryId; // Single-label Phase 1; erweiterbar auf Join-Table Phase 2
  // Optionale Unterkategorie (Name, gehört zur Kategorie — z.B. „Arbeit › Hauptjob").
  // Nutzer-gesetzt (Detail-Picker / Home-Beschränkung). Auto-Zuordnung per 2.
  // Classifier-Ebene bleibt TODO(phase2). null = keine Unterkategorie.
  final String? subcategory;
  final double confidence; // Gap Top-1 zu Top-2; klein = unsicher
  final bool userConfirmed;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  Statement copyWith({
    String? id,
    String? recordingId,
    String? userId,
    String? text,
    String? categoryId,
    Object? subcategory = _noChange,
    double? confidence,
    bool? userConfirmed,
    int? orderIndex,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) =>
      Statement(
        id: id ?? this.id,
        recordingId: recordingId ?? this.recordingId,
        userId: userId ?? this.userId,
        text: text ?? this.text,
        categoryId: categoryId ?? this.categoryId,
        subcategory: identical(subcategory, _noChange)
            ? this.subcategory
            : subcategory as String?,
        confidence: confidence ?? this.confidence,
        userConfirmed: userConfirmed ?? this.userConfirmed,
        orderIndex: orderIndex ?? this.orderIndex,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}
