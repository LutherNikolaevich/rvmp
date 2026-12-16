# Rvmp

A small macOS terminal app for habit timers:

- **Eye break** — the 20-20-20 rule. Every 20 minutes, look 20 feet away for 20 seconds.
- **Water** — a sip reminder every 45 minutes.
- **Pomodoro** — 25 minute focus, 5 minute short break, and a 15 minute long break after every 4 completed focus sessions. The next phase can start automatically or wait to be resumed.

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
rvmp start                  # start the background daemon
rvmp status                 # print the current countdown line
rvmp pause                  # freeze all running timers
rvmp resume                 # resume paused timers
rvmp snooze [minutes]       # push enabled timers back by minutes (1–1440, default 10)
rvmp stop                   # exit the daemon and remove its pid file and socket
```

`rvmp status` prints one line such as:

```text
eye 19:42   water 44:12   pomodoro focus 24:50
```

Disabled timers are omitted, and `  [paused]` is appended when no timer is running.

`rvmp start --foreground` runs the same session in the foreground and draws the status line in place on the terminal. Press `rvmp stop` from another terminal to exit cleanly.

## Configuration

On first run, `rvmp` creates `~/.config/rvmp/config.json` with these defaults:

```json
{
  "autoStartNextPhase": false,
  "eyeEnabled": true,
  "eyeInterval": 1200,
  "focusLength": 1500,
  "longBreakEvery": 4,
  "longBreakLength": 900,
  "notificationSound": true,
  "pomodoroEnabled": true,
  "shortBreakLength": 300,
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
| `pomodoroEnabled` | `true` | Enable the pomodoro timer |
| `focusLength` | `1500` | Focus phase length in seconds (25 minutes) |
| `shortBreakLength` | `300` | Short break length in seconds (5 minutes) |
| `longBreakLength` | `900` | Long break length in seconds (15 minutes) |
| `longBreakEvery` | `4` | Completed focus sessions between long breaks |
| `autoStartNextPhase` | `false` | Start the next pomodoro phase automatically |
| `notificationSound` | `true` | Print the terminal bell with notifications |

Changes take effect the next time the daemon starts.

## Files and notifications

- Config: `~/.config/rvmp/config.json`
- Pid file: `~/Library/Application Support/rvmp/rvmp.pid`
- Control socket: `~/Library/Application Support/rvmp/control.sock`
- Log: `~/Library/Logs/rvmp.log`

Notifications are shown with `/usr/bin/osascript -e 'display notification "BODY" with title "TITLE"'` in a detached process so the timer loop is never blocked. There is no app bundle; macOS attributes the notification to Script Editor, and the first notification may require allowing notifications from osascript. When `notificationSound` is true, `rvmp` also prints the terminal bell.

When the screen locks or the machine sleeps, running timers pause automatically. On unlock or wake, only the timers that were running resume, without counting the paused time.

## Launch at login

Install the binary, then create a LaunchAgent from the template in `scripts/com.mcvoid.rvmp.plist`:

```sh
mkdir -p ~/Library/LaunchAgents ~/Library/Logs
sed -e "s|__BIN_PATH__|$HOME/.local/bin/rvmp|g" -e "s|\$HOME|$HOME|g" scripts/com.mcvoid.rvmp.plist > ~/Library/LaunchAgents/com.mcvoid.rvmp.plist
launchctl load ~/Library/LaunchAgents/com.mcvoid.rvmp.plist
```

Unload it with:

```sh
launchctl unload ~/Library/LaunchAgents/com.mcvoid.rvmp.plist
rm ~/Library/LaunchAgents/com.mcvoid.rvmp.plist
```

The agent runs `__BIN_PATH__ start --foreground --daemon` with `RunAtLoad` enabled, `KeepAlive` disabled, and stdout/stderr appended to `~/Library/Logs/rvmp.log`.

## Architecture

- `Sources/RvmpCore/` — pure Foundation logic with no AppKit or SwiftUI. `Models.swift` holds habits, pomodoro phases, events, timer state, configuration, and countdown formatting. `Engine.swift` is a value-type state machine that receives absolute dates through `tick(now:)` and returns due events.
- `Sources/rvmp/` — the command-line shell: `Config.swift` loads and saves JSON settings, `Session.swift` owns the engine and 1 second timer loop plus system pause/resume observers, `ControlServer.swift` serves the Unix socket protocol, `Notifier.swift` sends osascript notifications, and `main.swift` handles commands and daemonizing.
- `Tests/RvmpCoreTests/` — XCTest coverage for the engine and symbols.
