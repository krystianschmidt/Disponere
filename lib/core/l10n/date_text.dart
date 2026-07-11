// Lokalisierte Datums-/Zeit-Texte — konsolidiert die früher 5× duplizierten
// deutschen Monats-/Wochentags-Arrays der Screens.
//
// WICHTIG: Für Deutsch werden bewusst die ORIGINAL-Arrays verwendet (nicht
// intl/CLDR) — CLDR schreibt z.B. „Jul." mit Punkt, die App (und ihre Tests)
// erwarten „Jul". Deutsch bleibt damit pixel-identisch zum Stand vor dem
// Mehrsprachigkeits-Umbau. Andere Sprachen nutzen intl/DateFormat (CLDR);
// die Symbole initialisiert flutter_localizations über die Delegates.

import 'package:intl/intl.dart';

const _deMonthsLong = [
  'Januar', 'Februar', 'März', 'April', 'Mai', 'Juni',
  'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember',
];

const _deMonthsShort = [
  'Jan', 'Feb', 'Mär', 'Apr', 'Mai', 'Jun',
  'Jul', 'Aug', 'Sep', 'Okt', 'Nov', 'Dez',
];

const _deWeekdaysLong = [
  'Montag', 'Dienstag', 'Mittwoch', 'Donnerstag',
  'Freitag', 'Samstag', 'Sonntag',
];

const _deWeekdaysShort = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

/// Monatsname lang („Juli" / "July").
String monthLong(DateTime d, String locale) => locale == 'de'
    ? _deMonthsLong[d.month - 1]
    : DateFormat.MMMM(locale).format(d);

/// Monatsname kurz („Jul").
String monthShort(DateTime d, String locale) => locale == 'de'
    ? _deMonthsShort[d.month - 1]
    : DateFormat.MMM(locale).format(d);

/// Wochentag lang („Mittwoch" / "Wednesday").
String weekdayLong(DateTime d, String locale) => locale == 'de'
    ? _deWeekdaysLong[d.weekday - 1]
    : DateFormat.EEEE(locale).format(d);

/// Wochentag kurz („Mi").
String weekdayShort(DateTime d, String locale) => locale == 'de'
    ? _deWeekdaysShort[d.weekday - 1]
    : DateFormat.E(locale).format(d);

/// „10. Juli" (de) bzw. locale-üblich („July 10").
String dayMonthLong(DateTime d, String locale) => locale == 'de'
    ? '${d.day}. ${monthLong(d, locale)}'
    : DateFormat.MMMMd(locale).format(d);

/// Uhrzeit „21:05" (de mit „Uhr"-Suffix übernimmt der Aufrufer via ARB).
String timeHm(DateTime d, String locale) => locale == 'de'
    ? '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}'
    : DateFormat.Hm(locale).format(d);
