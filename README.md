# AWTRIXClaudeMonitor

See your Claude usage on an AWTRIX pixel clock while Claude is working – on macOS.

<p align="center"><img src="docs/images/session.gif" alt="Session screen: Clawd walking next to 42%, with the session time bar underneath" width="408"></p>

This is a macOS port of [ClaudeCodeMonitor](https://github.com/RasmusHochreuter/ClaudeCodeMonitor) by **Rasmus Hochreuter**. The idea, the screens, the Clawd character and the usage logic all come from his project. The screen images above and below are his, too. This port rewrites everything in plain Python and adds one twist. **On Windows? Use [his original](https://github.com/RasmusHochreuter/ClaudeCodeMonitor).**

> **The clock shows your Claude usage only while Claude is busy.** Once a reply has taken longer than a minute, the session and weekly screens appear. When Claude finishes, they disappear and your clock goes back to its normal apps.

Everything else stays as in the original: Clawd walks while you have room, panics when less than 10 % is left, cries when the session is used up, and celebrates with confetti and a melody when a window resets.

| Screen | | When |
|---|---|---|
| <img src="docs/images/session.gif" width="204" alt="Clawd walking"> | Clawd walking, number in cyan | session usage is normal |
| <img src="docs/images/panic.gif" width="204" alt="Clawd panicking"> | Clawd panicking, number in red | less than 10 % of the session left |
| <img src="docs/images/sad.gif" width="204" alt="Clawd crying"> | Clawd crying | session used up |
| <img src="docs/images/week.gif" width="204" alt="Weekly screen"> | `WEEK` with percent | weekly usage, red above 90 % |
| <img src="docs/images/issue.gif" width="204" alt="Grey screen with !"> | Grey with an orange `!` | no fresh data (offline, no answer …) |
| <img src="docs/images/celebration.gif" width="204" alt="Confetti"> | Confetti and melody | a session or weekly window has reset |
| `LOGIN` in orange | | the token or login no longer works: run `./setup_token.sh` (or `claude auth login`) |

## What you need

- A **Ulanzi TC001** with [AWTRIX3](https://blueforcer.github.io/awtrix3/) firmware, on the same network as your Mac
- **macOS** with `python3`. If it is missing, `xcode-select --install` provides it. No extra packages are needed.
- **[Claude Code](https://claude.com/claude-code)**, the command-line tool, installed and logged in once (see below). You can still do your work in the Claude desktop app.

## Install

```bash
git clone https://github.com/Fafnir125/AWTRIXClaudeMonitor.git
cd AWTRIXClaudeMonitor
./install.sh
```

The installer asks for your clock's IP address. The clock shows it when it starts up. Then it:

1. creates `config.json`
2. adds three hooks to `~/.claude/settings.json`. Your other settings and hooks are kept, and a backup is saved as `settings.json.bak`.
3. registers a login item (`~/Library/LaunchAgents/com.awtrixclaudemonitor.plist`) and starts the monitor

After installing:

- **Allow local network access.** macOS asks whether Python may find devices on your local network. Click *Allow*. If you missed the prompt: *System Settings → Privacy & Security → Local Network → Python*.
- **Allow keychain access.** macOS may ask whether `security` may read the item `Claude Code-credentials`. Click *Always Allow*.
- **Restart the Claude app**, or open a new Claude Code session, so the hooks take effect.

Watch every screen once with:

```bash
python3 demo.py        # 8 seconds per screen; python3 demo.py 3 for a quick run
```

## How the Claude connection works

There are two ways for the monitor to get your numbers. The first one is recommended.

### Recommended: a token of its own (`setup_token.sh`)

```bash
./setup_token.sh
```

This runs `claude setup-token`, which creates a token that is valid for one year (confirm in the browser; you do not need to copy anything). The script tests the token and stores it in the keychain as `AWTRIXClaudeMonitor-token`. From then on the monitor uses only this token, and nothing else can log it out.

- **How the numbers are read:** Claude sends your current limits along with every reply. So the monitor makes one tiny Haiku request (about 550 tokens, no tools, no history) through the Claude CLI and reads them from there. These requests count against your plan, so the monitor makes them every 2 minutes only while Claude is working and every 30 minutes otherwise (`IdlePollMinutes`).
- **Once a year:** run `./setup_token.sh` again when the token expires; the clock shows `LOGIN` then.

### Fallback: the Claude Code login

Without that token, the monitor uses the Claude Code login from the keychain (`Claude Code-credentials`) and the endpoint that powers the usage bars in Claude's settings. Reading them costs no tokens, but this login is fragile:

- It expires after a few hours, so the monitor lets the CLI refresh it with a tiny Haiku request (`AutoRefreshLogin`).
- The Claude desktop app can invalidate it, sometimes within hours, and it ends after 28 days anyway. The clock then shows `LOGIN`; run `claude auth login` to log in again.

Either way, the monitor never logs or writes a token and sends it only to Anthropic. **Your numbers are account-wide:** the session and weekly limits cover the desktop app, the CLI and claude.ai together.

## How "only while thinking" works

`thinking_hook.sh` runs as a Claude Code hook:

| Hook | Action |
|---|---|
| `UserPromptSubmit` | starts a timer; after `ThinkingDelaySeconds` it creates a marker file in `thinking/` |
| `Stop`, `SessionEnd` | stops the timer and deletes the marker |

The monitor checks for markers every 2 seconds. It fetches usage every 2 minutes either way, so the numbers are ready when the screens appear. Each marker is refreshed every 30 seconds. If a session crashes, its marker expires after 90 seconds, so a screen never stays stuck on the clock.

When you cancel a reply with Esc, Claude Code skips the `Stop` hook. So the marker is only kept while the session's transcript keeps growing: after 3 minutes without any new output it is dropped, and after 30 minutes the timer ends itself. The monitor's own login refresh runs with hooks switched off, so it never counts as Claude thinking.

## Settings (`config.json`)

| Key | Default | Meaning |
|---|---|---|
| `AwtrixHost` | – | IP or hostname of the clock |
| `PollIntervalMinutes` | `2` | how often usage is fetched |
| `ThinkingDelaySeconds` | `60` | how long a reply must run before the screens appear |
| `IdlePollMinutes` | `30` | with the monitor's own token: how often usage is fetched while Claude is idle |
| `AutoRefreshLogin` | `true` | without that token: refresh an expired login through the CLI (see above) |
| `SessionWarningPercent` | `85` | once this much of the session is used, the clock shows a short warning (8 seconds, once per session window, even while Claude is idle); `0` turns it off |
| `SessionWarningSound` | two short beeps | [RTTTL](https://en.wikipedia.org/wiki/Ring_Tone_Text_Transfer_Language) tone for that warning, only within `SoundWindows`; `""` keeps it silent |
| `ClaudeCli` | `""` | path to `claude`; empty searches the usual places |
| `CelebrationSound` | `true` | play the melody when a window resets |
| `SoundWindows` | daily 8–22 | when the melody and the warning tone may play, see below |
| `WeekPeekIntervalMinutes` / `WeekPeekSeconds` | `10` / `5` | how often and how long the weekly screen is shown in between |

`SoundWindows` holds seven `[start, end]` hour pairs, Monday first. An end above 24 runs past midnight. By default the melody plays daily from 8:00 to 22:00. Example for Mon–Thu 10–23 and Fri–Sun 11–02:

```json
"SoundWindows": [[10, 23], [10, 23], [10, 23], [10, 23], [11, 26], [11, 26], [11, 26]]
```

Restart the monitor after changing settings:

```bash
launchctl kickstart -k gui/$(id -u)/com.awtrixclaudemonitor
```

## Troubleshooting

All activity goes to `monitor.log` in this folder.

| Log says | Fix |
|---|---|
| `No route to host` | allow local network access for Python (see above) |
| `credentials missing or unreadable` | run `claude auth login` in Terminal; allow keychain access |
| `rejected the token (401/403)` | the login expired and could not be refreshed: check that `claude` works in Terminal |
| `Rate limited` | wait; the monitor pauses on its own |
| Nothing appears while Claude works | restart the Claude app so the hooks load; check `ls thinking/` during a long reply |

## Uninstall

```bash
./uninstall.sh
```

This removes the login item, the hooks and the Claude screens from the clock. Then you can delete the folder.

## Differences from the original

- Python 3 standard library instead of .NET, and launchd instead of the Windows Task Scheduler
- Login from the macOS keychain instead of `~/.claude/.credentials.json`, with an optional refresh through the CLI
- Screens appear only while Claude is working, through Claude Code hooks
- The clock's auto-rotation stays on, because the Claude screens are only there for a short time
- Optional quiet hours for the melody
- Not ported: the AWTRIX simulator, the screenshot generator and the Windows power scripts

## License

MIT, like the original. See [LICENSE](LICENSE): © Rasmus Hochreuter for the original ClaudeCodeMonitor, © Fafnir125 for the macOS port.
