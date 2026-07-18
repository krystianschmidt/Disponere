import 'package:disponere/domain/models/processing_status.dart';

/// Ein Stichpunkt der Zusammenfassung — kurzer Text plus die Kategorie,
/// nach der sein Farbpunkt eingefärbt wird.
class SummaryBullet {
  const SummaryBullet({required this.text, this.categoryId});

  final String text;
  final String? categoryId;

  Map<String, dynamic> toJson() => {'text': text, 'categoryId': categoryId};

  factory SummaryBullet.fromJson(Map<String, dynamic> json) => SummaryBullet(
        text: json['text'] as String,
        categoryId: json['categoryId'] as String?,
      );
}

class Recording {
  const Recording({
    required this.id,
    required this.userId,
    required this.createdAt,
    required this.updatedAt,
    this.audioPath,
    required this.rawTranscript,
    this.cleanedText,
    this.summary = const [],
    required this.status,
    this.language = 'de',
    this.title,
    this.titleConfirmed = false,
  });

  final String id;
  final String userId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? audioPath;
  final String rawTranscript;

  /// Bereinigter Fließtext (zusammenhängend, Füllwörter entfernt). Das Paket,
  /// das in der Timeline als EIN Eintrag erscheint. Null, solange Cleanup läuft.
  final String? cleanedText;

  /// Kurze Stichpunkte für den Zusammenfassungs-Tab.
  final List<SummaryBullet> summary;

  final ProcessingStatus status;

  /// Sprache, in der diese Aufnahme verarbeitet wurde (ISO-639-1). Default der
  /// Nutzer-Einstellung beim Aufnehmen; Altbestand (NULL in der DB) = 'de'.
  /// Rückwirkende Verarbeitung (z.B. Summary neu generieren) nutzt IMMER diese
  /// Sprache, nicht die aktuelle Einstellung.
  final String language;

  /// Auto-generierter Kurz-Titel (LLM, Pipeline-Schritt nach der Summary).
  /// Konvention: null ODER leer = kein Titel — die UI blendet die Titel-Zeile
  /// dann komplett aus (kein Fallback wie „Unbenannt"). Löschen durch den
  /// Nutzer speichert '' (copyWith kann nicht auf null zurücksetzen).
  final String? title;

  /// false direkt nach der Generierung (Anzeige kursiv/gedimmt = „Vorschlag");
  /// true, sobald der Nutzer den Titel angetippt/bestätigt/editiert hat.
  /// Body-Edits fassen das nicht an; nur manuelle Regeneration setzt es zurück.
  final bool titleConfirmed;

  Recording copyWith({
    String? id,
    String? userId,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? audioPath,
    String? rawTranscript,
    String? cleanedText,
    List<SummaryBullet>? summary,
    ProcessingStatus? status,
    String? language,
    String? title,
    bool? titleConfirmed,
  }) =>
      Recording(
        id: id ?? this.id,
        userId: userId ?? this.userId,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        audioPath: audioPath ?? this.audioPath,
        rawTranscript: rawTranscript ?? this.rawTranscript,
        cleanedText: cleanedText ?? this.cleanedText,
        summary: summary ?? this.summary,
        status: status ?? this.status,
        language: language ?? this.language,
        title: title ?? this.title,
        titleConfirmed: titleConfirmed ?? this.titleConfirmed,
      );
}
