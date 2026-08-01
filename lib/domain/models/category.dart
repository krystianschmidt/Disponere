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
  // Speist die Embedding-Prototypen (Zero-Shot). **Bewusst KEIN Nutzertext:**
  // entweder eine einkompilierte Konstante aus `defaultCategoriesFor(...)` oder
  // bei selbst angelegten Kategorien leer — die UI bietet kein Eingabefeld dafür
  // (der Prototyp entsteht dann aus name + subcategories, s. prototypeTextFor).
  //
  // Daran hängt eine Sicherheits-Entscheidung: `name` und `subcategories` werden
  // an der E2EE-Grenze verschlüsselt, `description` NICHT — sie schützt nichts
  // (derselbe String steht im App-Binary) und wird beim Prototyp-Refresh in SQL
  // verglichen. Siehe `docs/konzept/Sicherheits-Register.md` (S-2).
  //
  // Wer hier je Nutzertext hineinschreiben lässt, kippt diese Entscheidung —
  // `test/features/category_description_riegel_test.dart` schlägt dann fehl.
  final String description;
  final int sortOrder;

  // Unterkategorien (z.B. „Arbeit › Hauptjob"). Vom Nutzer im Kategorie-Editor
  // gepflegt und **persistiert** (JSON-Spalte `subcategories`). Fließen bei
  // nutzer-angelegten Kategorien in den Classifier-Prototyp ein (prototypeTextFor).
  // TODO(phase3): Statement-Ebene — Unterkategorie automatisch pro Textstelle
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

/// Default-Kategorien für [language] — beim ERSTEN Seed einer Installation.
/// Deutsch = [defaultCategories] (gemessen am Gold-Set, unangetastet). Andere
/// Sprachen: übersetzte Namen + NATIVE Prototyp-Sätze. Nativ statt deutscher
/// Cross-Lingual-Prototypen, weil die Neutral-Referenz (language_config.dart)
/// ebenfalls nativ ist — gemischt hätte Neutral einen Same-Language-Vorteil
/// und würde zu viel ablehnen. WICHTIG: die Seed-Sprache wird einmalig
/// persistiert (bootstrap); ein späterer Sprachwechsel fasst bestehende
/// Kategorien NICHT an. TODO(phase3): Gold-Set + Kalibrierung je Sprache.
/// Ein Eintrag des Default-Katalogs. Bewusst ein Record (kein [Category]): beim
/// Seeden gibt es noch keine id/user_id/sort_order — die vergibt erst das Repo.
typedef DefaultCategorySeed = ({String name, int color, String description});

