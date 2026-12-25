# Battery Low Notifier

A small battery-low notifier for Void Linux on X11/i3, split into two parts:

- **Detection:** a FASM program that reads the battery and mains state and decides when to alert.
- **Delivery:** a shell helper that displays an `i3-nagbar` warning.

The notification UI is deliberately kept out of the assembly program. The FASM program only finds the battery percentage, enforces the threshold, and invokes the helper.

## Behavior

- Reads `/sys/class/power_supply/BAT0/capacity` and `/sys/class/power_supply/AC0/online`.
- Polls every 60 seconds.
- Alerts when the battery is below 20% **and** the charger is unplugged.
- Alerts once per low-battery episode.
- Re-arms once the charger is connected or the battery is back at/above the threshold.
- The warning bar remains visible until dismissed. The monitor waits for the bar to close, then resumes polling.

Threshold and poll interval are constants at the top of `battery.asm`:

```fasm
LOW_THRESHOLD equ 20
POLL_SECONDS equ 60
```

## Requirements

- x86-64 Linux
- FASM
- i3 with X11
- `i3-nagbar`
- `pgrep`
- A battery at `/sys/class/power_supply/BAT0` and mains supply at `/sys/class/power_supply/AC0`

The current project was developed for a Void Linux laptop using i3. If your power-supply names differ, update `sys_battery_path` and `ac_path` in `battery.asm`.

## Files

| File | Purpose |
| --- | --- |
| `battery.asm` | FASM source for the monitor |
| `battery` | Compiled monitor (generated; not tracked) |
| `notify-battery` | Shell helper that runs `i3-nagbar` |
| `start-battery` | Launcher that prevents duplicate monitor processes |
| `README.md` | This file |

## Build

```sh
fasm battery.asm battery
```

This creates the `battery` executable in the project directory.

## Installation

Clone the repository and build the monitor:

```sh
git clone git@github.com:dsaleh01/battery-low-void-laptop.git
cd battery-low-void-laptop
fasm battery.asm battery
```

The absolute paths in this project are written for the original setup:

- `notify_path` in `battery.asm` points to the helper.
- `start-battery` points to the compiled monitor.
- The i3 `exec_always` line points to `start-battery`.

Update those paths if you clone the repository somewhere else.

Make sure the helper and launcher are executable:

```sh
chmod +x notify-battery start-battery
```

Add the launcher to your i3 configuration, near the other `exec` lines:

```text
exec_always --no-startup-id /path/to/battery-low-void-laptop/start-battery
```

Then restart i3:

```sh
i3-msg restart
```

`i3-msg reload` re-reads the configuration, but it does not execute `exec` or `exec_always` lines. Use an i3 restart (or log out and back in) to start the monitor. The regular `exec` lines are skipped during an in-place restart, which is why this monitor is started with `exec_always`.

Check that the monitor is running:

```sh
pgrep -a -x battery
```

You should see exactly one process. The launcher's `pgrep` guard prevents duplicate monitors on i3 restarts or repeated launcher runs.

## Testing the alert

Normally an alert starts below 20% while unplugged. To test without draining the battery, temporarily raise the threshold:

```fasm
LOW_THRESHOLD equ 101
```

Then stop the running monitor, rebuild, and restart it as described below. With the charger unplugged, the warning bar should appear immediately with the current capacity. Restore `LOW_THRESHOLD equ 20` and repeat the update process afterward.

## Updating

The autostarted monitor is a running process using the current `battery` binary. Editing `battery.asm` does not change that process, and overwriting a running executable fails with `error: write failed.` from FASM.

To change the threshold, poll interval, or assembly logic:

1. Dismiss any warning bar that is currently open.
2. Stop the monitor:

   ```sh
   pkill -x battery
   ```

3. Rebuild:

   ```sh
   fasm battery.asm battery
   ```

4. Restart it through the i3 autostart:

   ```sh
   i3-msg restart
   ```

Because the i3 line uses `exec_always` and the launcher checks for an existing process, an i3 restart starts exactly one new monitor. An i3 reload does not run autostart lines, so it will not start the monitor if it has been stopped.

Changing only the notification text or delivery mechanism means editing `notify-battery`; no rebuild or monitor restart is required. Existing monitors invoke that script when the next alert fires.

Most i3 configuration changes take effect with a reload. If you add or change an `exec` or `exec_always` line, however, you need an i3 restart (or a new login) for it to be executed. If a monitor is already running, the launcher guard prevents the restart from creating a duplicate.

## How it works

1. The monitor opens and reads the battery capacity as ASCII.
2. It parses the digits into an integer.
3. It reads the AC-online state.
4. If capacity is below the threshold and the AC state is `0`, it forks a child.
5. The child `execve`s `notify-battery` with the capacity as its first argument and the current environment so the helper can reach the X display.
6. The parent waits for the warning bar to close and then continues polling.
7. A one-byte `notified` flag suppresses repeat alerts until the charger is connected or the battery recovers above the threshold.

Failed `open`, `read`, or parsing operations skip the current check and retry after the poll interval; they are not treated as a low battery.

## Notes and limitations

- This is specific to X11/i3 and `i3-nagbar`; it is not a Wayland/desktop-notification implementation.
- The power-supply paths and helper paths are hardcoded.
- A `fork` failure is not explicitly handled.
- If you change the helper path in `battery.asm`, remember to rebuild and restart the monitor.
