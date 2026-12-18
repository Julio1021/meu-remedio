#!/usr/bin/env bash
# Teste real das notificações num emulador Android 14: alarme com o app
# fechado e a tela bloqueada, tela de alarme e resposta "Tomei".
set -x
PKG=br.com.meuremedio.meu_remedio
OUT=emulador
mkdir -p $OUT
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
adb wait-for-device
adb shell settings put global window_animation_scale 0
adb install -r app-autotest.apk
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS || true
adb logcat -c
adb shell am start -W -n $PKG/.MainActivity
sleep 25
shot 1-app-aberto
adb shell dumpsys activity services $PKG > $OUT/servicos-1.txt
adb shell input keyevent KEYCODE_HOME
sleep 2
adb shell input keyevent KEYCODE_SLEEP
echo "Tela bloqueada às $(date +%T)"
sleep 65
shot 2-teste-1min-tela-bloqueada
adb shell dumpsys notification --noredact > $OUT/notif-1.txt
python3 tool/tap_text.py "funcionou" || true
sleep 5
adb shell input keyevent KEYCODE_SLEEP
# Simula o celular em soneca profunda (Doze), como na gaveta à noite.
adb shell dumpsys battery unplug
adb shell dumpsys deviceidle force-idle
sleep 55
shot 3-dose-tela-bloqueada
python3 tool/tap_text.py "tomei" || true
sleep 5
shot 4-depois-de-tomei
adb shell dumpsys notification --noredact > $OUT/notif-2.txt
adb shell dumpsys deviceidle unforce
adb shell dumpsys battery reset
adb shell dumpsys activity services $PKG > $OUT/servicos-2.txt
adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard
adb shell am start -W -n $PKG/.MainActivity
sleep 6
shot 5-app-depois
alarmes() { adb shell dumpsys alarm | grep -c "br.com.meuremedio.meu_remedio" ; }
# --- Fechar pelos recentes (deslizar o card) ---
SIZE=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1); W=${SIZE%x*}; H=${SIZE#*x}
adb shell input keyevent KEYCODE_APP_SWITCH
sleep 3
shot 6-recentes
adb shell input swipe $((W/2)) $((H/2)) $((W/2)) $((H/12)) 250
sleep 4
shot 7-depois-de-deslizar
adb shell input keyevent KEYCODE_HOME
sleep 3
echo "ALARMES depois de deslizar: $(alarmes)"
adb shell pidof $PKG && echo "PROCESSO vivo depois de deslizar" || echo "PROCESSO morto depois de deslizar"
adb shell dumpsys activity services $PKG > $OUT/servicos-3.txt
# --- Forçar parada (o que alguns fabricantes fazem ao limpar) ---
echo "ALARMES antes de forçar parada: $(alarmes)"
adb shell am force-stop $PKG
sleep 2
echo "ALARMES depois de forçar parada: $(alarmes)"
adb shell am start -W -n $PKG/.MainActivity
sleep 15
echo "ALARMES depois de reabrir: $(alarmes)"
shot 8-reaberto
adb logcat -d > $OUT/logcat.txt
echo "===== AUTOTEST ====="; grep -E "AUTOTEST|Falha" $OUT/logcat.txt | head -40
echo "===== MOTOR NATIVO ====="; grep -E "MeuRemedioAlarme" $OUT/logcat.txt | head -40
echo "===== PROTECAO ====="; grep -E "GuardianService|isForeground" $OUT/servicos-1.txt $OUT/servicos-2.txt $OUT/servicos-3.txt | grep -v infoAllow | head -10
echo "===== SAUDE ====="; grep -E "AUTOTEST saude|apagados|encerrado à força|conferência|removido dos recentes" $OUT/logcat.txt | head -10
echo "===== ERROS ====="; grep -iE "FATAL|AndroidRuntime|E/flutter|dexterous" $OUT/logcat.txt | head -40
echo "===== NOTIFICACOES 1 ====="; grep -E "pkg=$PKG|android.title=" $OUT/notif-1.txt | head -20
echo "===== NOTIFICACOES 2 ====="; grep -E "pkg=$PKG|android.title=" $OUT/notif-2.txt | head -20
exit 0
