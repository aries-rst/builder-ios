#!/bin/bash
# Запуск в симуляторе: самопроверка (Shots.setup) и снимки экранов
OUT="$RUNNER_TEMP/out"; mkdir -p "$OUT"; exec > >(tee "$OUT/shots.log") 2>&1
lim() { perl -e 'alarm shift; exec @ARGV' "$@"; }  # ограничение по времени
T() { echo "$(date +%T) $*"; }
APP="$RUNNER_TEMP/dd/Build/Products/Debug-iphonesimulator/Builder.app"; ID=com.aries-rst.builder.app
xcrun simctl list runtimes
RT=$(xcrun simctl list runtimes | grep -o 'com.apple.CoreSimulator.SimRuntime.iOS-[0-9-]*' | sort -Vu | grep 'iOS-18' | tail -1); [ -z "$RT" ] && RT=$(xcrun simctl list runtimes | grep -o 'com.apple.CoreSimulator.SimRuntime.iOS-[0-9-]*' | sort -V | tail -1); echo "runtime $RT"
D=$(xcrun simctl create shots "iPhone 14 Plus" "$RT") || D=$(xcrun simctl create shots "iPhone 16 Pro Max" "$RT")
T boot; xcrun simctl boot "$D"; lim 1200 xcrun simctl bootstatus "$D" -b | tail -3; T booted
xcrun simctl status_bar "$D" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4
lim 600 xcrun simctl install "$D" "$APP"; T installed; fail=0
shot() { # имя экран язык open
  T $1; lim 60 xcrun simctl terminate "$D" $ID 2>/dev/null
  P=$(SIMCTL_CHILD_BUILDER_SHOT=$2 SIMCTL_CHILD_BUILDER_LANG=$3 SIMCTL_CHILD_BUILDER_OPEN=$4 lim 180 xcrun simctl launch "$D" $ID | awk '{print $2}'); sleep 14
  if ! kill -0 "$P" 2>/dev/null; then echo "CRASH $1"; fail=1; fi
  lim 60 xcrun simctl io "$D" screenshot "$OUT/$1.png" >/dev/null 2>&1
  # приложение ещё не нарисовалось (кадр почти одного цвета сжимается в маленький файл) — подождать и повторить
  for k in 1 2 3; do [ "$(stat -f %z "$OUT/$1.png")" -gt 120000 ] && break; sleep 12; lim 60 xcrun simctl io "$D" screenshot "$OUT/$1.png" >/dev/null 2>&1; done
}
shot chk_start_uzc start uzc 0
shot chk_start_en start en 0
shot chk_fact_ar fact ar 1
shot chk_settings_ru settings ru 0
i=0
for s in home plot view3d fact factbuy estimate rooms roof schedule fence; do
  i=$((i+1)); n=$(printf %02d $i)
  for l in en ru; do if [ $s = factbuy ]; then shot ${l}_${n}_$s fact $l 1; else shot ${l}_${n}_$s $s $l 0; fi; done
done
C=$(xcrun simctl get_app_container "$D" $ID data); cp "$C"/Documents/*.xlsx "$C"/Documents/*.txt "$OUT/" || fail=1
ls ~/Library/Logs/DiagnosticReports/Builder* 2>/dev/null | head -3 | while read f; do head -c 6000 "$f" > "$OUT/crash_$(basename "$f").txt"; done
exit $fail
