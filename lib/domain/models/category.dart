class Category {
  const Category({
    required this.id,
    required this.userId,
    required this.name,
    required this.colorValue,
    required this.description,
    required this.sortOrder,
  });

  final String id;
  final String userId;
  final String name;
  final int colorValue; // ARGB-Int
  final String description; // speist die Embedding-Prototypen (Zero-Shot)
  final int sortOrder;

  Category copyWith({
    String? id,
    String? userId,
    String? name,
    int? colorValue,
    String? description,
    int? sortOrder,
  }) =>
      Category(
        id: id ?? this.id,
        userId: userId ?? this.userId,
        name: name ?? this.name,
        colorValue: colorValue ?? this.colorValue,
        description: description ?? this.description,
        sortOrder: sortOrder ?? this.sortOrder,
      );
}

// Startschema v1 — wird zur Laufzeit in DB geseedet
const defaultCategories = [
  (name: 'Mentale Gesundheit', color: 0xFFEC9AB8, description: 'Psychisches Wohlbefinden, Stimmung, Gefühle, Emotionen, Stress, Ängste'),
  (name: 'Beruf & Arbeit',     color: 0xFF6BA3D6, description: 'Job, Karriere, Kollegen, Projekte, Meetings, berufliche Ziele'),
  (name: 'Familie',            color: 0xFF7BC47F, description: 'Eltern, Geschwister, Kinder, Verwandte, familiäre Ereignisse'),
  (name: 'Beziehungen',        color: 0xFF9B7EC8, description: 'Freundschaften, Partnerschaft, soziale Kontakte, Konflikte'),
  (name: 'Körper & Gesundheit',color: 0xFF4DBDBD, description: 'Sport, Ernährung, Schlaf, Arztbesuche, körperliche Beschwerden'),
  (name: 'Finanzen',           color: 0xFFCCBB44, description: 'Geld, Ausgaben, Einnahmen, Budget, Investitionen, finanzielle Sorgen'),
  (name: 'Alltag & Sonstiges', color: 0xFF888888, description: 'Erledigungen, Einkauf, Haushalt, sonstige Themen'),
];
