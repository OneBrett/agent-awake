# Agent Awake

<img src="assets/AppIcon.png" alt="Agent Awake icon" width="128">

Keeps a MacBook awake with the lid closed, so that remote agents (for example Claude Code through Herdr mobile) stay reachable. A menu bar app turns the rule on and off.

The Mac stays awake only when all of these are true:

- The menu toggle is on.
- The Mac is on AC power.
- The time is inside the schedule (default 06:00 to 23:00).

At other times the Mac sleeps normally. With an external display and the lid closed, the helper does not force sleep.

## Parts

| File | Runs as | Purpose |
|---|---|---|
| `agent-awake.sh` | root, every 60 s and on toggle | Sets `pmset disablesleep` |
| `local.agent-awake.plist` | root LaunchDaemon | Runs the script |
| `AgentAwakeMenu.swift` | user | Menu bar app. Writes the toggle flag |
| `install-daemon.sh` | root | Installs the script and the daemon |
| `make-icon.swift` | user, at build | Draws the app icon |
| `build-app.sh` | user | Builds the app into `~/Applications` and starts it at login |
| `uninstall-daemon.sh` | root | Removes the daemon and restores normal sleep |

The toggle flag is `~/Library/Application Support/AgentAwake/enabled`. The schedule is `~/Library/Application Support/AgentAwake/hours`, with the start and stop hours (for example `6 23`). The app never needs root.

## Schedule

Use **Start at**, **Stop at**, or **All day** in the menu. A start hour after the stop hour gives an overnight schedule, for example 22:00 to 06:00. The helper also moves the daily wake to the start hour. If the file is not valid, the helper uses 06:00 to 23:00.

## Install

```sh
./build-app.sh
sudo ./install-daemon.sh "$(id -un)"
touch "$HOME/Library/Application Support/AgentAwake/enabled"
```

WARNING: macOS blocks root scripts that run from `~/Documents`, `~/Desktop`, or `~/Downloads`. Clone the repo to another folder, or copy the scripts to one, before you run them with `sudo`.

## Agent use

An agent (for example over SSH) can do what the menu does. These commands need no root.

```sh
flag="$HOME/Library/Application Support/AgentAwake/enabled"
touch "$flag"                     # on
rm -f "$flag"                     # off
echo "9 18" > "$HOME/Library/Application Support/AgentAwake/hours"   # 09:00 to 18:00
pmset -g | grep SleepDisabled     # 1 = awake now
```

The helper applies a change within a few seconds. Outside the hours or on battery, `on` has no effect until the conditions are true.

## Test

```sh
./test/agent-awake-test.sh
```

The test runs `agent-awake.sh` with stub `pmset`, `ioreg`, and `date`. It does not change a real power setting.

## Uninstall

```sh
sudo ./uninstall-daemon.sh
launchctl bootout "gui/$(id -u)/local.agent-awake-menu"
rm -rf "$HOME/Applications/Agent Awake.app" "$HOME/Library/LaunchAgents/local.agent-awake-menu.plist"
```

## Limits

- With FileVault on, a person must type the password one time after a restart.
- A closed Mac that cannot sleep gets hot in a bag. Remove the power cable, and the Mac sleeps within 60 seconds.
