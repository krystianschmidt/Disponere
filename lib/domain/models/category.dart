class Category {
  const Category({
    required this.id,
    required this.userId,
    required this.name,
    required this.colorValue,
    required this.description,
    required this.sortOrder,
    this.subcategories = const <String>[],
  });

  final String id;
  final String userId;
  final String name;
  final int colorValue; // ARGB-Int
  final String description; // speist die Embedding-Prototypen (Zero-Shot)
  final int sortOrder;

  // Unterkategorien (z.B. „Arbeit › Hauptjob"). Vom Nutzer im Kategorie-Editor
  // gepflegt und **persistiert** (JSON-Spalte `subcategories`). Fließen bei
  // nutzer-angelegten Kategorien in den Classifier-Prototyp ein (prototypeTextFor).
  // TODO(phase2): Statement-Ebene — Unterkategorie automatisch pro Textstelle
  //   zuordnen (2. Classifier-Ebene) und danach filtern/beschränken. Aktuell
  //   sind Unterkategorien Struktur/Label + Prototyp-Signal, keine Auto-Zuordnung.
  final List<String> subcategories;

  Category copyWith({
    String? id,
    String? userId,
    String? name,
    int? colorValue,
    String? description,
    int? sortOrder,
    List<String>? subcategories,
  }) =>
      Category(
        id: id ?? this.id,
        userId: userId ?? this.userId,
        name: name ?? this.name,
        colorValue: colorValue ?? this.colorValue,
        description: description ?? this.description,
        sortOrder: sortOrder ?? this.sortOrder,
        subcategories: subcategories ?? this.subcategories,
      );
}

// Startschema v1 — wird zur Laufzeit in DB geseedet.
// Beschreibungen sind klassifikationsrelevant: sie werden als e5-Prototyp
// eingebettet. Bewusst konkret + mit typischen Wörtern, damit die Kategorien
// im Embedding-Raum auseinanderliegen.
// Die `description` dient als Klassifikations-Prototyp: Sie enthält mehrere
// Ich-Form-Beispielsätze, die der Classifier einzeln einbettet und mittelt
// (Centroid). Darum hier bewusst typische gesprochene Aussagen, keine Stichwörter.
const defaultCategories = [
  // Anzeigenamen ans Design-Mockup angeglichen (kurz/eindeutig). Die
  // `description` (Klassifikations-Prototyp) bleibt unverändert — die
  // Umbenennung ändert die Klassifikation NICHT (nur die Beschriftung).
  (name: 'Gefühle',    color: 0xFFEC9AB8, description: 'Mir geht es emotional gerade nicht gut. Ich fühle mich leer und antriebslos. Ich bin gestresst und überfordert. Ich mache mir Sorgen und habe Angst. Ich bin traurig und niedergeschlagen. Meine Stimmung ist heute schlecht.'),
  // Hinweis (2026-07-08): KEINE aufgaben-förmigen „Ich muss noch … machen"-Sätze
  // in diesen Prototyp aufnehmen. Ein Versuch (Runde 6) hob Arbeit global an →
  // am Gerät (hauchdünne Margen) gewann Arbeit dann Grenzfälle wie „Ich muss noch
  // eine Überweisung tätigen" (Finanzen!) und „…der neuste Test". Messung: ohne
  // die Zusätze bleibt Präsentation→Arbeit auf dem PC, Überweisung-Marge vervier-
  // facht sich, Gold unverändert. Also bewusst nur deklarative Arbeits-Sätze.
  (name: 'Arbeit',     color: 0xFF6BA3D6, description: 'Heute war viel los im Büro. Mein Chef hat mit mir gesprochen. Ich arbeite gerade an einem Projekt. Wir hatten ein Meeting auf der Arbeit. Mit meinen Kollegen lief es gut. Im Job gibt es gerade viel zu tun. Ich musste Überstunden machen wegen einem Projekt. Wegen der Deadline hatte ich viel zu erledigen. Mir ist eine neue Geschäftsidee eingefallen. Ich will mich selbstständig machen und ein eigenes Projekt aufbauen.'),
  (name: 'Familie',    color: 0xFF7BC47F, description: 'Ich habe mit meiner Mutter telefoniert. Wir haben als Familie zusammen gegessen. Ich habe meine Eltern besucht. Meine Geschwister waren auch da. Ich habe Zeit mit meinen Kindern verbracht. Wir hatten ein schönes Familientreffen. Meine Schwester und mein Bruder kommen mich besuchen. Meine Kinder haben in der Schule etwas erlebt. Ich kümmere mich um meine Familie zu Hause. In der Familie helfen wir uns gegenseitig aus.'),
  (name: 'Beziehungen',color: 0xFF9B7EC8, description: 'Ich hatte Streit mit meiner Frau. Ich habe mich mit einem Freund getroffen. Mein Partner und ich haben uns versöhnt. Ich war mit Freunden unterwegs. Ich hatte ein Date. Wir haben einen schönen Abend mit Freunden verbracht. Ich hatte Zoff mit meiner Partnerin wegen einer Kleinigkeit. Meine Frau und ich haben uns über etwas Alltägliches gestritten.'),
  (name: 'Gesundheit', color: 0xFF4DBDBD, description: 'Ich war joggen und habe Sport gemacht. Ich hatte Kopfschmerzen und eine Tablette genommen. Ich war beim Arzt. Ich habe schlecht geschlafen und bin müde. Ich achte auf meine Ernährung und mein Essen. Mein Rücken tut weh. Ich war im Fitnessstudio und habe trainiert. Eine Runde joggen war heute richtig gut. Bewegung und Sport tun mir gut. Ich bin heute früh eine Runde laufen gewesen. Meine Erkältung wird langsam wieder besser. Ich bin krank und kuriere mich gerade aus. Ich habe richtig gut und erholsam geschlafen. Ich bin gestern früh ins Bett gegangen.'),
  (name: 'Finanzen',   color: 0xFFCCBB44, description: 'Ich muss noch die Stromrechnung bezahlen. Ich will mein teures Abo kündigen. Ich spare jeden Monat Geld auf meinem Konto. Die Miete ist ganz schön teuer geworden. Mein Konto ist diesen Monat ziemlich leer. Heute kam mein Gehalt auf dem Konto an. Ich habe heute Geld für etwas ausgegeben. Ich musste eine Rechnung bezahlen und überweisen. Das war ganz schön teuer und hat viel gekostet.'),
  (name: 'Alltag',     color: 0xFF888888, description: 'Ich habe eingekauft und die Wohnung geputzt. Ich habe den Haushalt gemacht. Mein Auto musste in die Werkstatt. Der Reifen war kaputt. Ich hatte noch einen Termin und einen Behördengang. Ich habe ein paar Besorgungen erledigt.'),
];
