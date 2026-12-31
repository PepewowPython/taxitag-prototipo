#!/usr/bin/env bash
# Comprueba el APK de la demostración en el emulador conectado, sin red: entra como conductora, anota en su cuaderno, cierra la app y
# revisa que siga ahí; luego simula que no hay señal. Maneja la app desde afuera, como lo haría una persona.
# Uso: ./scripts/probar-demo.sh ruta/al.apk
set -euo pipefail
APP=co.taxitag.taxitag.demo
ADB=(adb -e)
SALIDA=emulador
mkdir -p "$SALIDA"

pantalla() { "${ADB[@]}" shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1 && "${ADB[@]}" shell cat /sdcard/u.xml | sed 's:>:>\n:g' > "$SALIDA/pantalla.xml"; }
foto() { "${ADB[@]}" exec-out screencap -p > "$SALIDA/$1.png"; }
fallar() { echo "FALLA: $1"; foto falla || true; grep -o 'content-desc="[^"]\+"\|text="[^"]\+"' "$SALIDA/pantalla.xml" | head -40; "${ADB[@]}" logcat -d | grep -a 'FATAL\|AndroidRuntime\|flutter ' | tail -40; exit 1; }
ver() { # texto
  for _ in $(seq 40); do pantalla && grep -q "$1" "$SALIDA/pantalla.xml" && return; sleep 1; done
  fallar "no apareció \"$1\""
}
tocar() { # texto
  ver "$1"
  sleep 1; pantalla || true
  local b; b=$(grep "$1" "$SALIDA/pantalla.xml" | grep -o 'bounds="[^"]*"' | tail -1 | grep -o '[0-9]\+' | tr '\n' ' ')
  read -r x1 y1 x2 y2 <<< "$b"
  "${ADB[@]}" shell input tap $(((x1 + x2) / 2)) $(((y1 + y2) / 2))
}
# Desliza la pantalla hasta que aparezca: en una baja, lo de abajo no está a la vista.
bajar_hasta() {
  local ancho alto; read -r ancho alto <<< "$("${ADB[@]}" shell wm size | tail -1 | grep -o '[0-9]\+' | tr '\n' ' ')"
  for _ in $(seq 8); do
    pantalla && grep -q "$1" "$SALIDA/pantalla.xml" && return
    "${ADB[@]}" shell input swipe $((ancho / 2)) $((alto * 65 / 100)) $((ancho / 2)) $((alto * 35 / 100)) 400; sleep 1
  done
  fallar "no apareció \"$1\""
}
abrir() { "${ADB[@]}" shell am start -W -n "$APP/co.taxitag.taxitag.MainActivity" >/dev/null; }
cerrar_teclado() { if "${ADB[@]}" shell dumpsys input_method | grep -q 'mInputShown=true'; then "${ADB[@]}" shell input keyevent 4; sleep 1; fi; }

"${ADB[@]}" uninstall "$APP" >/dev/null 2>&1 || true
"${ADB[@]}" install -g "$1"
"${ADB[@]}" shell pm grant com.android.inputmethod.latin android.permission.READ_CONTACTS || true
"${ADB[@]}" shell svc wifi disable; "${ADB[@]}" shell svc data disable
# Un emulador lento avisa que "System UI" no responde y tapa la app. Si la que falla es la app, el texto esperado no aparece.
"${ADB[@]}" shell settings put global hide_error_dialogs 1
"${ADB[@]}" shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null 2>&1 || true
"${ADB[@]}" logcat -c || true
abrir
ver 'Con quién quiere entrar'; foto 1-elegir
tocar 'Conductora'
ver 'Demostración, datos inventados'; ver 'Recogido'; foto 2-mi-turno
bajar_hasta 'Recogí'; tocar 'Recogí'
ver 'Guardar'; sleep 2
"${ADB[@]}" shell input text 33000; sleep 1
cerrar_teclado
tocar 'content-desc="Guardar"'
ver '178.000'; foto 3-anotado # 145.000 que traía más 33.000
"${ADB[@]}" shell am force-stop "$APP"; sleep 1
abrir
ver '178.000'; foto 4-otra-vez
tocar 'Opciones de la demostración'; tocar 'Simular que no hay señal'
ver 'Sin señal'
bajar_hasta 'Gasté'; tocar 'Gasté'; ver 'Guardar'; sleep 2
"${ADB[@]}" shell input text 5000; sleep 1
cerrar_teclado
tocar 'content-desc="Guardar"'
ver '1 por enviar'; foto 5-sin-senal
tocar 'Opciones de la demostración'; tocar 'Volver a tener señal'
for _ in $(seq 20); do pantalla && ! grep -q 'por enviar' "$SALIDA/pantalla.xml" && break; sleep 1; done
! grep -q 'por enviar' "$SALIDA/pantalla.xml" || fallar 'lo guardado sin señal no se envió al volver'
tocar 'Opciones de la demostración'; tocar 'Cambiar de persona'
tocar 'Dueña'
ver 'Mis taxis'; bajar_hasta 'ZZA 104'; foto 6-duena
tocar 'Mis taxis'; ver 'ZZA'; bajar_hasta 'Parado'; foto 7-mis-taxis
tocar 'Quién debe'; ver 'Le deben'; bajar_hasta 'Julián Ossa'; foto 8-quien-debe
echo 'Todo pasó.'
