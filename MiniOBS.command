#!/bin/bash
# Mini-OBS: один скрипт. Двойной клик -> репозиторий на рабочем столе открыт, приложение запущено.
REPO_URL="https://github.com/buikhoinguen-creator/mini-obs.git"   # <- ваш репозиторий
DEST="$HOME/Desktop/mini-obs"

pause() { echo; read -n 1 -s -r -p "Нажмите любую клавишу, чтобы закрыть..."; }
fail()  { echo; echo "ОШИБКА: $1"; pause; exit 1; }

# Homebrew на Apple Silicon / Intel может быть не в PATH при запуске из Finder
for p in /opt/homebrew/bin /usr/local/bin; do [ -d "$p" ] && PATH="$p:$PATH"; done

case "$REPO_URL" in *YOUR_GITHUB_USERNAME*)
  echo "В скрипте не указан адрес репозитория."
  read -r -p "Вставьте адрес вашего репозитория (https://github.com/логин/mini-obs.git): " REPO_URL
  [ -n "$REPO_URL" ] || fail "адрес репозитория не указан" ;;
esac

command -v git >/dev/null || { xcode-select --install 2>/dev/null; fail "нет git. Установите Command Line Tools в появившемся окне и запустите скрипт снова."; }

if ! command -v ffmpeg >/dev/null; then
  command -v brew >/dev/null || fail "нет ffmpeg и Homebrew. Установите Homebrew с https://brew.sh и запустите скрипт снова."
  echo "Ставлю ffmpeg..."; brew install ffmpeg || fail "не удалось установить ffmpeg"
fi

PY=$(command -v python3) || fail "нет python3. Выполните: brew install python"
if ! "$PY" -c "import tkinter" 2>/dev/null; then
  command -v brew >/dev/null || fail "в Python нет tkinter. Установите Homebrew и выполните: brew install python-tk"
  echo "Ставлю tkinter..."; brew install python-tk || fail "не удалось установить python-tk"
  PY=$(command -v python3)
fi

if [ -d "$DEST/.git" ]; then
  git -C "$DEST" pull --ff-only -q || fail "не удалось обновить репозиторий"
else
  git clone "$REPO_URL" "$DEST" || fail "не удалось скачать репозиторий. Проверьте адрес и что репозиторий публичный."
fi

[ -f "$DEST/app/recorder.py" ] || fail "в репозитории нет app/recorder.py. Загрузите в него содержимое mini-obs.zip."

open "$DEST"                       # показать репозиторий на рабочем столе
"$PY" "$DEST/app/recorder.py" || fail "приложение завершилось с ошибкой (см. текст выше)"