List<DefaultCategorySeed> defaultCategoriesFor(String language) {
  switch (language) {
    case 'en':
      return const [
        (name: 'Feelings',      color: 0xFFEC9AB8, description: "I'm not doing well emotionally right now. I feel empty and unmotivated. I'm stressed and overwhelmed. I'm worried and anxious. I'm sad and feeling down. My mood is bad today."),
        (name: 'Work',          color: 0xFF6BA3D6, description: 'A lot was going on at the office today. My boss talked to me. I\'m working on a project right now. We had a meeting at work. Things went well with my colleagues. There\'s a lot to do at my job right now. I had to work overtime because of a project. I had a lot to get done because of the deadline. I came up with a new business idea. I want to start my own business and build my own project.'),
        (name: 'Family',        color: 0xFF7BC47F, description: 'I talked to my mother on the phone. We ate together as a family. I visited my parents. My siblings were there too. I spent time with my kids. We had a lovely family gathering. My sister and my brother are coming to visit me. My kids had something happen at school. I take care of my family at home. In our family we help each other out.'),
        (name: 'Relationships', color: 0xFF9B7EC8, description: 'I had a fight with my wife. I met up with a friend. My partner and I made up. I was out with friends. I had a date. We spent a lovely evening with friends. I had a quarrel with my partner over something small. My wife and I argued about something mundane.'),
        (name: 'Health',        color: 0xFF4DBDBD, description: 'I went jogging and did some exercise. I had a headache and took a pill. I went to the doctor. I slept badly and I\'m tired. I watch my diet and what I eat. My back hurts. I was at the gym and worked out. A run today felt really good. Exercise and sports do me good. I went for an early run today. My cold is slowly getting better. I\'m sick and recovering at the moment. I slept really well and restfully. I went to bed early yesterday.'),
        (name: 'Finances',      color: 0xFFCCBB44, description: 'I still have to pay the electricity bill. I want to cancel my expensive subscription. I save money every month in my account. The rent has gotten quite expensive. My account is pretty empty this month. My salary arrived in my account today. I spent money on something today. I had to pay and transfer an invoice. That was quite expensive and cost a lot.'),
        (name: 'Everyday',      color: 0xFF888888, description: 'I went shopping and cleaned the apartment. I did the housework. My car had to go to the garage. The tire was broken. I had an appointment and an errand at the office. I ran a few errands.'),
      ];
    case 'es':
      return const [
        (name: 'Sentimientos', color: 0xFFEC9AB8, description: 'Ahora mismo no estoy bien emocionalmente. Me siento vacío y sin ganas. Estoy estresado y desbordado. Estoy preocupado y tengo miedo. Estoy triste y decaído. Hoy tengo mal estado de ánimo.'),
        (name: 'Trabajo',      color: 0xFF6BA3D6, description: 'Hoy hubo mucho movimiento en la oficina. Mi jefe habló conmigo. Estoy trabajando en un proyecto. Tuvimos una reunión en el trabajo. Con mis compañeros fue bien. Ahora hay mucho que hacer en el trabajo. Tuve que hacer horas extra por un proyecto. Por la fecha límite tuve mucho que terminar. Se me ocurrió una nueva idea de negocio. Quiero independizarme y montar mi propio proyecto.'),
        (name: 'Familia',      color: 0xFF7BC47F, description: 'Hablé por teléfono con mi madre. Comimos juntos en familia. Visité a mis padres. Mis hermanos también estaban. Pasé tiempo con mis hijos. Tuvimos un bonito encuentro familiar. Mi hermana y mi hermano vienen a visitarme. A mis hijos les pasó algo en el colegio. Cuido de mi familia en casa. En la familia nos ayudamos unos a otros.'),
        (name: 'Relaciones',   color: 0xFF9B7EC8, description: 'Tuve una pelea con mi mujer. Me encontré con un amigo. Mi pareja y yo nos reconciliamos. Salí con amigos. Tuve una cita. Pasamos una bonita velada con amigos. Tuve una bronca con mi pareja por una tontería. Mi mujer y yo discutimos por algo cotidiano.'),
        (name: 'Salud',        color: 0xFF4DBDBD, description: 'Salí a correr e hice deporte. Tenía dolor de cabeza y tomé una pastilla. Fui al médico. Dormí mal y estoy cansado. Cuido mi alimentación y mi comida. Me duele la espalda. Estuve en el gimnasio y entrené. Correr hoy me sentó muy bien. El ejercicio y el deporte me hacen bien. Hoy salí a correr temprano. Mi resfriado va mejorando poco a poco. Estoy enfermo y me estoy recuperando. Dormí muy bien y descansé. Ayer me fui temprano a la cama.'),
        (name: 'Finanzas',     color: 0xFFCCBB44, description: 'Todavía tengo que pagar la factura de la luz. Quiero cancelar mi suscripción cara. Ahorro dinero cada mes en mi cuenta. El alquiler se ha puesto bastante caro. Mi cuenta está bastante vacía este mes. Hoy llegó mi sueldo a la cuenta. Hoy gasté dinero en algo. Tuve que pagar y transferir una factura. Eso fue bastante caro y costó mucho.'),
        (name: 'Día a día',    color: 0xFF888888, description: 'Hice la compra y limpié el piso. Hice las tareas de la casa. Mi coche tuvo que ir al taller. La rueda estaba rota. Tenía una cita y un trámite en la administración. Hice algunos recados.'),
      ];
    case 'fr':
      return const [
        (name: 'Émotions',  color: 0xFFEC9AB8, description: "Je ne vais pas bien émotionnellement en ce moment. Je me sens vide et sans énergie. Je suis stressé et débordé. Je m'inquiète et j'ai peur. Je suis triste et abattu. Mon humeur est mauvaise aujourd'hui."),
        (name: 'Travail',   color: 0xFF6BA3D6, description: "Il y avait beaucoup à faire au bureau aujourd'hui. Mon chef m'a parlé. Je travaille sur un projet en ce moment. Nous avons eu une réunion au travail. Ça s'est bien passé avec mes collègues. Il y a beaucoup à faire au boulot en ce moment. J'ai dû faire des heures supplémentaires à cause d'un projet. À cause de la deadline, j'avais beaucoup à terminer. J'ai eu une nouvelle idée d'entreprise. Je veux me mettre à mon compte et monter mon propre projet."),
        (name: 'Famille',   color: 0xFF7BC47F, description: "J'ai téléphoné à ma mère. Nous avons mangé ensemble en famille. J'ai rendu visite à mes parents. Mes frères et sœurs étaient là aussi. J'ai passé du temps avec mes enfants. Nous avons eu une belle réunion de famille. Ma sœur et mon frère viennent me rendre visite. Mes enfants ont vécu quelque chose à l'école. Je m'occupe de ma famille à la maison. Dans la famille, on s'entraide."),
        (name: 'Relations', color: 0xFF9B7EC8, description: "Je me suis disputé avec ma femme. J'ai retrouvé un ami. Mon partenaire et moi nous sommes réconciliés. Je suis sorti avec des amis. J'ai eu un rendez-vous amoureux. Nous avons passé une belle soirée entre amis. J'ai eu une prise de bec avec ma partenaire pour une broutille. Ma femme et moi nous sommes disputés pour un truc banal."),
        (name: 'Santé',     color: 0xFF4DBDBD, description: "Je suis allé courir et j'ai fait du sport. J'avais mal à la tête et j'ai pris un cachet. Je suis allé chez le médecin. J'ai mal dormi et je suis fatigué. Je fais attention à mon alimentation. J'ai mal au dos. J'étais à la salle de sport et je me suis entraîné. Courir aujourd'hui m'a fait vraiment du bien. Le sport et l'exercice me font du bien. Je suis allé courir tôt ce matin. Mon rhume va doucement mieux. Je suis malade et je me soigne en ce moment. J'ai très bien dormi, un sommeil réparateur. Je me suis couché tôt hier."),
        (name: 'Finances',  color: 0xFFCCBB44, description: "Je dois encore payer la facture d'électricité. Je veux résilier mon abonnement trop cher. J'économise de l'argent chaque mois sur mon compte. Le loyer est devenu assez cher. Mon compte est plutôt vide ce mois-ci. Mon salaire est arrivé sur mon compte aujourd'hui. J'ai dépensé de l'argent pour quelque chose aujourd'hui. J'ai dû payer et virer une facture. C'était assez cher et ça a coûté beaucoup."),
        (name: 'Quotidien', color: 0xFF888888, description: "J'ai fait les courses et nettoyé l'appartement. J'ai fait le ménage. Ma voiture a dû aller au garage. Le pneu était crevé. J'avais encore un rendez-vous et une démarche administrative. J'ai fait quelques courses."),
      ];
    case 'it':
      return const [
        (name: 'Emozioni',      color: 0xFFEC9AB8, description: 'In questo momento non sto bene emotivamente. Mi sento vuoto e senza energie. Sono stressato e sopraffatto. Sono preoccupato e ho paura. Sono triste e giù di morale. Oggi il mio umore è pessimo.'),
        (name: 'Lavoro',        color: 0xFF6BA3D6, description: "Oggi c'era molto da fare in ufficio. Il mio capo mi ha parlato. Sto lavorando a un progetto. Abbiamo avuto una riunione al lavoro. Con i miei colleghi è andata bene. Al lavoro c'è molto da fare in questo periodo. Ho dovuto fare straordinari per un progetto. Per la scadenza avevo molto da finire. Mi è venuta una nuova idea di business. Voglio mettermi in proprio e costruire un mio progetto."),
        (name: 'Famiglia',      color: 0xFF7BC47F, description: 'Ho telefonato a mia madre. Abbiamo mangiato insieme in famiglia. Sono andato a trovare i miei genitori. C\'erano anche i miei fratelli. Ho passato del tempo con i miei figli. Abbiamo avuto una bella riunione di famiglia. Mia sorella e mio fratello vengono a trovarmi. Ai miei figli è successo qualcosa a scuola. Mi prendo cura della mia famiglia a casa. In famiglia ci aiutiamo a vicenda.'),
        (name: 'Relazioni',     color: 0xFF9B7EC8, description: 'Ho litigato con mia moglie. Ho incontrato un amico. Il mio partner e io abbiamo fatto pace. Sono uscito con gli amici. Ho avuto un appuntamento. Abbiamo passato una bella serata con gli amici. Ho bisticciato con la mia compagna per una sciocchezza. Mia moglie e io abbiamo discusso per una cosa banale.'),
        (name: 'Salute',        color: 0xFF4DBDBD, description: 'Sono andato a correre e ho fatto sport. Avevo mal di testa e ho preso una pastiglia. Sono andato dal medico. Ho dormito male e sono stanco. Sto attento alla mia alimentazione. Mi fa male la schiena. Sono stato in palestra e mi sono allenato. Correre oggi mi ha fatto davvero bene. Il movimento e lo sport mi fanno bene. Stamattina presto sono andato a correre. Il mio raffreddore sta lentamente migliorando. Sono malato e mi sto curando. Ho dormito davvero bene e in modo ristoratore. Ieri sono andato a letto presto.'),
        (name: 'Finanze',       color: 0xFFCCBB44, description: "Devo ancora pagare la bolletta della luce. Voglio disdire il mio abbonamento costoso. Risparmio soldi ogni mese sul mio conto. L'affitto è diventato piuttosto caro. Questo mese il mio conto è abbastanza vuoto. Oggi è arrivato lo stipendio sul conto. Oggi ho speso soldi per qualcosa. Ho dovuto pagare e bonificare una fattura. È stato piuttosto caro ed è costato molto."),
        (name: 'Quotidianità',  color: 0xFF888888, description: "Ho fatto la spesa e pulito l'appartamento. Ho fatto le faccende di casa. La mia auto è dovuta andare in officina. La gomma era bucata. Avevo ancora un appuntamento e una pratica in ufficio. Ho sbrigato alcune commissioni."),
      ];
    case 'pt':
      return const [
        (name: 'Emoções',    color: 0xFFEC9AB8, description: 'Neste momento não estou bem emocionalmente. Sinto-me vazio e sem energia. Estou stressado e sobrecarregado. Estou preocupado e com medo. Estou triste e em baixo. Hoje o meu humor está mau.'),
        (name: 'Trabalho',   color: 0xFF6BA3D6, description: 'Hoje houve muito movimento no escritório. O meu chefe falou comigo. Estou a trabalhar num projeto. Tivemos uma reunião no trabalho. Correu bem com os meus colegas. Há muito que fazer no trabalho neste momento. Tive de fazer horas extra por causa de um projeto. Por causa do prazo tive muito para terminar. Tive uma nova ideia de negócio. Quero trabalhar por conta própria e construir o meu próprio projeto.'),
        (name: 'Família',    color: 0xFF7BC47F, description: 'Falei ao telefone com a minha mãe. Comemos juntos em família. Visitei os meus pais. Os meus irmãos também lá estavam. Passei tempo com os meus filhos. Tivemos um belo encontro de família. A minha irmã e o meu irmão vêm visitar-me. Aconteceu algo aos meus filhos na escola. Cuido da minha família em casa. Na família ajudamo-nos uns aos outros.'),
        (name: 'Relações',   color: 0xFF9B7EC8, description: 'Tive uma discussão com a minha mulher. Encontrei-me com um amigo. O meu parceiro e eu fizemos as pazes. Saí com amigos. Tive um encontro. Passámos uma bela noite com amigos. Tive uma zanga com a minha companheira por uma coisa pequena. A minha mulher e eu discutimos por algo banal.'),
        (name: 'Saúde',      color: 0xFF4DBDBD, description: 'Fui correr e fiz desporto. Tinha dor de cabeça e tomei um comprimido. Fui ao médico. Dormi mal e estou cansado. Tenho cuidado com a minha alimentação. As minhas costas doem. Estive no ginásio e treinei. Correr hoje soube mesmo bem. O exercício e o desporto fazem-me bem. Hoje fui correr de manhã cedo. A minha constipação está lentamente a melhorar. Estou doente e estou a recuperar. Dormi muito bem e de forma repousante. Ontem fui cedo para a cama.'),
        (name: 'Finanças',   color: 0xFFCCBB44, description: 'Ainda tenho de pagar a conta da eletricidade. Quero cancelar a minha assinatura cara. Poupo dinheiro todos os meses na minha conta. A renda ficou bastante cara. Este mês a minha conta está bastante vazia. Hoje chegou o meu salário à conta. Hoje gastei dinheiro numa coisa. Tive de pagar e transferir uma fatura. Foi bastante caro e custou muito.'),
        (name: 'Dia a dia',  color: 0xFF888888, description: 'Fiz compras e limpei a casa. Tratei das tarefas domésticas. O meu carro teve de ir à oficina. O pneu estava furado. Ainda tinha uma consulta e um assunto nas finanças. Tratei de alguns recados.'),
      ];
    default:
      return defaultCategories;
  }
}

