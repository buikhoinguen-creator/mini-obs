#!/bin/bash
# Mini-OBS: один скрипт. Двойной клик -> репозиторий на рабочем столе открыт, окно записи запущено.
# Homebrew не нужен: готовый ffmpeg скачивается сам.
REPO_URL="https://github.com/buikhoinguen-creator/mini-obs.git"
DEST="$HOME/Desktop/mini-obs"
BIN="$HOME/.mini-obs/bin"
FFMPEG_URLS=(
  "https://evermeet.cx/ffmpeg/ffmpeg-9.1.zip"
  "https://evermeet.cx/ffmpeg/getrelease/ffmpeg/zip"
  "https://evermeet.cx/ffmpeg/getrelease/zip"
)

pause() { echo; read -n 1 -s -r -p "Нажмите любую клавишу, чтобы закрыть..."; }
fail()  { echo; echo "ОШИБКА: $1"; pause; exit 1; }

command -v git >/dev/null || { xcode-select --install 2>/dev/null; fail "нет git. Установите Command Line Tools в появившемся окне и запустите скрипт снова."; }

# ffmpeg: свой, если уже стоит, иначе скачиваем готовую сборку
FFMPEG="$(command -v ffmpeg)"
if [ -z "$FFMPEG" ]; then
  FFMPEG="$BIN/ffmpeg"
  if [ ! -x "$FFMPEG" ]; then
    echo "Скачиваю ffmpeg (несколько десятков МБ)..."
    mkdir -p "$BIN"
    TMP="$(mktemp -d)"
    OK=""
    for u in "${FFMPEG_URLS[@]}"; do
      if curl -fL --progress-bar "$u" -o "$TMP/ffmpeg.zip" && unzip -oq "$TMP/ffmpeg.zip" -d "$BIN" 2>/dev/null && [ -f "$BIN/ffmpeg" ]; then OK=1; break; fi
    done
    rm -rf "$TMP"
    [ -n "$OK" ] || fail "не удалось скачать ffmpeg. Проверьте интернет и запустите скрипт ещё раз."
    chmod +x "$BIN/ffmpeg"
    xattr -dr com.apple.quarantine "$BIN/ffmpeg" 2>/dev/null
  fi
  if ! "$FFMPEG" -version >/dev/null 2>&1; then
    [ "$(uname -m)" = "arm64" ] && softwareupdate --install-rosetta --agree-to-license >/dev/null 2>&1
    "$FFMPEG" -version >/dev/null 2>&1 || fail "скачанный ffmpeg не запускается на этом Mac."
  fi
fi
export FFMPEG

if [ -d "$DEST/.git" ]; then
  git -C "$DEST" pull --ff-only -q || fail "не удалось обновить репозиторий"
else
  git clone "$REPO_URL" "$DEST" || fail "не удалось скачать репозиторий."
fi

[ -f "$DEST/app/record.sh" ] || fail "в репозитории нет app/record.sh."

open "$DEST"                       # показать репозиторий на рабочем столе
bash "$DEST/app/record.sh" || fail "запись завершилась с ошибкой (см. текст выше)"
