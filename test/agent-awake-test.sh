#!/bin/sh
# Runs agent-awake.sh against stub pmset/ioreg/date so no real power setting changes.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/flag"
sed "s|__FLAG_DIR__|$work/flag|" "$root/agent-awake.sh" > "$work/agent-awake.sh"

cat > "$work/bin/pmset" <<'STUB'
#!/bin/sh
case "$*" in
  "-g batt") echo "Now drawing from '$POWER'" ;;
  "-g") echo " SleepDisabled		$(cat "$STATE")" ;;
  "-a disablesleep "*) echo "$3" > "$STATE"; echo "disablesleep $3" >> "$CALLS" ;;
  "sleepnow") echo "sleepnow" >> "$CALLS" ;;
  "repeat cancel") echo "repeat cancel" >> "$CALLS" ;;
  "repeat "*) echo "repeat $4" >> "$CALLS" ;;
esac
STUB
cat > "$work/bin/ioreg" <<'STUB'
#!/bin/sh
echo "  |   \"AppleClamshellCausesSleep\" = $CAUSES"
echo "  |   \"AppleClamshellState\" = $LID"
STUB
printf '#!/bin/sh\necho "$HOUR"\n' > "$work/bin/date"
printf '#!/bin/sh\n' > "$work/bin/logger"
printf '#!/bin/sh\n' > "$work/bin/sleep"
chmod +x "$work/bin/"*

fails=0
# check <name> <flag on|off> <AC Power|Battery Power> <hour> <state before> <lid> <causes> <expected calls>
check() {
  [ "$2" = on ] && touch "$work/flag/enabled" || rm -f "$work/flag/enabled"
  echo "$5" > "$work/state"; : > "$work/calls"
  [ -f "$work/wake" ] || echo 6 > "$work/wake"
  PATH="$work/bin:$PATH" POWER="$3" HOUR="$4" LID="$6" CAUSES="$7" \
    STATE="$work/state" CALLS="$work/calls" AGENT_AWAKE_WAKE_STATE="$work/wake" \
    sh "$work/agent-awake.sh"
  got=$(tr '\n' ';' < "$work/calls")
  if [ "$got" = "$8" ]; then echo "ok   $1"; else echo "FAIL $1: want '$8' got '$got'"; fails=$((fails + 1)); fi
}

check "on, AC, 14h turns awake on"        on  "AC Power"      14 0 No  No  "disablesleep 1;"
check "already awake does nothing"        on  "AC Power"      14 1 No  No  ""
check "06h is inside the window"          on  "AC Power"      06 0 No  No  "disablesleep 1;"
check "05h is outside the window"         on  "AC Power"      05 0 No  No  ""
check "09h parses as decimal"          on  "AC Power"      09 0 No  No  "disablesleep 1;"
check "22h is inside the window"          on  "AC Power"      22 0 No  No  "disablesleep 1;"
check "23h turns awake off"               on  "AC Power"      23 1 No  No  "disablesleep 0;"
check "battery turns awake off"           on  "Battery Power" 14 1 No  No  "disablesleep 0;"
check "flag off clears wake, awake off"   off "AC Power"      14 1 No  No  "repeat cancel;disablesleep 0;"
check "off with lid closed forces sleep"  off "AC Power"      14 1 Yes Yes "disablesleep 0;sleepnow;"
check "external display blocks sleep"     off "AC Power"      14 1 Yes No  "disablesleep 0;"
check "off at night sets no wake"         off "AC Power"      02 0 No  No  ""

# hours <file content>: the next check uses this schedule. Missing file means 06-23.
hours() { printf '%s\n' "$1" > "$work/flag/hours"; }

hours "6 23"
check "flag on again restores the wake"   on  "AC Power"      05 0 No  No  "repeat 06:00:00;"
hours "22 6"
rm -f "$work/wake"
check "overnight 22-06 at 02h, wake moves" on "AC Power"      02 0 No  No  "repeat 22:00:00;disablesleep 1;"
check "overnight 22-06 at 12h is outside" on  "AC Power"      12 1 No  No  "disablesleep 0;"
hours "0 24"
check "all day at 03h"                    on  "AC Power"      03 0 No  No  "repeat 00:00:00;disablesleep 1;"
hours "9 17; touch /tmp/x"
check "bad content falls back to 06-23"   on  "AC Power"      07 0 No  No  "repeat 06:00:00;disablesleep 1;"
hours "30 99"
check "out of range falls back to 06-23"  on  "AC Power"      05 1 No  No  "disablesleep 0;"
ln -sf /etc/hosts "$work/flag/hours.link"; rm -f "$work/flag/hours"; mv "$work/flag/hours.link" "$work/flag/hours"
check "symlinked file is ignored"         on  "AC Power"      07 0 No  No  "disablesleep 1;"

[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
