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
  PATH="$work/bin:$PATH" POWER="$3" HOUR="$4" LID="$6" CAUSES="$7" \
    STATE="$work/state" CALLS="$work/calls" sh "$work/agent-awake.sh"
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
check "flag off turns awake off"          off "AC Power"      14 1 No  No  "disablesleep 0;"
check "off with lid closed forces sleep"  off "AC Power"      14 1 Yes Yes "disablesleep 0;sleepnow;"
check "external display blocks sleep"     off "AC Power"      14 1 Yes No  "disablesleep 0;"

[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
