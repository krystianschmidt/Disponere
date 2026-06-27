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
      );
}
