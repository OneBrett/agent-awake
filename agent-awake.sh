#!/bin/sh
# Keeps the Mac awake with the lid closed: menu toggle on, on AC power, inside the set hours.
DIR="__FLAG_DIR__"
FLAG="$DIR/enabled"
HOURS="$DIR/hours"
WAKE_STATE="${AGENT_AWAKE_WAKE_STATE:-/var/db/agent-awake.wake}"
START=6
END=23

# Root reads a user-owned file: accept only "<0-23> <1-24>", else keep the defaults.
if [ -f "$HOURS" ] && [ ! -L "$HOURS" ]; then
  line=$(head -c 16 "$HOURS")
  case "$line" in
    *[!0-9\ ]*) ;;
    *)
      set -- $line
      if [ $# -eq 2 ] && [ "$1" -ge 0 ] && [ "$1" -le 23 ] && [ "$2" -ge 1 ] && [ "$2" -le 24 ]; then
        START=$(expr "$1" + 0)
        END=$(expr "$2" + 0)
      fi
      ;;
  esac
fi

hour=$(expr "$(date +%H)" + 0)
if [ "$START" -eq "$END" ] || { [ "$START" -eq 0 ] && [ "$END" -eq 24 ]; }; then
  in_hours=1
elif [ "$START" -lt "$END" ]; then
  [ "$hour" -ge "$START" ] && [ "$hour" -lt "$END" ] && in_hours=1 || in_hours=0
else
  [ "$hour" -ge "$START" ] || [ "$hour" -lt "$END" ] && in_hours=1 || in_hours=0
fi

# The daily wake follows the toggle, so an off toggle never wakes the Mac.
[ -e "$FLAG" ] && wake_want=$START || wake_want=off
if [ "$(cat "$WAKE_STATE" 2>/dev/null)" != "$wake_want" ]; then
  if [ "$wake_want" = off ]; then
    pmset repeat cancel && echo off > "$WAKE_STATE" && logger -t agent-awake "daily wake cleared"
  elif pmset repeat wakeorpoweron MTWRFSU "$(printf '%02d' "$START"):00:00"; then
    echo "$START" > "$WAKE_STATE"
    logger -t agent-awake "daily wake set to $START:00"
  fi
fi

want=0
if [ -e "$FLAG" ] && [ "$in_hours" = 1 ] && pmset -g batt | head -1 | grep -q "AC Power"; then
  want=1
fi

if pmset -g | grep -Eq '^[[:space:]]*SleepDisabled[[:space:]]+1'; then have=1; else have=0; fi
[ "$want" = "$have" ] && exit 0

pmset -a disablesleep "$want"
logger -t agent-awake "disablesleep $have -> $want"

if [ "$want" = 0 ]; then
  sleep 2
  # Sleep only if macOS itself sleeps on lid close, so an external display keeps the Mac on.
  state=$(ioreg -r -k AppleClamshellState -d 4)
  if echo "$state" | grep -q '"AppleClamshellState" = Yes' \
     && echo "$state" | grep -q '"AppleClamshellCausesSleep" = Yes'; then
    pmset sleepnow
  fi
fi
