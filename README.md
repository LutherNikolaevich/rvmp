# Rvmp

A small macOS terminal app for habit timers:

- **Eye break** — the 20-20-20 rule. Every 20 minutes, look 20 feet away for 20 seconds.
- **Water** — a sip reminder every 45 minutes.

No accounts, no network, no telemetry. State and settings stay on the machine.

## Build and install

Requirements: macOS 14 or newer, Xcode command line tools with Swift 6.

```sh
make build      # release build
make test       # run the test suite
make install    # copy the release binary to ~/.local/bin/rvmp
make uninstall  # remove ~/.local/bin/rvmp
make clean      # remove build products
```

Override the install location with `make install PREFIX=/usr/local/bin`.

## Using rvmp

`rvmp start` launches the timer session as a background daemon and prints `rvmp started`. If a daemon is already running it prints `rvmp is already running`. Timers start running from their configured intervals.

```sh
rvmp                        # start the daemon, or print status if it is already running
rvmp start                  # start the background daemon
rvmp status                 # print the current countdown line
rvmp pause                  # freeze all running timers
rvmp resume                 # resume paused timers
rvmp snooze [minutes]       # push enabled timers back by minutes (1–1440, default 10)
rvmp stop                   # exit the daemon and remove its pid file and socket
rvmp restart                # stop and relaunch the daemon, or start it if not running
rvmp enable                 # start rvmp automatically at login
rvmp disable                # stop auto-launch at login and remove its LaunchAgent
```

The same commands accept short flags:

| Flag | Command |
| --- | --- |
| `-s` | `start` |
| `-i` | `status` |
| `-p` | `pause` |
| `-u` | `resume` |
| `-x` | `stop` |
| `-r` | `restart` |
| `-z [minutes]` | `snooze [minutes]` |

`rvmp restart` loads the current config and resets timer countdowns. If no daemon is running, it starts one.

Shell completion for zsh is installed with `make completion`, which copies `scripts/_rvmp` to `~/.zsh/completions/_rvmp`. Add `fpath=(~/.zsh/completions $fpath)` to `~/.zshrc` before `compinit` if it is not already there.

`rvmp status` prints one line such as:

```text
eye 19:42   water 44:12
```

Disabled timers are omitted, and `  [paused]` is appended when no timer is running.

`rvmp start --foreground` runs the same session in the foreground and draws the status line in place on the terminal. Press `rvmp stop` from another terminal to exit cleanly.

## Configuration

On first run, `rvmp` creates `~/.config/rvmp/config.json` with these defaults:

```json
{
  "eyeEnabled": true,
  "eyeInterval": 1200,
  "notificationSound": true,
  "waterEnabled": true,
  "waterInterval": 2700
}
```

| Key | Default | Meaning |
| --- | --- | --- |
| `eyeEnabled` | `true` | Enable the eye break timer |
| `eyeInterval` | `1200` | Eye break interval in seconds (20 minutes) |
| `waterEnabled` | `true` | Enable the water reminder |
| `waterInterval` | `2700` | Water reminder interval in seconds (45 minutes) |
| `notificationSound` | `true` | Print the terminal bell with notifications |

Changes take effect the next time the daemon starts.

## Files and notifications

- Config: `~/.config/rvmp/config.json`
- Pid file: `~/Library/Application Support/rvmp/rvmp.pid`
- Control socket: `~/Library/Application Support/rvmp/control.sock`
- Log: `~/Library/Logs/rvmp.log`
- LaunchAgent: `~/Library/LaunchAgents/com.mcvoid.rvmp.plist` (when enabled with `rvmp enable`)

Notifications are shown with `/usr/bin/osascript -e 'display notification "BODY" with title "TITLE"'` in a detached process so the timer loop is never blocked. There is no app bundle; macOS attributes the notification to Script Editor, and the first notification may require allowing notifications from osascript. When `notificationSound` is true, `rvmp` also prints the terminal bell.

When the screen locks or the machine sleeps, running timers pause automatically. On unlock or wake, only the timers that were running resume, without counting the paused time. If the machine was asleep for more than 30 minutes, those timers reset to their full intervals before resuming.

## Launch at login

Install the binary, then enable the LaunchAgent with the installed executable:

```sh
make install
~/.local/bin/rvmp enable
```

This writes `~/Library/LaunchAgents/com.mcvoid.rvmp.plist` for the label `com.mcvoid.rvmp`, using the absolute path of the running `rvmp` executable, and loads it into your `gui/<uid>` launchd domain with `launchctl bootstrap`. The agent runs that executable with `start --foreground --daemon`, with `RunAtLoad` enabled, `KeepAlive` disabled, and stdout/stderr appended to `~/Library/Logs/rvmp.log`. Because `RunAtLoad` is enabled, launchd starts `rvmp` immediately unless a daemon is already running, and starts it again at each login.

Running `rvmp enable` again is safe. If the agent is already loaded with the current plist, it reports `rvmp auto-launch is already enabled` without restarting `rvmp`. If the executable path or plist changed, it updates the plist and reloads the agent.

Disable auto-launch and remove the plist with:

```sh
~/.local/bin/rvmp disable
```

`rvmp disable` unloads the agent if needed and removes the plist, and is safe to run repeatedly. Unloading a loaded agent can stop a daemon that the agent started, but it does not stop a daemon started manually.

The source template in `scripts/com.mcvoid.rvmp.plist` shows the generated configuration.

## Architecture

- `Sources/RvmpCore/` — pure Foundation logic with no AppKit or SwiftUI. `Models.swift` holds habits, events, timer state, configuration, and countdown formatting. `Engine.swift` is a value-type state machine that receives absolute dates through `tick(now:)` and returns due events. `LaunchAgentPlist.swift` builds the login LaunchAgent plist.
- `Sources/rvmp/` — the command-line shell: `Config.swift` loads and saves JSON settings, `Session.swift` owns the engine and 1 second timer loop plus system pause/resume observers, `ControlServer.swift` serves the Unix socket protocol, `Notifier.swift` sends osascript notifications, `LaunchAgent.swift` manages the launchd agent, and `main.swift` handles commands and daemonizing.
- `Tests/RvmpCoreTests/` — XCTest coverage for the engine and symbols.
