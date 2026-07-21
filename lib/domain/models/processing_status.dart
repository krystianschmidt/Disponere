enum ProcessingStatus {
  recorded,
  transcribing,
  cleaning,
  classifying,
  // Nur als Pipeline-Stufen-Event (UI-Fortschritt) — wird NIE als
  // recording.status persistiert (Recordings speichern cleaning → ready → done).
  summarizing,

  /// Pipeline vollständig durch, Eintrag gespeichert — wartet aber noch auf die
  /// Bestätigung des Nutzers im Ergebnis-Screen („Im Journal speichern").
  /// Erscheint deshalb NICHT in der Timeline, sondern als „fertig zur Ansicht"-
  /// Job-Karte. Persistent, damit dieser Zustand ein App-Schließen überlebt
  /// (vorher lebte er nur im Speicher → die Notiz galt nach einem Neustart
  /// stillschweigend als angenommen).
  ready,

  /// Vom Nutzer bestätigt/gespeichert — ab jetzt ein normaler Timeline-Eintrag.
  done,
  error,
}
