#!/bin/bash
# Запуск в симуляторе: самопроверка (Shots.setup) и снимки экранов
OUT="$RUNNER_TEMP/out"; mkdir -p "$OUT"; exec > >(tee "$OUT/shots.log") 2>&1
APP="$RUNNER_TEMP/dd/Build/Products/Debug-iphonesimulator/Builder.app"; ID=com.aries-rst.builder.app
RT=$(xcrun simctl list runtimes | grep -o 'com.apple.CoreSimulator.SimRuntime.iOS-[0-9-]*' | sort -V | tail -1); echo "runtime $RT"
D=$(xcrun simctl create shots "iPhone 14 Plus" "$RT") || D=$(xcrun simctl create shots "iPhone 16 Pro Max" "$RT")
xcrun simctl boot "$D"; xcrun simctl bootstatus "$D" -b >/dev/null
xcrun simctl status_bar "$D" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4
xcrun simctl install "$D" "$APP"; fail=0
shot() { # имя экран язык open
  xcrun simctl terminate "$D" $ID 2>/dev/null
  P=$(SIMCTL_CHILD_BUILDER_SHOT=$2 SIMCTL_CHILD_BUILDER_LANG=$3 SIMCTL_CHILD_BUILDER_OPEN=$4 xcrun simctl launch "$D" $ID | awk '{print $2}'); sleep 7
  if ! kill -0 "$P" 2>/dev/null; then echo "CRASH $1"; fail=1; fi
  xcrun simctl io "$D" screenshot "$OUT/$1.png" >/dev/null 2>&1
}
shot start_uzc start uzc 0
shot start_en start en 0
shot home_en home en 0
for l in en ru; do shot fact_$l fact $l 0; shot factopen_$l fact $l 1; done
shot fact_ar fact ar 1
shot settings_ru settings ru 0; shot schedule_ru schedule ru 0; shot estimate_en estimate en 0
C=$(xcrun simctl get_app_container "$D" $ID data); cp "$C"/Documents/*.xlsx "$C"/Documents/*.txt "$OUT/" || fail=1
ls ~/Library/Logs/DiagnosticReports/Builder* 2>/dev/null | head -3 | while read f; do head -c 6000 "$f" > "$OUT/crash_$(basename "$f").txt"; done
exit $fail
