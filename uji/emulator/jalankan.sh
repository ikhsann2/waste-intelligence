#!/usr/bin/env bash
# Alur nyata di emulator: warga daftar, memindai, minta jemput; petugas berangkat, terlacak, bekerja offline, lalu selesai dengan bukti.
set -uo pipefail
cd "$(dirname "$0")"; OUT=${OUT:-/tmp/hasil}; mkdir -p "$OUT"; export MAESTRO_CLI_NO_ANALYTICS=1
APP=id.wasteintelligence.waste_intelligence
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
screen() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml 2>/dev/null; }
fail() { echo "GAGAL: $1"; shot gagal; screen | grep -oE '(text|content-desc)="[^"]+"' | sort -u | head -40; adb logcat -d > "$OUT/logcat.txt"; grep -E 'flutter :|FATAL' "$OUT/logcat.txt" | cut -c1-240 | tail -60; exit 1; }
flow() { (cd "$OUT" && maestro test --no-ansi "$OLDPWD/$1" "${@:2}") || fail "$1"; }
until_text() { local end=$((SECONDS + $2)); while [ $SECONDS -lt $end ]; do screen | grep -qE "$1" && { echo "OK: $1"; return 0; }; sleep 1; done; fail "tidak muncul: $1"; }
# Menekan tombol di aplikasi kamera bawaan emulator.
camera() { for i in $(seq 30); do X=$(screen); N=$(echo "$X" | tr '>' '>\n' | grep -E 'resource-id="[^"]*(done_button|shutter_button|confirm_button)"' | grep -v 'enabled="false"' | sort -r | head -1); D=$(echo "$X" | tr '>' '>\n' | grep -E 'resource-id="[^"]*(done_button|confirm_button)"' | head -1); N=${D:-$N}; B=$(echo "$N" | grep -oE 'bounds="\[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]"' | grep -oE '[0-9]+' | tr '\n' ' '); if [ -n "$B" ]; then set -- $B; adb shell input tap $((($1+$3)/2)) $((($2+$4)/2)); [ -n "$D" ] && { echo "OK: foto diambil"; return 0; }; else echo "$X" | grep -oE 'text="(NEXT|Next|Allow|While using the app|Only this time|OK|Got it|Deny)"' | head -1; T=$(echo "$X" | tr '>' '>\n' | grep -E 'text="(NEXT|Next|While using the app|OK|Got it)"' | head -1 | grep -oE 'bounds="[^"]+"' | grep -oE '[0-9]+' | tr '\n' ' '); [ -n "$T" ] && { set -- $T; adb shell input tap $((($1+$3)/2)) $((($2+$4)/2)); }; fi; sleep 2; done; fail kamera; }

adb wait-for-device; adb logcat -G 8M; adb logcat -c; adb reverse tcp:3000 tcp:3000; adb emu geo fix 119.4105 -5.1563
adb shell settings put global hide_error_dialogs 1; adb shell cmd location set-location-enabled true; sleep 12
adb install -r "$APK" || fail pasang
adb shell screenrecord --time-limit 8 --size 540x1200 /sdcard/buka.mp4 & sleep 1.5; adb shell am start -W -n $APP/.MainActivity >/dev/null; wait $!; adb pull /sdcard/buka.mp4 "$OUT/" >/dev/null; ffmpeg -v error -y -i "$OUT/buka.mp4" -vf fps=3 "$OUT/buka-%02d.png"
(while true; do adb emu geo fix 119.4105 -5.1563 >/dev/null; sleep 1; adb emu geo fix 119.4109 -5.1561 >/dev/null; sleep 1; done) >/dev/null 2>&1 & GEO=$!; trap 'kill $GEO; find ~/.maestro -name "*.png" -exec cp {} "$OUT" \;' EXIT
flow warga.yaml
adb shell am force-stop com.android.camera2; X=$(screen)
(cd "$OUT" && printf 'appId: %s\n---\n- tapOn: "Scan AI"\n- extendedWaitUntil: { visible: "Ambil foto", timeout: 20000 }\n- waitForAnimationToEnd: { timeout: 3000 }\n- takeScreenshot: 04-pindai\n- tapOn: "Ambil foto"\n' $APP > pindai.yaml && maestro test --no-ansi pindai.yaml) || fail pindai
until_text 'Hasil pindai' 60; sleep 2; shot 04-hasil-pindai; adb shell input keyevent BACK; sleep 2
flow jemput.yaml
node siapkan.mjs tugaskan || fail tugaskan
until_text 'Petugas ditugaskan' 25; shot 09-kabar-langsung
flow masuk.yaml
sleep 6; echo "Aplikasi navigasi: $(adb shell dumpsys activity activities | grep -m1 -oE 'topResumedActivity.*' | tr -d '\r')"; shot 13-navigasi
adb logcat -d | grep -oE 'dat=(google.navigation:[^ ]*|https://www.google.com/maps/dir[^ ]*)' | head -2; adb logcat -d | grep -qE 'dat=(google\.navigation:|https://www\.google\.com/)' || fail 'navigasi tidak dibuka'
node siapkan.mjs posisi || fail posisi
adb shell dumpsys activity services $APP | grep -q 'isForeground=true' && echo 'OK: pelacakan berjalan sebagai layanan terlihat'
adb shell am start -n $APP/.MainActivity >/dev/null; sleep 2
# Internet putus: petugas tetap bekerja.
adb reverse --remove-all
flow tiba.yaml; camera; flow angkut.yaml; camera; flow selesai.yaml
until_text 'Tersimpan di ponsel' 30; shot 17-tersimpan-offline
node siapkan.mjs periksa 2>/dev/null && fail 'server sudah menerima padahal offline'
adb reverse tcp:3000 tcp:3000
for i in $(seq 30); do node siapkan.mjs periksa 2>/dev/null && break; sleep 3; done; node siapkan.mjs periksa || { shot 18; fail sinkron; }
adb shell input keyevent BACK; sleep 3; shot 18-setelah-sinkron
# Isi penyimpanan aplikasi dibuka sebagai root: kata sandi, nama, dan token tidak boleh terbaca.
adb root >/dev/null; sleep 4; adb wait-for-device
for x in kata-sandi-uji 'Warga Uji' 'Petugas Uji' refreshToken 'Jalan Uji'; do [ -z "$(adb shell "grep -rl '$x' /data/data/$APP 2>/dev/null")" ] || fail "tersimpan tanpa enkripsi: $x"; done; echo 'OK: penyimpanan terenkripsi'
adb logcat -d > "$OUT/logcat.txt"; grep -E "FATAL EXCEPTION" -A3 "$OUT/logcat.txt" | grep -q $APP && fail crash
if grep -q 'GALAT ' "$OUT/logcat.txt"; then grep -A14 'flutter : GALAT' "$OUT/logcat.txt" | cut -c1-240 | head -60; fail 'ada galat di aplikasi'; fi
echo SEMUA LULUS
