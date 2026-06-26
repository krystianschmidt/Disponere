import 'package:disponere/domain/models/processing_status.dart';

class Recording {
  const Recording({
    required this.id,
    required this.userId,
    required this.createdAt,
    required this.updatedAt,
    this.audioPath,
    required this.rawTranscript,
    required this.status,
  });

  final String id;
  final String userId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? audioPath;
  final String rawTranscript;
  final ProcessingStatus status;

  Recording copyWith({
    String? id,
    String? userId,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? audioPath,
    String? rawTranscript,
    ProcessingStatus? status,
  }) =>
      Recording(
        id: id ?? this.id,
        userId: userId ?? this.userId,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        audioPath: audioPath ?? this.audioPath,
        rawTranscript: rawTranscript ?? this.rawTranscript,
        status: status ?? this.status,
      );
}