/// Sprachen, für die [defaultCategoriesFor] native Kategorien liefert. MUSS mit
/// `kSupportedLanguages` (core/lang/language_controller.dart) übereinstimmen — ein
/// WP-3-Test hält beide synchron. Bewusst hier dupliziert, damit dieses reine
/// Domain-Modell nicht von der (riverpod-/storage-lastigen) Sprach-Steuerung abhängt.
const kDefaultCategoryLanguages = ['de', 'en', 'es', 'fr', 'it', 'pt'];

/// Zu einer **unveränderten Default-Beschreibung** [description] die entsprechende
/// Beschreibung in [language] finden (native Klassifikation, WP-1). [description]
/// wird in den Defaults ALLER Sprachen gesucht (Kategorie-Identität = Index, über
/// alle Sprachen gleich); Treffer → native Beschreibung derselben Kategorie in
/// [language]. Kein Treffer (leer / umbenannt / eigene Kategorie) → null (der Caller
/// nutzt dann den bisherigen cross-lingualen Prototyp).
///
/// Zweck: e5 soll gleichsprachig klassifizieren (Query + Prototyp + Neutral in der
/// Aufnahme-Sprache). Sonst gewinnt die gleichsprachige Neutral-Referenz systematisch
/// gegen fremdsprachige Prototypen → Über-Ablehnung (Geräte-Befund 2026-07-11;
/// PC-Messung: DE-Prototyp + native Query = 0 % Treffer, nativ = 100 %).
String? nativeDefaultDescription(String description, String language) {
  if (description.trim().isEmpty) return null;
  for (final seed in kDefaultCategoryLanguages) {
    final idx =
        defaultCategoriesFor(seed).indexWhere((c) => c.description == description);
    if (idx >= 0) {
      final rec = defaultCategoriesFor(language);
      return idx < rec.length ? rec[idx].description : null;
    }
  }
  return null;
}
