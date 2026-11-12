#!/usr/bin/env bash
# Runs the Flutter CLI for git hooks, which may not inherit an interactive PATH.
set -euo pipefail

if [[ -n "${FLUTTER_ROOT:-}" && -x "$FLUTTER_ROOT/bin/flutter" ]]; then
  flutter_bin="$FLUTTER_ROOT/bin/flutter"
elif command -v flutter >/dev/null 2>&1; then
  flutter_bin="$(command -v flutter)"
elif [[ -x "$HOME/flutter/bin/flutter" ]]; then
  flutter_bin="$HOME/flutter/bin/flutter"
else
  echo "tool/flutter.sh: flutter not found; set FLUTTER_ROOT or add flutter to PATH" >&2
  exit 127
fi

if [[ "${1:-}" == "dart" ]]; then
  shift
  exec "$(dirname "$flutter_bin")/dart" "$@"
fi
exec "$flutter_bin" "$@"
