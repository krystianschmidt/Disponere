enum ProcessingStatus {
  recorded,
  transcribing,
  cleaning,
  classifying,
  // Nur als Pipeline-Stufen-Event (UI-Fortschritt) — wird NIE als
  // recording.status persistiert (Recordings speichern cleaning → done).
  summarizing,
  done,
  error,
}
