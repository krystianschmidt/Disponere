/// Eine Aufgabe. Gehört zu einer Kategorie (Überordner, wie im Design-Mockup —
/// der Aufgaben-Tab ist nach Kategorie gruppiert) und optional einer
/// Unterkategorie. [recordingId] = Herkunft, wenn sie aus einem Eintrag
/// extrahiert wurde (dann erbt sie dessen Kategorie/Unterkategorie).
class Task {
  const Task({
    required this.id,
    required this.userId,
    required this.text,
    required this.done,
    required this.createdAt,
    required this.updatedAt,
    this.recordingId,
    this.categoryId,
    this.subcategory,
    this.sourceText,
  });

  final String id;
  final String userId;
  final String text;
  final bool done;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Optional: aus welcher Aufnahme die Aufgabe stammt (Herkunft/„source").
  final String? recordingId;

  /// Kategorie (Überordner) der Aufgabe. null = noch keiner Liste zugeordnet
  /// (z.B. Alt-Aufgaben) → landet im Aufgaben-Tab unter „Ohne Kategorie".
  final String? categoryId;

  /// Optionale Unterkategorie (Name, gehört zur [categoryId]).
  final String? subcategory;

  /// Der wörtliche Notiz-Abschnitt, den diese Aufgabe im bereinigten Text
  /// **unterstreicht** (der Anker im Fließtext). Bewusst getrennt von [text]:
  /// [text] ist das (frei editierbare) Aufgaben-Label, [sourceText] bleibt die
  /// Stelle in der Notiz, damit ein geändertes Label die Unterstreichung nicht
  /// verschiebt. null = kein Anker (dann fällt die Anzeige auf [text] zurück —
  /// so unterstreichen ältere/automatische Aufgaben weiterhin über ihren Text).
  final String? sourceText;

  Task copyWith({
    String? text,
    bool? done,
    DateTime? updatedAt,
    String? categoryId,
    String? subcategory,
    String? sourceText,
  }) =>
      Task(
        id: id,
        userId: userId,
        text: text ?? this.text,
        done: done ?? this.done,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        recordingId: recordingId,
        categoryId: categoryId ?? this.categoryId,
        subcategory: subcategory ?? this.subcategory,
        sourceText: sourceText ?? this.sourceText,
      );
}
