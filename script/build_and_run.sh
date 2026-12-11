#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
MODE="${1:-run}"
APP="$PWD/dist/Aetheria.app"
EXE="$APP/Contents/MacOS/Aetheria"
if [[ "$MODE" != --build ]]; then
  pkill -f "^$EXE( |$)" || true
fi
swift build -c release
BIN="$(swift build -c release --show-bin-path)/Aetheria"
mkdir -p "$APP/Contents/"{MacOS,Resources}
install -m 755 "$BIN" "$EXE"
cp Art/Lake.png Art/Day.png Art/Dusk.png Art/World.metal "$APP/Contents/Resources/"
if [[ -e Art/Aetheria.icns ]]; then cp Art/Aetheria.icns "$APP/Contents/Resources/"; fi
cp script/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
case "$MODE" in
  --build) ;;
  --verify) /usr/bin/open -n "$APP"; sleep 2; pgrep -x Aetheria ;;
  --check)
    /usr/bin/open -n -W "$APP" --args --check "$PWD/dist/check-$$.txt"
    cat "$PWD/dist/check-$$.txt"
    grep -q "PASS" "$PWD/dist/check-$$.txt" ;;
  --export) /usr/bin/open -n -W "$APP" --args --export "$PWD/dist" "${2:-still}" ;;
  --debug) lldb -- "$EXE" ;;
  --logs) /usr/bin/open -n "$APP"; /usr/bin/log stream --info --style compact --predicate 'process == "Aetheria"' ;;
  --telemetry) /usr/bin/open -n "$APP"; /usr/bin/log stream --info --style compact --predicate 'subsystem == "studio.astra.Aetheria"' ;;
  run) /usr/bin/open -n "$APP" ;;
  *) echo "usage: $0 [--build|--debug|--logs|--telemetry|--verify|--check|--export [still|movie]]"; exit 2 ;;
esac
