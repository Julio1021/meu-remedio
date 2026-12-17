#!/usr/bin/env bash
# Atualização por cima, como no celular do Júlio:
#   A) 268111d -> 122 -> 131 (código de 268111d) com os dados -> esta versão:
#      a limpeza única tem de rodar (doses nos canais v4, v2/v3 apagados).
#   B) 131 com os dados limpos -> esta versão: nada muda (canais v2).
# Nos dois, o lembrete de teste tem de aparecer com a tela bloqueada.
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
}
inst() { adb install "$@" 2>&1 | tee -a $OUT/instalacoes.txt | grep -q Success || { echo "FALHA NA INSTALACAO $*"; echo "FALHA $*" >> $OUT/instalacoes.txt; }; }
abrir() { adb shell input keyevent KEYCODE_WAKEUP; adb shell wm dismiss-keyguard; adb shell am start -W -n $PKG/.MainActivity; }
perm() { adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS || true; }
bloqueada() { # $1 = nome; espera o lembrete de teste de 1 minuto com a tela bloqueada
  adb shell input keyevent KEYCODE_HOME; sleep 2
  adb shell input keyevent KEYCODE_SLEEP
  echo "Tela bloqueada às $(date +%T)"
  sleep 110
  shot "$1"
  adb shell dumpsys notification --noredact > "$OUT/notif-$1.txt"
  echo "===== NOTIFICACOES $1 ====="
  grep -E "NotificationRecord\(.*pkg=$PKG|android.title=" "$OUT/notif-$1.txt" | head -20
}
adb wait-for-device
adb shell settings put global window_animation_scale 0

# ---------- A: 268 -> 122 -> 131 -> nova, com os dados ----------
inst app-268.apk; perm
abrir; sleep 25; shot A1-268
inst -r app-122.apk
abrir; sleep 20; shot A2-122
canais A2-122
inst -r app-131.apk
abrir; sleep 20; shot A3-131
canais A3-131
inst -r app-autotest.apk
adb logcat -c
abrir; sleep 25; shot A4-nova
canais A4-nova
bloqueada A5-teste-tela-bloqueada
adb logcat -d > $OUT/logcat-A.txt
echo "===== MIGRACAO A ====="; grep -E "MIGRACAO122|AUTOTEST" $OUT/logcat-A.txt | head -20
echo "===== ERROS A ====="; grep -iE "FATAL|AndroidRuntime|E/flutter" $OUT/logcat-A.txt | head -20
# Abrir de novo não pode repetir a limpeza.
adb logcat -c; abrir; sleep 15
adb logcat -d | grep -E "MIGRACAO122" > $OUT/migracao-A-segunda-abertura.txt; echo "===== SEGUNDA ABERTURA A ====="; cat $OUT/migracao-A-segunda-abertura.txt
canais A6-nova-de-novo

# ---------- B: 131 com dados limpos -> nova ----------
adb uninstall $PKG
inst app-131.apk; perm
abrir; sleep 20
adb shell pm clear $PKG; perm
abrir; sleep 20; shot B1-131-limpo
canais B1-131-limpo
inst -r app-autotest.apk
adb logcat -c
abrir; sleep 25; shot B2-nova
canais B2-nova
bloqueada B3-teste-tela-bloqueada
adb logcat -d > $OUT/logcat-B.txt
echo "===== MIGRACAO B ====="; grep -E "MIGRACAO122|AUTOTEST" $OUT/logcat-B.txt | head -20
echo "===== ERROS B ====="; grep -iE "FATAL|AndroidRuntime|E/flutter" $OUT/logcat-B.txt | head -20
exit 0
