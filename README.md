# Illium applet collection

Optional, independently installed applets for [Illium](https://github.com/YannickHerrero/illium). This repository does not modify or vendor the Illium engine.

Every applet here runs on Windows alone. The applets that need WSL (herdr, agent orchestrator, Claude usage) live in [illium-wsl](https://github.com/YannickHerrero/illium-wsl).

## Calendar Agenda

[`calendar-agenda/`](calendar-agenda/README.md) adds an independent, read-only monthly
agenda with per-calendar visibility checkboxes and meeting links. Classic Outlook
COM is the first connector; the data contract and cache support multiple connections.
Proton Calendar is not yet implemented. The built-in calendar and date click stay
unchanged. Requires an already configured classic Outlook profile, not Graph or admin rights.

```sh
python3 -B calendar-agenda/install.py --windows-home /mnt/c/Users/<WindowsUser>
```

## Activity Monitor

[`activity-monitor/`](activity-monitor/README.md) combines the CPU and RAM bar modules into a themed Windows dashboard: real resource histories, network/disk rates, local storage and a searchable process table with identity-checked termination. A small native Rust collector runs without admin rights or a permanent service. CPU/RAM continue at a slower cadence while closed; process and I/O enumeration stop.

Build its Windows collector, then use **its separate installer**:

```sh
python3 activity-monitor/install.py --config /mnt/c/Users/<WindowsUser>/.config/illium
```

It backs up `bar.toml`, replaces only CPU/memory entries. See its README for precise metric scopes, measured startup overhead and safe rollback instructions.

## Illigotchi

[`illigotchi/`](illigotchi/README.md) brings [SLcode777's Omagotchi](https://github.com/SLcode777/omagotchi) to Illium as an **entirely silent**, themed pixel-pet room: growth, feeding, mouse scrubbing, cuddles, room play, sleep and generations. A standalone Rust provider saves outside the watched config tree and excludes offline/sleep time. No engine changes or desktop roaming overlay.

Build its Windows provider, then install independently:

```sh
python3 -B illigotchi/install.py --windows-home /mnt/c/Users/<WindowsUser>
```

The installer backs up the bar and places `illigotchi` before the workspaces without replacing existing modules. This position requires an Illium build that honors the workspace group's configured order. See its README for build, care, tests and rollback instructions.

## Dictation

[`dictate/`](dictate/README.md) is a bar switch for the speech model behind Illium's hold-to-talk dictation (`illium-dictate.exe`): it shows whether the model is in memory and loads or unloads it, so its roughly 700 MB only stay resident during sessions where you dictate. PowerShell provider, no data of yours is read.

```sh
python3 -B dictate/install.py --windows-home /mnt/c/Users/<WindowsUser>
```

## Todo

[`todo/`](todo/README.md) is a local task list in the bar: type a task and press Enter, tick it off, delete it, clear the completed ones. The bar icon carries the number still open, and the installer folds it into the drawer when the bar has one. A PowerShell provider owns the list and writes it to a JSON file under `%LOCALAPPDATA%`, outside the watched configuration tree, one whole file at a time. Nothing leaves the machine, and nothing runs between clicks.

```sh
python3 -B todo/install.py --windows-home /mnt/c/Users/<WindowsUser>
```

## Time tracker

[`time-tracker/`](time-tracker/README.md) is a work-session switch in the bar: start and stop working, see the clocks of the places you work between (Tokyo and Paris by default) and today's and this week's (Mon-Fri) totals. Every session is kept locally in a JSON file under `%LOCALAPPDATA%`; a link writes a history page with daily timelines and opens it in the browser. A PowerShell provider beats every minute, so a session left open while the machine sleeps ends at its last heartbeat.

```sh
python3 -B time-tracker/install.py --windows-home /mnt/c/Users/<WindowsUser>
```

## Solaris

[`solaris/`](solaris/README.md) plays [Solaris](https://github.com/YannickHerrero/solaris), the terminal idle game, from the bar: a live energy counter, the sun to click, producers and upgrades to buy. It shares the save of `solaris.exe` on Windows; a lock keeps the applet read-only while the terminal game runs. A native Windows provider built on Solaris's own game code runs every minute and on each action, so the game keeps going while Illium runs.

```sh
cargo xwin build --release --target x86_64-pc-windows-msvc --manifest-path solaris/provider/Cargo.toml
python3 -B solaris/install.py --windows-home /mnt/c/Users/<WindowsUser>
```

## Development

Activity Monitor, Illigotchi and Solaris use Rust 1.89+ to build standalone Windows executables. Calendar Agenda, Dictation, Todo and Time tracker use Windows PowerShell 5.1. All use Slint 1.12.1 views. Keep all generated data and private settings out of Git.

Atomic commits must use `YannickHerrero <yannick.herrero@proton.me>`. No remote or publication is configured automatically.
