#!/bin/sh
# Starts Protopilot. It opens its own window; closing that one ends it.
cd "$(dirname "$0")" || exit 1
find_python() {
  for p in python3 python3.14 python3.13 python3.12 python3.11 python3.10 python3.9 python /opt/homebrew/bin/python3 /usr/local/bin/python3 /Library/Frameworks/Python.framework/Versions/Current/bin/python3; do
    if command -v "$p" >/dev/null 2>&1 && "$p" -c 'import sys; sys.exit(sys.version_info < (3, 9))' 2>/dev/null; then return 0; fi
  done
  return 1
}
if find_python; then exec "$p" protopilot_app.py "$@"; fi
if [ ! -t 1 ]; then      # by double click: no terminal to read
  t="Protopilot runs on Python 3.9 or newer, which is not on this computer yet. Install the package python3 of your system, then start this again."
  echo "$t"
  zenity --error --title=Protopilot --text="$t" 2>/dev/null || kdialog --title Protopilot --error "$t" 2>/dev/null || xmessage "$t" 2>/dev/null || notify-send Protopilot "$t" 2>/dev/null
  exit 1
fi
echo
echo "Protopilot runs on Python 3.9 or newer, which is free and not on this computer yet."
if [ "$(uname)" = Darwin ]; then
  if command -v brew >/dev/null 2>&1; then
    printf "Shall Homebrew install it now? [y/N] "; read -r a
    case "$a" in [yY]*) brew install python && find_python && exec "$p" protopilot_app.py "$@";; esac
  fi
  echo "Get it here, install it, then start this again: https://www.python.org/downloads/"
else
  echo "Install the package python3 of your system, then start this again."
fi
printf "Press Enter to close. "; read -r _
exit 1
