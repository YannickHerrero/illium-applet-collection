# Illium applet collection

Optional, independently installed applets for [Illium](https://github.com/YannickHerrero/illium). This repository does not modify or vendor the Illium engine.

Every applet here runs on Windows alone. The applets that need WSL (herdr, agent orchestrator) live in [illium-wsl](https://github.com/YannickHerrero/illium-wsl).

## Install

From this folder, on Windows (no WSL, Python or administrator rights needed):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 <applet>
```

The installer copies the applet to `%USERPROFILE%\.config\illium\applets\` (or `ILLIUM_CONFIG_HOME`, or `-ConfigHome <dir>`), backs up `bar.toml` under `%LOCALAPPDATA%\Illium\applet-collection\backups\` and adds the module to the bar. It refuses to overwrite an existing installation and to rewrite a multiline bar array. Applets with a native provider (Activity Monitor, Illigotchi, Solaris) must be built first; see their README.

## Calendar Agenda

[`calendar-agenda/`](calendar-agenda/README.md) adds an independent, read-only monthly
agenda with per-calendar visibility checkboxes and meeting links. Classic Outlook
COM is the first connector; the data contract and cache support multiple connections.
Proton Calendar is not yet implemented. The built-in calendar and date click stay
unchanged. Requires an already configured classic Outlook profile, not Graph or admin rights.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 calendar-agenda
```

## Activity Monitor

[`activity-monitor/`](activity-monitor/README.md) combines the CPU and RAM bar modules into a themed Windows dashboard: real resource histories, network/disk rates, local storage and a searchable process table with identity-checked termination. A small native Rust collector runs without admin rights or a permanent service. CPU/RAM continue at a slower cadence while closed; process and I/O enumeration stop.

Build its Windows collector, then install:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 activity-monitor
```

It backs up `bar.toml`, replaces only CPU/memory entries. See its README for precise metric scopes, measured startup overhead and safe rollback instructions.

## Illigotchi

[`illigotchi/`](illigotchi/README.md) brings [SLcode777's Omagotchi](https://github.com/SLcode777/omagotchi) to Illium as an **entirely silent**, themed pixel-pet room: growth, feeding, mouse scrubbing, cuddles, room play, sleep and generations. A standalone Rust provider saves outside the watched config tree and excludes offline/sleep time. No engine changes or desktop roaming overlay.

Build its Windows provider, then install:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 illigotchi
```

The installer backs up the bar and places `illigotchi` before the workspaces without replacing existing modules. This position requires an Illium build that honors the workspace group's configured order. See its README for build, care, tests and rollback instructions.

## Dictation

[`dictate/`](dictate/README.md) is a bar switch for the speech model behind Illium's hold-to-talk dictation (`illium-dictate.exe`): it shows whether the model is in memory and loads or unloads it, so its roughly 700 MB only stay resident during sessions where you dictate. PowerShell provider, no data of yours is read.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 dictate
```

## Claude usage

[`claude-usage/`](claude-usage/README.md) displays Claude Code's **account quota** (5-hour and weekly), not context-window fullness or estimated token costs. A PowerShell relay set as Claude Code's statusline writes only quota percentages and reset timestamps to a local snapshot, and hands the input on to the statusline you already had; a PowerShell provider displays it. No tokens, cookies, transcripts or project paths are read or stored.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 claude-usage
```

The relay is then set by hand in Claude Code's `settings.json`; see its README.

## Todo

[`todo/`](todo/README.md) is a local task list in the bar: type a task and press Enter, tick it off, delete it, clear the completed ones. The bar icon carries the number still open, and the installer folds it into the drawer when the bar has one. A PowerShell provider owns the list and writes it to a JSON file under `%LOCALAPPDATA%`, outside the watched configuration tree, one whole file at a time. Nothing leaves the machine, and nothing runs between clicks.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 todo
```

## Time tracker

[`time-tracker/`](time-tracker/README.md) is a work-session switch in the bar: start and stop working, see the clocks of the places you work between (Tokyo and Paris by default) and today's and this week's (Mon-Fri) totals. Every session is kept locally in a JSON file under `%LOCALAPPDATA%`; a link writes a history page with daily timelines and opens it in the browser. A PowerShell provider beats every minute, so a session left open while the machine sleeps ends at its last heartbeat.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 time-tracker
```

## Solaris

[`solaris/`](solaris/README.md) plays [Solaris](https://github.com/YannickHerrero/solaris), the terminal idle game, from the bar: a live energy counter, the sun to click, producers and upgrades to buy. It shares the save of `solaris.exe` on Windows; a lock keeps the applet read-only while the terminal game runs. A native Windows provider built on Solaris's own game code runs every minute and on each action, so the game keeps going while Illium runs.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 solaris
```

## Development

Activity Monitor, Illigotchi and Solaris use Rust 1.89+ to build standalone Windows executables. Calendar Agenda, Claude usage, Dictation, Todo and Time tracker use Windows PowerShell 5.1. All use Slint 1.12.1 views. Keep all generated data and private settings out of Git.

Installer tests, on Windows:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\install.ps1
```

Atomic commits must use `YannickHerrero <yannick.herrero@proton.me>`. No remote or publication is configured automatically.

## Attribution

Independent, unofficial integration; not affiliated with Anthropic. Claude is an Anthropic trademark. The Claude silhouette comes from Simple Icons (CC0); see [icon provenance and trademark notice](claude-usage/ICON-SOURCE.md).
