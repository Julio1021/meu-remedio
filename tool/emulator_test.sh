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
sleep 55
shot 3-dose-tela-bloqueada
python3 tool/tap_text.py "tomei" || true
sleep 5
shot 4-depois-de-tomei
adb shell dumpsys notification --noredact > $OUT/notif-2.txt
adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard
adb shell am start -W -n $PKG/.MainActivity
sleep 6
shot 5-app-depois
adb logcat -d > $OUT/logcat.txt
echo "===== AUTOTEST ====="; grep -E "AUTOTEST|Falha" $OUT/logcat.txt | head -40
echo "===== MOTOR NATIVO ====="; grep -E "MeuRemedioAlarme" $OUT/logcat.txt | head -40
echo "===== ERROS ====="; grep -iE "FATAL|AndroidRuntime|E/flutter|dexterous" $OUT/logcat.txt | head -40
echo "===== NOTIFICACOES 1 ====="; grep -E "pkg=$PKG|android.title=" $OUT/notif-1.txt | head -20
echo "===== NOTIFICACOES 2 ====="; grep -E "pkg=$PKG|android.title=" $OUT/notif-2.txt | head -20
exit 0
