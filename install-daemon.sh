#!/bin/sh
# Root part: installs the awake script and its LaunchDaemon. Run with sudo.
set -eu
[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
user=${1:-${SUDO_USER:-}}
[ -n "$user" ] || { echo "usage: install-daemon.sh <user>" >&2; exit 1; }
home=$(dscl . -read "/Users/$user" NFSHomeDirectory | awk '{print $2}')
flag_dir="$home/Library/Application Support/AgentAwake"
src=$(cd "$(dirname "$0")" && pwd)

# Root must not chown inside the user's home: a planted symlink would hand a system dir to the user.
[ -L "$flag_dir" ] && { echo "refusing: $flag_dir is a symlink" >&2; exit 1; }
sudo -u "$user" mkdir -p "$flag_dir"
install -d -o root -g wheel /usr/local/sbin
sed "s|__FLAG_DIR__|$flag_dir|" "$src/agent-awake.sh" > /usr/local/sbin/agent-awake.sh
chown root:wheel /usr/local/sbin/agent-awake.sh && chmod 755 /usr/local/sbin/agent-awake.sh
sed "s|__FLAG_DIR__|$flag_dir|" "$src/local.agent-awake.plist" > /Library/LaunchDaemons/local.agent-awake.plist
chown root:wheel /Library/LaunchDaemons/local.agent-awake.plist && chmod 644 /Library/LaunchDaemons/local.agent-awake.plist
plutil -lint /Library/LaunchDaemons/local.agent-awake.plist

launchctl bootout system/local.agent-awake 2>/dev/null || true
launchctl bootstrap system /Library/LaunchDaemons/local.agent-awake.plist

pmset repeat wakeorpoweron MTWRFSU 06:00:00
pmset -a autorestart 1
echo installed
