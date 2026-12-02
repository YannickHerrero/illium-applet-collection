# Claude usage applet

English-language Illium panel for the official Claude Code statusline quota fields. The bar shows **5-hour account quota used**, not context utilization. The popup shows the 5-hour and weekly quotas, reset times, a linear pace marker and source freshness.

## Requirements

- Illium with external Slint applets and Unicode system-font rendering.
- Windows PowerShell 5.1 (built in).
- Claude Code installed on Windows, with an authenticated session that actually emits `rate_limits`. Documentation lists Pro/Max and supported gateway accounts; organization-managed accounts must be checked on real data.
- One Claude account across the sessions that publish. This integration does not inspect account identities.

The applet and relay do not read authentication files, refresh tokens, scrape Desktop cookies, scan transcripts or send prompts. They do not require an Anthropic API key, a paid API balance, an administrator shell or a daemon.

## Install

From the collection folder, on Windows:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 claude-usage
```

The installer refuses to overwrite an existing installation, backs up `bar.toml` under `%LOCALAPPDATA%\Illium\applet-collection\backups\`, copies the applet to `%USERPROFILE%\.config\illium\applets\claude-usage\` and puts `claude-usage` first in the bar's `drawer` array, or at the end of `right` when the bar has no drawer.

Then point Claude Code's statusline at the relay, in `%USERPROFILE%\.claude\settings.json` (back the file up first):

```json
"statusLine": {
  "type": "command",
  "command": "powershell -NoProfile -ExecutionPolicy Bypass -File C:/Users/<you>/.config/illium/applets/claude-usage/bridge.ps1"
}
```

To keep a statusline you already have, pass its command to the relay: add `-Delegate \"<previous command>\"` at the end of `command`. The relay gives it the same input, and its output and exit status become the relay's.

Use a Claude Code session normally after setup; restart a session that still uses the previous statusline command. The applet shows `—` until real quota fields arrive. No demo data is installed as live usage.

## Data flow and freshness

```text
Claude Code statusline JSON
  -> bridge.ps1 (whitelisted quota fields only)
  -> %LOCALAPPDATA%\Illium\cache\claude-usage\snapshot.json
  -> PowerShell provider (local read every 30 seconds)
  -> Illium icon, label and popup
```

The cache is deliberately outside the watched Illium configuration. Concurrent relay writes are serialized and published atomically. Unchanged values write at most once per minute; a changed quota is published immediately. Missing fields do not make a previous reading look fresh. Receipt timestamps are maintained separately for each window.

- A snapshot receipt is **not** an independent server measurement. Claude Code can resend a cached reading. Simply leaving an idle CLI open does not force new server data.
- After ten minutes without a valid update, popup values are marked `~` and the panel explains that they are stale. The bar keeps the plain percentage without a `~` prefix; freshness is detailed in the popup.
- Once the 5-hour reset passes, the bar returns to `—` until another valid reading arrives; it does not invent a fresh 0%.
- The weekly window never substitutes for a missing session value.
- **Reload snapshot** / `r` rereads the local file. It does not request new quotas from Anthropic.
- **Open usage page** opens `https://claude.ai/settings/usage` in the default browser.

The pace marker compares percentage consumed with the elapsed fraction of a 5-hour/7-day window. The +/-3 point tolerance is a display convention, not an Anthropic limit or forecast. Weekly and session quotas overlap; do not add them together.

Per-model quotas, subscription badges and dollar balances are not in the statusline fields and are not shown.

## Troubleshooting / removal

If the bar remains `—`, verify that the Claude Code session exposes `rate_limits` and that its settings use the relay. A context-window percentage is not a substitute. No login or credential extraction should be added as an automatic fallback.

On account changes, close old-account sessions and delete the snapshot before using the new account. Otherwise an old session could still publish values; multiple accounts are not supported.

For removal, put the previous `statusLine` command back in Claude Code's settings, remove `claude-usage` from the bar, then remove the applet directory and its quota cache.

Installed files are copies. Git edits do not change a live installation. For updates, back up the installed folder and replace the corresponding code files; do not rerun the installer over an existing setup.

## Tests

On Windows (no authentication or network calls):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File claude-usage\tests\provider.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File claude-usage\tests\bridge.ps1
```

References:
- https://code.claude.com/docs/en/statusline#rate-limit-usage
- https://code.claude.com/docs/en/legal-and-compliance#authentication-and-credential-use
