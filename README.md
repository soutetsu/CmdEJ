# CmdEJ

Tap the left `⌘` on its own to switch to Eisu (alphanumeric input), and tap the right `⌘` on its own to switch to Kana (Japanese input).
When `⌘` is combined with another key, it works as a normal `⌘`.

## Files

| File | Description |
| --- | --- |
| cmdej.swift | Main program |
| local.cmdej.plist.template | LaunchAgent (start at login) template |
| install.sh | Build and install |
| uninstall.sh | Uninstall |
| log.sh | Stream logs in real time |

## Install

```bash
xcode-select --install   # only if the Command Line Tools are not installed
cd CmdEJ
chmod +x install.sh uninstall.sh log.sh
./install.sh
```

Then allow CmdEJ in System Settings > Privacy & Security > Input Monitoring and Accessibility, and restart it with:

```bash
launchctl kickstart -k gui/$(id -u)/local.cmdej
```

## Behavior

- A press counts as a tap only if, between pressing and releasing `⌘`, there is no other key press, click, scroll or other modifier (Shift / Control / Option / fn / the `⌘` on the other side), and the key was held for 0.5 seconds or less
- The 0.5 second threshold can be changed with `longPressThreshold` at the top of cmdej.swift
- If the process exits, launchd restarts it automatically within 10 seconds
- Startup errors are also written to /tmp/cmdej.err.log (nothing you type is ever recorded)

## Viewing logs

```bash
./log.sh       # verbose: Command key down/up, switches and cancel reasons
./log.sh -q    # only switches, startup and errors
```

Press Ctrl+C to quit. Example output:

```
Left Command down
Left Command tapped, sent Eisu, held 0.12 s
Right Command down
Cancelled: Right Command with key press
Right Command up
```

- Logs go to macOS unified logging, so no log file keeps growing
- Verbose logs are only recorded while log.sh is running. When nobody is watching, the overhead is close to zero
- The key combined with `⌘` is never recorded (the log only says "key press")
- Switch history for the last hour: `log show --last 1h --info --predicate 'subsystem == "local.cmdej"' --style compact`

## Notes

- CmdEJ is installed as `~/Applications/CmdEJ.app`
- If you change the source and run install.sh again, the binary changes and its permissions no longer apply. install.sh clears CmdEJ's old permission records automatically, so allow it again in Input Monitoring and Accessibility
- Because of how macOS works, CmdEJ does not work in password fields or while "Secure Keyboard Entry" is enabled in a terminal app
- If scroll momentum is still running just before you press `⌘`, the switch may occasionally not happen

## Design constraints

Keep these when changing the code.

1. **Keep the event tap `.listenOnly`.** A tap that modifies or swallows input (`.defaultTap`) could leave `⌘`, or the whole keyboard, unusable if something goes wrong.
2. **Never record what is typed.** Logs may contain only `⌘` down/up, switch results and the kind of cancel reason ("key press", "click", "scroll" and so on). Do not log key codes or characters from keyDown events.
3. **No network access.**
4. Log only through unified logging (`os.Logger`). Do not create log files of its own.
5. Do not use `sudo`, and do not change system security settings such as SIP.
6. **Permissions are granted by the user.** Never approve permission dialogs on the user's behalf or write to the TCC database directly. Clearing CmdEJ's own records with `tccutil reset ... local.cmdej` is fine, since it only removes them.

## Troubleshooting

| Symptom | What to do |
| --- | --- |
| It keeps starting and exiting | Permissions are missing. Allow CmdEJ in Input Monitoring and Accessibility |
| It stopped working after a rebuild | The binary's hash changed, so the old permissions no longer apply. Allow CmdEJ again in Input Monitoring and Accessibility, then run `launchctl kickstart -k gui/$(id -u)/local.cmdej` |
| The log says "sent Eisu" or "sent Kana" but the input mode does not change | Sending keys is being refused. Look for `Failed to match existing code requirement` with `log show --last 5m --predicate 'process == "tccd" AND eventMessage CONTAINS "cmdej"'`, then run `tccutil reset All local.cmdej` and allow CmdEJ again |
| It does not switch only inside a terminal | "Secure Keyboard Entry" is enabled in Terminal.app or iTerm2. This is how macOS works and needs no fix |
| The input mode tooltip does not appear, even with Control+Space | A macOS issue unrelated to CmdEJ. Run `killall -KILL CursorUIViewService` (macOS restarts it) or restart the Mac |
| Stop it | `launchctl bootout gui/$(id -u)/local.cmdej`. Do not use `kill`, because launchd restarts it in about 10 seconds |
| Keep it from starting at login | After the command above, run `launchctl disable gui/$(id -u)/local.cmdej` (undo with `launchctl enable`) |
| Remove it completely | Run `./uninstall.sh` |

## Uninstall

```bash
./uninstall.sh
```

uninstall.sh also clears CmdEJ's permission records. If any CmdEJ entries remain in Input Monitoring or Accessibility, remove them with the - button.
