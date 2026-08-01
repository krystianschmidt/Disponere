#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

echo '==> flutter pub get'
flutter pub get

echo '==> flutter gen-l10n'
flutter gen-l10n

echo '==> flutter analyze'
flutter analyze

echo '==> flutter test'
flutter test
