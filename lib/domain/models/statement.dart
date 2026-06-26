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
  });

  final String id;
  final String recordingId;
  final String userId;
  final String text;
  final String categoryId; // Single-label Phase 1; erweiterbar auf Join-Table Phase 2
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
        confidence: confidence ?? this.confidence,
        userConfirmed: userConfirmed ?? this.userConfirmed,
        orderIndex: orderIndex ?? this.orderIndex,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}
