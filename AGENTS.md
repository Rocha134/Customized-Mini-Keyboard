# Instructions for the AI assistant setting this up

You (Claude Code / Claude Desktop Code tab on Windows, or Codex on macOS) are helping the
owner install **AI Controller Pro**: a 6-key + knob USB macropad that controls
**Claude Desktop on Windows** and **Codex on macOS**. Talk to the user in **Spanish**.
The user-facing guide is `README.md`; technical details are in `docs/NOTAS-TECNICAS.md`.

## Read this first: what is tested

- The **keyboard** (keys, knob, persistence) is verified on macOS.
- **Claude Desktop on macOS** is verified live only for the knob, POWER and the
  "Switch model?" dialog. NEW CHAT, STOP and REVIEW are not verified live there.
- **Codex on macOS is NOT verified live.** Its model names and bundle ID must be calibrated.
- **Windows is NOT verified at all**: neither the AutoHotkey listener nor programming the
  keyboard from Windows has ever run on a Windows machine.

So on Windows, and the first time on Codex, this setup is a **test run**. Go step by step,
confirm each result with what the user sees, and record every failure in
`docs/compatibility.md` (what was tried, what was seen, the exact error or notice). Never
report a Windows step as working on your own inference.

The macropad is **already programmed** (keys send F13–F20, knob press sends Insert).
Your job: install the listener for this OS, calibrate it to the model names the user's
account really has, and walk the user through a short test.

## Ground rules

- Ask before installing anything (AutoHotkey / Hammerspoon) and before enabling autostart.
  Pass the answers to the installers as flags (they are otherwise interactive).
- Never bypass OS permission prompts. On macOS the user must grant Accessibility by hand.
- Only edit this project's files and its config copies listed below. Do not touch other
  Hammerspoon/AutoHotkey configs; the installers already preserve them.
- Do not read or log conversation content. The diagnostic files only list UI controls.
- Do **not** reprogram the macropad unless the key test below shows wrong keys
  (see "Hardware" at the end).
- Report honestly what worked and what did not; do not claim a test passed without the
  user confirming what they saw.

## 0. Check the keyboard

- macOS: `bash hardware/detect-macos.sh` → must list `0x1189 0x8890`.
- Windows: `powershell -ExecutionPolicy Bypass -File hardware\detect-windows.ps1` → must list `VID_1189&PID_8890`.

If it is not there, ask the user to reconnect the USB-C cable.

## Windows (Claude Desktop) — untested

1. Check that Claude Desktop is installed and ask the user which tab they use (Chat or Code).
   The model/effort shortcuts (Ctrl+Shift+I / Ctrl+Shift+E) are documented for the **Code** tab;
   tell the user that in plain Chat only NEW CHAT and STOP are expected to work.
2. Install (after asking):
   `powershell -ExecutionPolicy Bypass -File .\install-windows.ps1 -InstallAhk yes -Autostart yes`
3. Calibrate model profiles: ask the user to open Claude, press **Ctrl+Shift+I** and tell you the
   models in the menu from top to bottom. Edit `%APPDATA%\AIControllerPro\config.ini`,
   section `[profiles]`: `fast`/`balanced`/`power` = 1-based position in that menu,
   `*Name` = label to display. Use the fastest model for fast and the most capable for power.
   If there are fewer than three models, map two profiles to the same one and tell the user.
4. Reload: re-run the installer with the same flags (it restarts the listener, keeps config).
   Knob safety: `[knob] enterConfirms=0` by default, so a knob press does not send Enter (if the
   effort menu did not open, Enter would send the user's draft). Only after the user confirms that
   turning the knob opens Claude's effort menu, set `enterConfirms=1` and reload.
5. Diagnostic: ask the user to bring Claude to the front and press **Ctrl+Alt+Shift+D**, then read
   `%APPDATA%\AIControllerPro\diag.txt`. If `¿Es objetivo?: NO` while Claude is in front, set
   `[app] exe=` to the process name shown there.

## macOS (Codex, or Claude Desktop)

First ask the user which app they want the macropad to control on this Mac:
- **Codex** (default): install with `bash install-macos.sh`, as below. Untested live.
- **Claude Desktop** (Code tab): install with `AICP_PRESET=claude-desktop bash install-macos.sh`.
  The installer keeps a backup of any previous config. Claude on Mac is tested live only for
  the knob, POWER and the "Switch model?" dialog. Say so to the user.


1. Find the Codex app bundle ID (it now lives inside ChatGPT.app):
   `osascript -e 'id of app "ChatGPT"'` (also try `"Codex"`). The default is `com.openai.codex`.
2. Install (after asking):
   `AICP_INSTALL_HS=yes AICP_AUTOSTART=yes bash install-macos.sh`
3. Ask the user to enable **Hammerspoon** in System Settings → Privacy & Security → Accessibility
   (the installer opens that pane), then menu-bar hammer icon → Reload Config. Wait for confirmation.
4. If the bundle ID differs, edit `bundleIDs` in `~/.hammerspoon/ai_controller_config.lua`.
5. Calibrate: ask the user to bring Codex to the front, **open the model picker (Ctrl+Shift+M)**,
   and press **Cmd+Alt+Ctrl+D**. Read `~/.hammerspoon/ai_controller_diag.txt`. From the listed
   menu entries:
   - set `profiles.fast/balanced/power.match` to a distinctive word of each model's entry
     (fast → quickest/smallest, power → most capable). Use words that appear only in that entry.
   - set `levels` to the reasoning levels **exactly as shown**, lowest first.
   - check `current level read:` is not `nil`; if it is, the picker button text is not exposed
     the expected way — tell the user the knob will fall back to opening the native picker.
6. Reload: `osascript -e 'quit app "Hammerspoon"'; sleep 1; open -a Hammerspoon`.

## Test with the user (both OS)

Ask the user to do each step and tell you what the on-screen notice said:

1. Another app in front → press any macropad key → nothing must happen.
2. NEW CHAT → new conversation opens.
3. FAST, BALANCED, POWER → model changes (Mac shows ✓ when verified).
4. Turn knob right one click → preview / native menu; press knob → level applied.
5. Type a draft, press REVIEW → draft must stay intact (Mac: refuses; Windows: appends).
   Empty box + REVIEW → prompt inserted, not sent.
6. Start a long answer, press STOP → it stops.

Adjust config and reload for anything that fails. Record the results for the user in a short
summary (what works, what does not).

## Hardware (only if keys are wrong)

- Test raw keys on macOS: `swift hardware/hid-test-macos.swift 60` (the terminal needs Input
  Monitoring permission). Expected order: F13 F14 F15 / F16 F17 F18, knob F19 / F20, press Insert.
- Fix `hardware/keymap.yaml` and write it with `bash hardware/program-macos.sh` or
  `hardware\program-windows.ps1` (Windows needs UsbDk). This only writes the key mapping, not firmware.

## Tests (development)

`bash tests/run-all.sh` — unit tests, a mocked Hammerspoon integration test and installer tests.
