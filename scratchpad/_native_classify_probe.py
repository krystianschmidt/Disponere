#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
WP-0 De-Risking (Plan „Pipeline mehrsprachig stabil & universell"):
Beweist auf dem PC — mit dem ECHTEN e5-Modell — dass die NATIVE Klassifikation die
non-de-Ueber-Ablehnung behebt, BEVOR App-Code angefasst wird.

Vergleicht pro Sprache drei Konfigurationen an denselben nativen Tagebuch-Gold-Saetzen:
  BROKEN  = Prototypen DEUTSCH  + Neutral NATIV   (heutiger Stand → Bias/Ueber-Ablehnung)
  ALIGN   = Prototypen DEUTSCH  + Neutral DEUTSCH  (1-Zeilen-Alternative)
  NATIVE  = Prototypen NATIV    + Neutral NATIV    (der Plan-Fix)

Reuse: E5Classifier (scratchpad/e5_classifier.py) fuer Modell/_embed/_embed_prototype.
Die Prototyp-Beschreibungen sind aus lib/domain/models/category.dart (defaultCategoriesFor),
die Neutral-Referenzen aus lib/core/lang/language_config.dart (neutralExamples).

Nutzung:  python scratchpad/_native_classify_probe.py
"""

import sys
import numpy as np

from e5_classifier import E5Classifier, K_NEUTRAL_MARGIN, K_FINANZEN_MARGIN

# ── Prototyp-Beschreibungen je Sprache (SYNC category.dart defaultCategoriesFor) ──
# Reihenfolge fix (gleiche Kategorie-Identitaet per Index): 0 Gefuehle,1 Arbeit,
# 2 Familie,3 Beziehungen,4 Gesundheit,5 Finanzen,6 Alltag.
PROTOS = {
    "de": [
        ("Gefühle", "Mir geht es emotional gerade nicht gut. Ich fühle mich leer und antriebslos. Ich bin gestresst und überfordert. Ich mache mir Sorgen und habe Angst. Ich bin traurig und niedergeschlagen. Meine Stimmung ist heute schlecht."),
        ("Arbeit", "Heute war viel los im Büro. Mein Chef hat mit mir gesprochen. Ich arbeite gerade an einem Projekt. Wir hatten ein Meeting auf der Arbeit. Mit meinen Kollegen lief es gut. Im Job gibt es gerade viel zu tun. Ich musste Überstunden machen wegen einem Projekt. Wegen der Deadline hatte ich viel zu erledigen. Mir ist eine neue Geschäftsidee eingefallen. Ich will mich selbstständig machen und ein eigenes Projekt aufbauen."),
        ("Familie", "Ich habe mit meiner Mutter telefoniert. Wir haben als Familie zusammen gegessen. Ich habe meine Eltern besucht. Meine Geschwister waren auch da. Ich habe Zeit mit meinen Kindern verbracht. Wir hatten ein schönes Familientreffen. Meine Schwester und mein Bruder kommen mich besuchen. Meine Kinder haben in der Schule etwas erlebt. Ich kümmere mich um meine Familie zu Hause. In der Familie helfen wir uns gegenseitig aus."),
        ("Beziehungen", "Ich hatte Streit mit meiner Frau. Ich habe mich mit einem Freund getroffen. Mein Partner und ich haben uns versöhnt. Ich war mit Freunden unterwegs. Ich hatte ein Date. Wir haben einen schönen Abend mit Freunden verbracht. Ich hatte Zoff mit meiner Partnerin wegen einer Kleinigkeit. Meine Frau und ich haben uns über etwas Alltägliches gestritten."),
        ("Gesundheit", "Ich war joggen und habe Sport gemacht. Ich hatte Kopfschmerzen und eine Tablette genommen. Ich war beim Arzt. Ich habe schlecht geschlafen und bin müde. Ich achte auf meine Ernährung und mein Essen. Mein Rücken tut weh. Ich war im Fitnessstudio und habe trainiert. Eine Runde joggen war heute richtig gut. Bewegung und Sport tun mir gut. Ich bin heute früh eine Runde laufen gewesen. Meine Erkältung wird langsam wieder besser. Ich bin krank und kuriere mich gerade aus. Ich habe richtig gut und erholsam geschlafen. Ich bin gestern früh ins Bett gegangen."),
        ("Finanzen", "Ich muss noch die Stromrechnung bezahlen. Ich will mein teures Abo kündigen. Ich spare jeden Monat Geld auf meinem Konto. Die Miete ist ganz schön teuer geworden. Mein Konto ist diesen Monat ziemlich leer. Heute kam mein Gehalt auf dem Konto an. Ich habe heute Geld für etwas ausgegeben. Ich musste eine Rechnung bezahlen und überweisen. Das war ganz schön teuer und hat viel gekostet."),
        ("Alltag", "Ich habe eingekauft und die Wohnung geputzt. Ich habe den Haushalt gemacht. Mein Auto musste in die Werkstatt. Der Reifen war kaputt. Ich hatte noch einen Termin und einen Behördengang. Ich habe ein paar Besorgungen erledigt."),
    ],
    "it": [
        ("Emozioni", "In questo momento non sto bene emotivamente. Mi sento vuoto e senza energie. Sono stressato e sopraffatto. Sono preoccupato e ho paura. Sono triste e giù di morale. Oggi il mio umore è pessimo."),
        ("Lavoro", "Oggi c'era molto da fare in ufficio. Il mio capo mi ha parlato. Sto lavorando a un progetto. Abbiamo avuto una riunione al lavoro. Con i miei colleghi è andata bene. Al lavoro c'è molto da fare in questo periodo. Ho dovuto fare straordinari per un progetto. Per la scadenza avevo molto da finire. Mi è venuta una nuova idea di business. Voglio mettermi in proprio e costruire un mio progetto."),
        ("Famiglia", "Ho telefonato a mia madre. Abbiamo mangiato insieme in famiglia. Sono andato a trovare i miei genitori. C'erano anche i miei fratelli. Ho passato del tempo con i miei figli. Abbiamo avuto una bella riunione di famiglia. Mia sorella e mio fratello vengono a trovarmi. Ai miei figli è successo qualcosa a scuola. Mi prendo cura della mia famiglia a casa. In famiglia ci aiutiamo a vicenda."),
        ("Relazioni", "Ho litigato con mia moglie. Ho incontrato un amico. Il mio partner e io abbiamo fatto pace. Sono uscito con gli amici. Ho avuto un appuntamento. Abbiamo passato una bella serata con gli amici. Ho bisticciato con la mia compagna per una sciocchezza. Mia moglie e io abbiamo discusso per una cosa banale."),
        ("Salute", "Sono andato a correre e ho fatto sport. Avevo mal di testa e ho preso una pastiglia. Sono andato dal medico. Ho dormito male e sono stanco. Sto attento alla mia alimentazione. Mi fa male la schiena. Sono stato in palestra e mi sono allenato. Correre oggi mi ha fatto davvero bene. Il movimento e lo sport mi fanno bene. Stamattina presto sono andato a correre. Il mio raffreddore sta lentamente migliorando. Sono malato e mi sto curando. Ho dormito davvero bene e in modo ristoratore. Ieri sono andato a letto presto."),
        ("Finanze", "Devo ancora pagare la bolletta della luce. Voglio disdire il mio abbonamento costoso. Risparmio soldi ogni mese sul mio conto. L'affitto è diventato piuttosto caro. Questo mese il mio conto è abbastanza vuoto. Oggi è arrivato lo stipendio sul conto. Oggi ho speso soldi per qualcosa. Ho dovuto pagare e bonificare una fattura. È stato piuttosto caro ed è costato molto."),
        ("Quotidianità", "Ho fatto la spesa e pulito l'appartamento. Ho fatto le faccende di casa. La mia auto è dovuta andare in officina. La gomma era bucata. Avevo ancora un appuntamento e una pratica in ufficio. Ho sbrigato alcune commissioni."),
    ],
    "es": [
        ("Sentimientos", "Ahora mismo no estoy bien emocionalmente. Me siento vacío y sin ganas. Estoy estresado y desbordado. Estoy preocupado y tengo miedo. Estoy triste y decaído. Hoy tengo mal estado de ánimo."),
        ("Trabajo", "Hoy hubo mucho movimiento en la oficina. Mi jefe habló conmigo. Estoy trabajando en un proyecto. Tuvimos una reunión en el trabajo. Con mis compañeros fue bien. Ahora hay mucho que hacer en el trabajo. Tuve que hacer horas extra por un proyecto. Por la fecha límite tuve mucho que terminar. Se me ocurrió una nueva idea de negocio. Quiero independizarme y montar mi propio proyecto."),
        ("Familia", "Hablé por teléfono con mi madre. Comimos juntos en familia. Visité a mis padres. Mis hermanos también estaban. Pasé tiempo con mis hijos. Tuvimos un bonito encuentro familiar. Mi hermana y mi hermano vienen a visitarme. A mis hijos les pasó algo en el colegio. Cuido de mi familia en casa. En la familia nos ayudamos unos a otros."),
        ("Relaciones", "Tuve una pelea con mi mujer. Me encontré con un amigo. Mi pareja y yo nos reconciliamos. Salí con amigos. Tuve una cita. Pasamos una bonita velada con amigos. Tuve una bronca con mi pareja por una tontería. Mi mujer y yo discutimos por algo cotidiano."),
        ("Salud", "Salí a correr e hice deporte. Tenía dolor de cabeza y tomé una pastilla. Fui al médico. Dormí mal y estoy cansado. Cuido mi alimentación y mi comida. Me duele la espalda. Estuve en el gimnasio y entrené. Correr hoy me sentó muy bien. El ejercicio y el deporte me hacen bien. Hoy salí a correr temprano. Mi resfriado va mejorando poco a poco. Estoy enfermo y me estoy recuperando. Dormí muy bien y descansé. Ayer me fui temprano a la cama."),
        ("Finanzas", "Todavía tengo que pagar la factura de la luz. Quiero cancelar mi suscripción cara. Ahorro dinero cada mes en mi cuenta. El alquiler se ha puesto bastante caro. Mi cuenta está bastante vacía este mes. Hoy llegó mi sueldo a la cuenta. Hoy gasté dinero en algo. Tuve que pagar y transferir una factura. Eso fue bastante caro y costó mucho."),
        ("Día a día", "Hice la compra y limpié el piso. Hice las tareas de la casa. Mi coche tuvo que ir al taller. La rueda estaba rota. Tenía una cita y un trámite en la administración. Hice algunos recados."),
    ],
    "fr": [
        ("Émotions", "Je ne vais pas bien émotionnellement en ce moment. Je me sens vide et sans énergie. Je suis stressé et débordé. Je m'inquiète et j'ai peur. Je suis triste et abattu. Mon humeur est mauvaise aujourd'hui."),
        ("Travail", "Il y avait beaucoup à faire au bureau aujourd'hui. Mon chef m'a parlé. Je travaille sur un projet en ce moment. Nous avons eu une réunion au travail. Ça s'est bien passé avec mes collègues. Il y a beaucoup à faire au boulot en ce moment. J'ai dû faire des heures supplémentaires à cause d'un projet. À cause de la deadline, j'avais beaucoup à terminer. J'ai eu une nouvelle idée d'entreprise. Je veux me mettre à mon compte et monter mon propre projet."),
        ("Famille", "J'ai téléphoné à ma mère. Nous avons mangé ensemble en famille. J'ai rendu visite à mes parents. Mes frères et sœurs étaient là aussi. J'ai passé du temps avec mes enfants. Nous avons eu une belle réunion de famille. Ma sœur et mon frère viennent me rendre visite. Mes enfants ont vécu quelque chose à l'école. Je m'occupe de ma famille à la maison. Dans la famille, on s'entraide."),
        ("Relations", "Je me suis disputé avec ma femme. J'ai retrouvé un ami. Mon partenaire et moi nous sommes réconciliés. Je suis sorti avec des amis. J'ai eu un rendez-vous amoureux. Nous avons passé une belle soirée entre amis. J'ai eu une prise de bec avec ma partenaire pour une broutille. Ma femme et moi nous sommes disputés pour un truc banal."),
        ("Santé", "Je suis allé courir et j'ai fait du sport. J'avais mal à la tête et j'ai pris un cachet. Je suis allé chez le médecin. J'ai mal dormi et je suis fatigué. Je fais attention à mon alimentation. J'ai mal au dos. J'étais à la salle de sport et je me suis entraîné. Courir aujourd'hui m'a fait vraiment du bien. Le sport et l'exercice me font du bien. Je suis allé courir tôt ce matin. Mon rhume va doucement mieux. Je suis malade et je me soigne en ce moment. J'ai très bien dormi, un sommeil réparateur. Je me suis couché tôt hier."),
        ("Finances", "Je dois encore payer la facture d'électricité. Je veux résilier mon abonnement trop cher. J'économise de l'argent chaque mois sur mon compte. Le loyer est devenu assez cher. Mon compte est plutôt vide ce mois-ci. Mon salaire est arrivé sur mon compte aujourd'hui. J'ai dépensé de l'argent pour quelque chose aujourd'hui. J'ai dû payer et virer une facture. C'était assez cher et ça a coûté beaucoup."),
        ("Quotidien", "J'ai fait les courses et nettoyé l'appartement. J'ai fait le ménage. Ma voiture a dû aller au garage. Le pneu était crevé. J'avais encore un rendez-vous et une démarche administrative. J'ai fait quelques courses."),
    ],
}

# ── Neutral-Referenzen je Sprache (SYNC language_config.dart neutralExamples) ──
NEUTRAL = {
    "de": ("Wie läuft es so bei dir? Es geht mir soweit ganz okay. Mehr gibt es dazu eigentlich nicht zu sagen. Heute war ein ganz gewöhnlicher Tag. Im Großen und Ganzen war alles normal. Ja, das passt schon so. Nichts Besonderes ist heute passiert. Alles läuft seinen gewohnten Gang. Einen schönen guten Abend zusammen. Ich spreche hier einfach mal frei ins Mikrofon. Ich halte kurz fest, wie mein Tag heute so war. Ich fange mal ganz vorne an zu erzählen. Wie gesagt, ich erzähle jetzt einfach ein bisschen von meinem Tag. Das kann ich auf jeden Fall so sagen."),
    "it": ("Come va da te? Finora sto abbastanza bene. Non c'è molto altro da dire. Oggi è stata una giornata del tutto normale. Nel complesso era tutto normale. Sì, per me va bene così. Oggi non è successo niente di speciale. Tutto procede come al solito. Buonasera a tutti. Sto semplicemente parlando liberamente al microfono. Annoto brevemente come è andata la mia giornata. Comincio proprio dall'inizio. Come dicevo, racconto semplicemente un po' della mia giornata. Questo lo posso dire con certezza."),
    "es": ("¿Qué tal te va? Hasta ahora me va bastante bien. La verdad es que no hay mucho más que decir. Hoy fue un día completamente normal. En general todo estuvo normal. Sí, así está bien. Hoy no pasó nada especial. Todo sigue su curso habitual. Muy buenas noches a todos. Simplemente estoy hablando libremente al micrófono. Solo anoto brevemente cómo fue mi día. Voy a empezar desde el principio. Como dije, simplemente voy a contar un poco de mi día. Eso sí lo puedo decir con seguridad."),
    "fr": ("Comment ça va chez toi ? Jusqu'ici ça va plutôt bien. Il n'y a pas grand-chose de plus à dire. Aujourd'hui était une journée tout à fait ordinaire. Dans l'ensemble tout était normal. Oui, ça me va comme ça. Rien de spécial ne s'est passé aujourd'hui. Tout suit son cours habituel. Bonsoir à tous. Je parle simplement librement dans le micro. Je note rapidement comment s'est passée ma journée. Je vais commencer par le tout début. Comme je disais, je vais juste raconter un peu ma journée. Ça, je peux le dire avec certitude."),
}

FINANCE_NAME = {"de": "Finanzen", "it": "Finanze", "es": "Finanzas", "fr": "Finances"}

# ── Native Tagebuch-Gold-Saetze (2 pro Kategorie) + Neutral-Testfaelle ──
GOLD = {
    "it": [
        ("Oggi mi sento davvero giù e senza energie.", "Emozioni"),
        ("Sono molto stressato e sopraffatto in questo periodo.", "Emozioni"),
        ("Oggi in ufficio c'era tantissimo stress e il capo mi ha rimproverato.", "Lavoro"),
        ("Ho dovuto fare gli straordinari per finire il progetto in tempo.", "Lavoro"),
        ("Ho telefonato a lungo con mia madre.", "Famiglia"),
        ("Abbiamo cenato tutti insieme in famiglia.", "Famiglia"),
        ("Ho litigato con mia moglie per una sciocchezza.", "Relazioni"),
        ("Sono uscito a bere qualcosa con i miei amici.", "Relazioni"),
        ("Stamattina sono andato a correre e mi ha fatto bene.", "Salute"),
        ("Avevo mal di testa e ho preso una pastiglia.", "Salute"),
        ("Devo ancora pagare la bolletta della luce.", "Finanze"),
        ("Questo mese il mio conto è quasi vuoto.", "Finanze"),
        ("Ho fatto la spesa e pulito casa.", "Quotidianità"),
        ("La mia auto è dovuta andare in officina.", "Quotidianità"),
    ],
    "es": [
        ("Hoy me siento muy vacío y sin ganas de nada.", "Sentimientos"),
        ("Estoy muy estresado y desbordado.", "Sentimientos"),
        ("Hoy en la oficina hubo mucho estrés y mi jefe me regañó.", "Trabajo"),
        ("Tuve que hacer horas extra por el proyecto.", "Trabajo"),
        ("Hablé un buen rato por teléfono con mi madre.", "Familia"),
        ("Cenamos todos juntos en familia.", "Familia"),
        ("Discutí con mi mujer por una tontería.", "Relaciones"),
        ("Salí a tomar algo con mis amigos.", "Relaciones"),
        ("Esta mañana salí a correr y me sentó bien.", "Salud"),
        ("Tenía dolor de cabeza y tomé una pastilla.", "Salud"),
        ("Todavía tengo que pagar la factura de la luz.", "Finanzas"),
        ("Este mes mi cuenta está casi vacía.", "Finanzas"),
        ("Hice la compra y limpié la casa.", "Día a día"),
        ("Mi coche tuvo que ir al taller.", "Día a día"),
    ],
    "fr": [
        ("Aujourd'hui je me sens vraiment vide et sans énergie.", "Émotions"),
        ("Je suis très stressé et débordé en ce moment.", "Émotions"),
        ("Aujourd'hui au bureau il y avait beaucoup de stress et mon chef m'a réprimandé.", "Travail"),
        ("J'ai dû faire des heures supplémentaires pour finir le projet.", "Travail"),
        ("J'ai parlé longtemps au téléphone avec ma mère.", "Famille"),
        ("Nous avons dîné tous ensemble en famille.", "Famille"),
        ("Je me suis disputé avec ma femme pour une bêtise.", "Relations"),
        ("Je suis sorti boire un verre avec mes amis.", "Relations"),
        ("Ce matin je suis allé courir et ça m'a fait du bien.", "Santé"),
        ("J'avais mal à la tête et j'ai pris un cachet.", "Santé"),
        ("Je dois encore payer la facture d'électricité.", "Finances"),
        ("Ce mois-ci mon compte est presque vide.", "Finances"),
        ("J'ai fait les courses et nettoyé la maison.", "Quotidien"),
        ("Ma voiture a dû aller au garage.", "Quotidien"),
    ],
}

NEUTRAL_TEST = {
    "it": ["Allora, non c'è molto altro da dire.", "Oggi è stata una giornata del tutto normale.", "Insomma, tutto è andato come al solito."],
    "es": ["En fin, no hay mucho más que contar.", "Hoy fue un día totalmente normal.", "Bueno, todo siguió como siempre."],
    "fr": ["Bref, il n'y a pas grand-chose à raconter.", "Aujourd'hui c'était une journée tout à fait normale.", "Enfin, tout s'est passé comme d'habitude."],
}


def build_protos(clf, lang):
    # _embed_prototype splittet die Beschreibung selbst in Saetze + setzt "passage:".
    return {name: clf._embed_prototype(desc) for name, desc in PROTOS[lang]}


def classify(clf, protos, neutral_vec, finance_name, text):
    v = clf._embed(clf._q(text))
    scored = sorted(((n, float(np.dot(v, p))) for n, p in protos.items()),
                    key=lambda x: x[1], reverse=True)
    top_name, top_score = scored[0]
    nscore = float(np.dot(v, neutral_vec))
    margin = K_FINANZEN_MARGIN if top_name == finance_name else K_NEUTRAL_MARGIN
    assign = (top_score - nscore) >= margin
    return (top_name if assign else None), top_score - nscore


def run_config(clf, lang, protos, neutral_vec, label):
    fin = FINANCE_NAME[lang]
    hits = 0
    for sent, gold in GOLD[lang]:
        pred, _ = classify(clf, protos, neutral_vec, fin, sent)
        if pred == gold:
            hits += 1
    rejects = 0
    for sent in NEUTRAL_TEST[lang]:
        pred, _ = classify(clf, protos, neutral_vec, fin, sent)
        if pred is None:
            rejects += 1
    n_gold = len(GOLD[lang])
    n_neu = len(NEUTRAL_TEST[lang])
    print(f"    {label:8s} Treffer {hits:2d}/{n_gold}  ({100*hits//n_gold:3d}%)   "
          f"Neutral abgelehnt {rejects}/{n_neu}")
    return hits, n_gold, rejects, n_neu


def main():
    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except AttributeError:
        pass
    print("Lade e5 …", file=sys.stderr)
    clf = E5Classifier()
    de_protos = build_protos(clf, "de")
    de_neutral = clf._embed_prototype(NEUTRAL["de"])

    for lang in ("it", "es", "fr"):
        print(f"\n=== {lang.upper()} — native Tagebuch-Gold ({len(GOLD[lang])} Saetze) ===")
        nat_protos = build_protos(clf, lang)
        nat_neutral = clf._embed_prototype(NEUTRAL[lang])
        # BROKEN: DE-Prototypen + natives Neutral (heutiger Stand)
        run_config(clf, lang, de_protos, nat_neutral, "BROKEN")
        # ALIGN: DE-Prototypen + DE-Neutral (1-Zeilen-Alternative)
        run_config(clf, lang, de_protos, de_neutral, "ALIGN")
        # NATIVE: native Prototypen + natives Neutral (Plan-Fix)
        run_config(clf, lang, nat_protos, nat_neutral, "NATIVE")


if __name__ == "__main__":
    main()
