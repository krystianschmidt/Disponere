# OpenSpec-Arbeitsbereich

`specs/` beschreibt die ausgelieferte Baseline, `changes/` die vorgeschlagenen
oder laufenden Deltas. Der verbindliche Ablauf und die Entscheidung, wann ein
Change erforderlich ist, stehen in [`docs/AI-WORKFLOW.md`](../docs/AI-WORKFLOW.md).

OpenSpec-CLI-Kommandos können sich je nach installierter Version unterscheiden;
maßgeblich sind daher `openspec --help` und die eingecheckte `config.yaml`. Die
Dateien bleiben bewusst menschenlesbar und reviewbar, auch wenn lokal keine CLI
installiert ist.

Keine Zugangsdaten, echten Nutzertexte, Audioaufnahmen oder Produktionswerte in
Specs ablegen. Ein archivierter Change aktualisiert die Baseline; Git-Historie
und Chat-Protokolle ersetzen keine aktuelle Spezifikation.
