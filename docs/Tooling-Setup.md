# Tooling-Setup — PC-seitige Build-Toolchain

> Was auf dem Entwickler-PC installiert ist, um Disponere zu bauen, und wofür
> es jeweils gebraucht wird. Ergänzt zwei bereits bestehende, aber engere
> Dokus: [Test-Suite.md](Test-Suite.md#was-auf-dem-pc-installiert-ist-und-wo)
> deckt die **Python-Real-Suite** ab (pyenv, e5-ONNX, Ollama fürs Prompt-Testen),
> [phase1/Test-am-Geraet_Guide.md](phase1/Test-am-Geraet_Guide.md) das
> **Deployen aufs Gerät** (USB-Debugging, `adb`). Hier steht die dritte Ecke:
> die eigentliche **Android-Build-Toolchain**.

Stand: 2026-07-17.

## Übersicht

| Tool | Zweck in Disponere | Wo installiert | Pflicht? |
|---|---|---|---|
| **Flutter SDK** ≥ 3.44 stable | App-Framework selbst — `flutter build`/`flutter run`/`flutter test` | `~/flutter` (Git-Clone des `flutter/flutter`-Repos) | Ja |
| **Android SDK Platform 34–36** | `onnxruntime`-Plugin verlangt `compileSdk ≥ 34` (siehe [android/build.gradle.kts](../android/build.gradle.kts)) | `%LOCALAPPDATA%\Android\Sdk\platforms` | Ja |
| **Android NDK** | Kompiliert die nativen C++-Libs von `sherpa_onnx` (Whisper) und `onnxruntime` (e5-Klassifikator) für Android | `%LOCALAPPDATA%\Android\Sdk\ndk` | Ja |
| **CMake** | Build-System-Generator, den Gradle beim Android-Build für die NDK-nativen Libs aufruft | Android-SDK-Cmake-Komponente + zusätzlich eigenständig installiert (26.06.2026, als die native-lib-Pakete dazukamen) | Ja |
| **build-tools / platform-tools** | `aapt`/`d8`/`zipalign` (Build) bzw. `adb`/`fastboot` (Gerät) | `%LOCALAPPDATA%\Android\Sdk\build-tools` / `platform-tools` | Ja |
| **Android Emulator (AVD)** | Testgerät ohne Hardware | `%LOCALAPPDATA%\Android\Sdk\emulator` | Nein — echtes Gerät ist Pflicht für Modell-Inferenz (STT/LLM), siehe README „Voraussetzungen" |
| **JDK** (Gradle-JDK) | Gradle/Android-Gradle-Plugin braucht ein JDK zum Kompilieren | `~/.jdks/corretto-17.0.12`, von IntelliJ/Android Studio verwaltet | Ja — aber nur **eine** der aktuell 5 in `~/.jdks` liegenden Versionen wird für Disponere gebraucht, der Rest ist Altlast anderer Projekte |
| **Gradle** | Android-Build-Orchestrierung: Dependency-Resolution, Kotlin/Java-Compile, Einbindung der nativen Libs | `~/.gradle` (reiner Cache, wächst mit jedem Build) | Ja — kommt automatisch über das Android-Gradle-Plugin, keine separate Installation |
| **Ollama** + `qwen2.5:1.5b` | **Nur Dev-Werkzeug:** Prompt-Werkbank zum schnellen Iterieren an Cleanup-/Summary-Prompts am PC (Ring 2 in [Test-am-Geraet_Guide.md](phase1/Test-am-Geraet_Guide.md)). **Nicht** Teil der App — die App selbst nutzt `flutter_gemma` on-device | `~/.ollama` (Modelle), `AppData\Local\Programs\Ollama` (Binary) | Nein — nur wer an Prompts arbeitet braucht es |
| **pyenv-Python 3.10** + `onnxruntime`/`numpy`/`tokenizers` | PC-Real-Test-Suite (Klassifikator-Qualität messen ohne Gerät) — Details in [Test-Suite.md](Test-Suite.md) | `~/.pyenv` | Nein — nur für lokale Qualitätsmessung |

## Umgebungsvariablen

`ANDROID_HOME`, `ANDROID_SDK_ROOT`, `GRADLE_USER_HOME`, `PUB_CACHE` sind **nicht
gesetzt** — alle Tools liegen an ihrem Standard-Pfad (siehe Tabelle), nichts ist
auf einen Custom-Ort umgebogen. `JAVA_HOME` zeigt separat auf
`C:\Program Files\Development\Java\jdk-17.0.2` — eine 6. JDK-Installation außerhalb
von `~/.jdks`, aus der persönlichen `Development`-Ordner-Konvention des Nutzers,
nicht von Disponere angelegt.

## Aufräumen

Cache-Ordner (`~/.gradle`, `AppData\Local\Pub`) bauen sich beim nächsten Build
automatisch neu auf und können bei Platzmangel gefahrlos gelöscht werden. Details
und Größen: siehe Gesprächsverlauf vom 2026-07-17 bzw. bei Bedarf neu ermitteln
(`du -h -d1 <Pfad>` bzw. PowerShell `Get-ChildItem -Recurse | Measure-Object Length -Sum`).
