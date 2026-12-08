#!/bin/sh
# Root part: removes the LaunchDaemon and restores normal sleep. Run with sudo.
launchctl bootout system/local.agent-awake 2>/dev/null
rm -f /Library/LaunchDaemons/local.agent-awake.plist /usr/local/sbin/agent-awake.sh /var/db/agent-awake.wake
pmset -a disablesleep 0
pmset repeat cancel
pmset -a autorestart 0
echo removed
