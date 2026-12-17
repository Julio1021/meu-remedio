#!/usr/bin/env bash
# Atualização por cima, como no celular de quem já usa o app:
#   A) 268111d (funcionava) -> 122 (ca3f6a7) -> esta versão: alarme real.
#   B) 268111d -> esta versão direto: canais e lembrete de teste.
set -x
PKG=br.com.meuremedio.meu_remedio
OUT=emulador
mkdir -p $OUT
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
canais() { # $1 = nome do arquivo
  adb shell dumpsys notification --noredact > "$OUT/dump-$1.txt"
  grep -oE "mId='[^']+'[^}]{0,600}" "$OUT/dump-$1.txt" | grep -E "^mId='(dose|avisos|resumo)" \
    | grep -oE "mId='[^']+'|mImportance=[0-9]+|mSound=[^,]+|mDeleted=[a-z]+" | paste -sd' ' | sed "s/ mId=/\nmId=/g" > "$OUT/canais-$1.txt"
  echo "===== CANAIS $1 ====="; cat "$OUT/canais-$1.txt"
  grep -c "deleted=true\|mDeleted=true" "$OUT/dump-$1.txt" || true
}
inst() { adb install "$@" 2>&1 | tee -a $OUT/instalacoes.txt | grep -q Success || { echo "FALHA NA INSTALACAO $*"; echo "FALHA $*" >> $OUT/instalacoes.txt; }; }
abrir() { adb shell input keyevent KEYCODE_WAKEUP; adb shell wm dismiss-keyguard; adb shell am start -W -n $PKG/.MainActivity; }
adb wait-for-device
adb shell settings put global window_animation_scale 0

# ---------- A ----------
inst app-268.apk
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS || true
adb logcat -c
abrir; sleep 25; shot A1-268-aberto
canais A1-268
inst -r app-122.apk
abrir; sleep 20; shot A2-122-aberto
canais A2-122
adb logcat -d > $OUT/logcat-A-268-122.txt
echo "===== ERROS 268/122 ====="; grep -iE "FATAL|AndroidRuntime|E/flutter|Falha|No Channel" $OUT/logcat-A-268-122.txt | head -30
inst -r app-autotest.apk
adb logcat -c
abrir; sleep 25; shot A3-nova-aberta
canais A3-nova
adb shell input keyevent KEYCODE_HOME; sleep 2
adb shell input keyevent KEYCODE_SLEEP
echo "Tela bloqueada às $(date +%T)"
sleep 65
shot A4-teste-1min-tela-bloqueada
adb shell dumpsys notification --noredact > $OUT/notif-A1.txt
python3 tool/tap_text.py "funcionou" || true
sleep 5
adb shell input keyevent KEYCODE_SLEEP
sleep 55
shot A5-dose-tela-bloqueada
adb shell dumpsys notification --noredact > $OUT/notif-A2.txt
python3 tool/tap_text.py "tomei" || true
sleep 5
shot A6-depois-de-tomei
abrir; sleep 6; shot A7-app-depois
adb logcat -d > $OUT/logcat-A.txt
echo "===== AUTOTEST A ====="; grep -E "AUTOTEST|Falha" $OUT/logcat-A.txt | head -40
echo "===== ERROS A ====="; grep -iE "FATAL|AndroidRuntime|E/flutter" $OUT/logcat-A.txt | head -40
echo "===== NOTIFICACOES A1 ====="; grep -E "pkg=$PKG|android.title=|channel=" $OUT/notif-A1.txt | grep -A0 -E "$PKG|title|dose|avisos" | head -20
echo "===== NOTIFICACOES A2 ====="; grep -E "pkg=$PKG|android.title=|channel=" $OUT/notif-A2.txt | head -20

# ---------- B ----------
adb uninstall $PKG
inst app-268.apk
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS || true
abrir; sleep 25
canais B1-268
inst -r app-autotest.apk
adb logcat -c
abrir; sleep 25; shot B2-nova-aberta
canais B2-nova
adb shell input keyevent KEYCODE_HOME; sleep 2
adb shell input keyevent KEYCODE_SLEEP
sleep 65
shot B3-teste-1min-tela-bloqueada
adb shell dumpsys notification --noredact > $OUT/notif-B1.txt
echo "===== NOTIFICACOES B1 ====="; grep -E "pkg=$PKG|android.title=|channel=" $OUT/notif-B1.txt | head -20
adb logcat -d > $OUT/logcat-B.txt
echo "===== AUTOTEST B ====="; grep -E "AUTOTEST|Falha" $OUT/logcat-B.txt | head -20
exit 0
