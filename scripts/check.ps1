#!/usr/bin/env pwsh
# Standard-Testdurchlauf fuer Disponere (siehe docs/Test-am-Geraet_Guide.md).
#
# Der schnelle innere Loop, den man nach JEDER Aenderung fahren sollte:
#   Ring 1 = flutter analyze (statisch) + flutter test (Host-Unit, Sekunden).
#
# Optionen:
#   -Device <id>   zusaetzlich Ring 3 (Classifier real) auf dem Geraet fahren.
#                  Geraete-ID aus `adb devices`.
#   -SkipAnalyze   nur die Tests, ohne `flutter analyze`.
#
# Ring 2 (Cleanup-Prompt gegen Ollama) und Ring 4 (E2E in der App) sind bewusst
# manuell und NICHT hier drin — dieses Skript erinnert am Ende daran, wann sie
# faellig sind.
#
# Beispiele:
#   ./scripts/check.ps1
#   ./scripts/check.ps1 -Device R3CN910C7ZK
#   ./scripts/check.ps1 -SkipAnalyze

[CmdletBinding()]
param(
  [string]$Device = "",
  [switch]$SkipAnalyze
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$failed = @()

function Step($name, [scriptblock]$body) {
  Write-Host ""
  Write-Host "==== $name ====" -ForegroundColor Cyan
  & $body
  if ($LASTEXITCODE -ne 0) {
    $script:failed += $name
    Write-Host "FEHLGESCHLAGEN: $name (exit $LASTEXITCODE)" -ForegroundColor Red
  } else {
    Write-Host "OK: $name" -ForegroundColor Green
  }
}

# --- Ring 1: statisch + Host-Unit ---------------------------------------------
if (-not $SkipAnalyze) {
  Step "flutter analyze" { flutter analyze }
}
Step "flutter test (Ring 1, Host-Unit)" { flutter test }

# --- Ring 3: Classifier real (nur mit -Device) --------------------------------
if ($Device) {
  Step "Classifier real (Ring 3, Geraet $Device)" {
    flutter test integration_test/classifier_real_test.dart -d $Device
  }
} else {
  Write-Host ""
  Write-Host "Ring 3 uebersprungen (kein -Device). Bei Classifier-/Modell-/Kategorie-Aenderung:" -ForegroundColor DarkYellow
  Write-Host "  ./scripts/check.ps1 -Device <id>" -ForegroundColor DarkYellow
}

# --- Zusammenfassung + manuelle Ringe -----------------------------------------
Write-Host ""
Write-Host "------------------------------------------------------------" -ForegroundColor DarkGray
if ($failed.Count -gt 0) {
  Write-Host "ROT: $($failed -join ', ')" -ForegroundColor Red
  exit 1
}
Write-Host "GRUEN: alle gefahrenen Ringe bestanden." -ForegroundColor Green
Write-Host ""
Write-Host "Nicht automatisiert (manuell, bei Bedarf):" -ForegroundColor DarkGray
Write-Host "  Ring 2 (Cleanup-Prompt geaendert): python scratchpad/cleanup_probe.py --samples"
Write-Host "  Ring 4 (Feature fertig):           flutter run --release -d <id>"
exit 0