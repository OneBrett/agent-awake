#!/bin/sh
# Keeps the Mac awake with the lid closed: menu toggle on, on AC power, 06:00 to 22:59.
FLAG="__FLAG_DIR__/enabled"
START=6
END=23

hour=$(date +%H)
want=0
if [ -e "$FLAG" ] && pmset -g batt | head -1 | grep -q "AC Power" \
   && [ "$hour" -ge "$START" ] && [ "$hour" -lt "$END" ]; then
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
