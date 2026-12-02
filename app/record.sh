#!/bin/bash
# Mini-OBS: запись экрана / камеры. Окна рисует сама macOS (osascript), Python и Homebrew не нужны.
# Запись идёт только пока открыто окно "Идёт запись" и заканчивается по кнопке "Остановить".

FFMPEG="${FFMPEG:-$(command -v ffmpeg)}"
[ -x "$FFMPEG" ] || { echo "ffmpeg не найден"; exit 1; }

OUT_DIR="$HOME/Desktop/Recordings"
mkdir -p "$OUT_DIR"

alert() {
  osascript -e 'on run argv' -e 'display alert "Mini-OBS" message (item 1 of argv)' -e 'end run' "$1" >/dev/null 2>&1
}

MODE=$(osascript -e 'choose from list {"Экран", "Камера", "Экран + камера (картинка в картинке)"} with title "Mini-OBS" with prompt "Что записывать?" default items {"Экран"}')
[ -z "$MODE" ] || [ "$MODE" = "false" ] && exit 0

SOUND=$(osascript -e 'choose from list {"Без звука", "Со звуком (микрофон)"} with title "Mini-OBS" with prompt "Звук:" default items {"Без звука"}')
[ -z "$SOUND" ] || [ "$SOUND" = "false" ] && exit 0

# Список устройств, которые видит ffmpeg
LIST=$("$FFMPEG" -hide_banner -f avfoundation -list_devices true -i "" 2>&1)
VIDEO=$(printf '%s\n' "$LIST" | awk '/video devices/{s=1;next} /audio devices/{s=2;next} s==1' | sed -nE 's/.*\] \[([0-9]+)\] (.*)/\1|\2/p')
AUDIO=$(printf '%s\n' "$LIST" | awk '/video devices/{s=1;next} /audio devices/{s=2;next} s==2' | sed -nE 's/.*\] \[([0-9]+)\] (.*)/\1|\2/p')
SCREEN_IDX=$(printf '%s\n' "$VIDEO" | grep -i 'capture screen' | head -1 | cut -d'|' -f1)
CAM_IDX=$(printf '%s\n' "$VIDEO" | grep -vi 'capture screen' | head -1 | cut -d'|' -f1)
MIC_IDX=$(printf '%s\n' "$AUDIO" | head -1 | cut -d'|' -f1)

AUD=none
[ "$SOUND" = "Со звуком (микрофон)" ] && [ -n "$MIC_IDX" ] && AUD="$MIC_IDX"

STAMP=$(date +%Y-%m-%d_%H-%M-%S)
OUT="$OUT_DIR/recording_$STAMP.mp4"
LOG="$(mktemp -t miniobs).log"

EVEN="scale=trunc(iw/2)*2:trunc(ih/2)*2"
ENC=(-c:v libx264 -preset veryfast -pix_fmt yuv420p)
[ "$AUD" != none ] && ENC+=(-c:a aac)

case "$MODE" in
  "Экран")
    [ -n "$SCREEN_IDX" ] || { alert "Экран не найден. Разрешите запись экрана для Terminal: System Settings, Privacy and Security."; exit 1; }
    ARGS=(-f avfoundation -capture_cursor 1 -framerate 30 -i "$SCREEN_IDX:$AUD" -vf "$EVEN") ;;
  "Камера")
    [ -n "$CAM_IDX" ] || { alert "Камера не найдена."; exit 1; }
    ARGS=(-f avfoundation -framerate 30 -i "$CAM_IDX:$AUD" -vf "$EVEN") ;;
  *)
    { [ -n "$SCREEN_IDX" ] && [ -n "$CAM_IDX" ]; } || { alert "Не найден экран или камера."; exit 1; }
    ARGS=(-f avfoundation -capture_cursor 1 -framerate 30 -i "$SCREEN_IDX:none"
          -f avfoundation -framerate 30 -i "$CAM_IDX:$AUD"
          -filter_complex "[1:v]scale=320:-1[cam];[0:v][cam]overlay=W-w-20:H-h-20,$EVEN[v]" -map "[v]")
    [ "$AUD" != none ] && ARGS+=(-map 1:a) ;;
esac

"$FFMPEG" -hide_banner -y "${ARGS[@]}" "${ENC[@]}" "$OUT" </dev/null >"$LOG" 2>&1 &
PID=$!
sleep 3

if ! kill -0 "$PID" 2>/dev/null; then
  DETAILS=$(tail -n 4 "$LOG" | tr '\n' ' ' | tr '"' "'")
  alert "Не удалось начать запись. Откройте System Settings, Privacy and Security и разрешите Terminal доступ к Screen Recording / Camera / Microphone, затем перезапустите Terminal. Детали: $DETAILS"
  exit 1
fi

osascript -e 'display dialog "Идёт запись. Нажмите Остановить, когда закончите." with title "Mini-OBS" buttons {"Остановить"} default button "Остановить" with icon caution' >/dev/null 2>&1

kill -INT "$PID" 2>/dev/null
wait "$PID" 2>/dev/null

if [ -s "$OUT" ]; then
  open -R "$OUT"
  alert "Запись сохранена: $OUT"
else
  alert "Файл записи пустой. Проверьте разрешения для Terminal."
fi
