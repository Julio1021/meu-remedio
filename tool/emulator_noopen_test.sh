#!/usr/bin/env bash
# Diagnóstico: o que a atualização por cima (sem abrir o app depois) e o
# reinício do celular fazem com os lembretes já programados.
set -x
PKG=br.com.meuremedio.meu_remedio
OUT=emulador
mkdir -p $OUT
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
alarmes() { # $1 = rótulo
  adb shell dumpsys alarm > "$OUT/alarm-$1.txt"
  n=$(grep -cE "Alarm\{[^}]*$PKG" "$OUT/alarm-$1.txt")
  echo "===== ALARMES $1: $n ====="
  grep -E "Alarm\{[^}]*$PKG" "$OUT/alarm-$1.txt" | head -5
  echo "$1 $n" >> $OUT/alarmes.txt
}
inst() { adb install "$@" 2>&1 | tee -a $OUT/instalacoes.txt | grep -q Success || { echo "FALHA NA INSTALACAO $*"; echo "FALHA $*" >> $OUT/instalacoes.txt; }; }
abrir() { adb shell input keyevent KEYCODE_WAKEUP; adb shell wm dismiss-keyguard; adb shell am start -W -n $PKG/.MainActivity; }
adb wait-for-device
adb shell settings put global window_animation_scale 0

# ---------- C: atualização sem abrir o app ----------
inst app-autotest.apk
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS || true
adb logcat -c
T0=$(date +%s)
abrir; sleep 30; shot C1-aberto
adb logcat -d | grep AUTOTEST
alarmes C1-antes
adb shell input keyevent KEYCODE_HOME; sleep 70   # deixa o teste de 1 min passar
alarmes C2-antes-da-atualizacao
adb logcat -c
inst -r app-autotest.apk
sleep 2; alarmes C3-logo-apos-atualizar
sleep 40; alarmes C4-40s-apos-atualizar
adb logcat -d > $OUT/logcat-C-atualizacao.txt
echo "===== RECEIVER ====="; grep -iE "flutterlocalnotif|ScheduledNotification|MY_PACKAGE_REPLACED|AndroidRuntime|FATAL|Exception" $OUT/logcat-C-atualizacao.txt | head -40
adb shell input keyevent KEYCODE_SLEEP
DOSE=$((T0 + DOSE_MIN*60 + 45)); while [ $(date +%s) -lt $DOSE ]; do sleep 5; done
shot C5-dose-tela-bloqueada
adb shell dumpsys notification --noredact > $OUT/notif-C.txt
echo "===== NOTIFICACOES C ====="; grep -E "pkg=$PKG|android.title=" $OUT/notif-C.txt | head -20
adb logcat -d > $OUT/logcat-C.txt
echo "===== DISPARO ====="; grep -iE "flutterlocalnotif|ScheduledNotification|Remedio Teste|FullScreen|Background activity" $OUT/logcat-C.txt | head -30
alarmes C6-depois-da-dose

# ---------- D: reinício sem abrir o app ----------
adb reboot
adb wait-for-device
until [ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ]; do sleep 3; done
sleep 60
alarmes D1-apos-reiniciar
adb logcat -d > $OUT/logcat-D.txt
echo "===== BOOT ====="; grep -iE "flutterlocalnotif|ScheduledNotification|AndroidRuntime|FATAL" $OUT/logcat-D.txt | head -30
echo "===== RESUMO ====="; cat $OUT/alarmes.txt
exit 0
