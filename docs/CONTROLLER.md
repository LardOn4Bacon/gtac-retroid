# Controller profile (GTA IV via GTA Connected on the Retroid Pocket 6)

Status: untested on device with real button presses. The pieces below marked "injected" were checked on the RP6 on 2026-12-14 by sending events through InputPlumber's D-Bus API; nobody has pressed the physical rear buttons with this profile yet.

## How it works

- Armada OS runs [InputPlumber](https://github.com/ShadowBlip/InputPlumber) 0.83.0 (GPL-3.0-or-later). Its RP6 device config (`/usr/share/inputplumber/devices/50-retroid_pocket6.yaml`) merges the `AYN Odin2 Gamepad` and `gpio-keys` evdev nodes into one virtual **Xbox Elite** pad plus a virtual keyboard.
- The rear buttons are `gpio-keys` `BTN_Z` and `BTN_C`. InputPlumber's capability map `rsinput_type1.yaml` names them `LeftPaddle1` and `RightPaddle1`. XInput has no paddles, so the game ignores them by default.
- GTA IV under Proton reads the Elite pad as a normal XInput controller (pause menu shows Xbox prompts).
- `controller/inputplumber/gtac-gta4.yaml` remaps only the two paddles to keyboard keys. Everything else passes through unchanged.
- `gtac-launch.sh` runs `gtac-controller.sh load $` just before starting GTAC and `gtac-controller.sh restore` on exit, so the rear buttons are normal again outside the game. `gtac-native.sh` does the same around the RP6 launcher. That Steam entry is untested on device. `load` also starts a small watcher as a `systemd --user` unit (outside the game's process tree) that restores once the launcher is gone, so a hard kill still restores; this was checked on the device by sending SIGTERM to the launcher's process group. Both are idempotent: `load` does nothing if the profile is already active, `restore` does nothing if it isn't. Problems are logged and never block the game.
- Log: `~/.local/state/gtac-retroid/controller.log`. Check by hand: `~/.local/share/gtac-retroid/gtac-controller.sh status`.

## Mapping

| RP6 control | Game sees | GTA IV / GTAC action | Checked |
|---|---|---|---|
| Rear left (`BTN_Z`, `LeftPaddle1`) | keyboard **Y** | open GTAC chat (GTA IV "Text Chat All") | Y via InputPlumber keyboard opened chat: injected. Physical press: untested |
| Rear right (`BTN_C`, `RightPaddle1`) | keyboard **Enter** | send chat message; empty line just closes chat | Enter sent a message and closed an empty chat: injected. Physical press: untested |
| Home + X | Steam chord | Steam on-screen keyboard (Game Mode only). Type with D-pad/A or the touchscreen; B closes it | opened over the game and typed into chat: injected, in a nested Game Mode session |
| everything else | XInput pad | stock GTA IV Xbox 360 layout, unchanged | see below |

Stock pad layout, unchanged ([GTA Wiki: Controls for GTA IV](https://gta.fandom.com/wiki/Controls_for_GTA_IV)):

| Control | On foot | In vehicle | Checked |
|---|---|---|---|
| Left stick | move (click: crouch) | steer / lean (hold click: horn) | untested |
| Right stick | camera (hold click: look behind) | camera | untested |
| A | sprint; menu select | — | title Start and MP join: injected |
| B | attack / reload; menu back | — | closed phone: injected |
| X | jump | next weapon | untested |
| Y | enter/exit vehicle | exit vehicle | untested |
| LB | action | shoot | untested |
| RB | cover | handbrake | untested |
| LT | aim / lock on | brake | untested |
| RT | fire (while aiming) | accelerate | untested |
| D-pad up | phone (then phone navigation) | phone | phone opened: injected |
| D-pad left/right | previous/next weapon | — | untested |
| D-pad down | radar zoom | radar zoom | untested |
| Back | change camera | change camera | untested |
| Start | pause menu | pause menu | pause menu with Xbox prompts: injected |

Chat flow: rear left opens chat, Home+X opens Steam's keyboard, type, rear right sends, B closes the keyboard. To cancel, clear the line with the keyboard's backspace (X) and press rear right; an empty line sends nothing.

## Known limits

- The on-screen keyboard is Steam's, so it only exists in Game Mode. In desktop mode (KDE + nested gamescope) Home+X does nothing; use a real keyboard there.
- There is no Escape on the pad or on Steam's keyboard; the empty-Enter cancel above covers chat.
- If the device powers off mid-game, the profile stays loaded until InputPlumber restarts or you run `gtac-controller.sh restore`.
- InputPlumber 0.83.0's `SendEvent` D-Bus method panics a worker thread; this repo only uses `LoadProfilePath` and the read-only properties.

## Physical test (Jhmaal)

1. Launch "GTA Connected (Quick Join)" from Game Mode and join the server.
2. Press the left rear button: a `>` chat line should appear top-left.
3. Press Home + X: Steam's keyboard opens. Type `hi` with the D-pad and A (or tap it).
4. Press the right rear button: `<your name>: hi` shows in chat. Press B to close the keyboard.
5. While the keyboard was open, did Niko move or attack? Note it.
6. Drive a car: right trigger accelerates, left trigger brakes, left stick steers, RB handbrake.
7. On foot: LT aims, RT fires, D-pad up opens the phone.
8. Quit the game, then press the rear buttons in Steam: they should be back to normal.
9. Send `~/.local/state/gtac-retroid/controller.log` and the newest `launch-*.log`.

## Sources

- InputPlumber 0.83.0 on the device: `50-retroid_pocket6.yaml`, `capability_maps/rsinput_type1.yaml`, `profiles/default.yaml`, D-Bus interface `org.shadowblip.Input.CompositeDevice` ([source](https://github.com/ShadowBlip/InputPlumber/blob/v0.83.0/src/dbus/interface/composite_device.rs)).
- GTA Connected Player FAQ: "For GTA IV, use the built-in chat key to start typing, which by default is the Y key." (https://wiki.gtaconnected.com/FAQ)
- GTA Wiki, Controls for GTA IV: Text Chat All = Y, Text Chat Team = U, and the Xbox 360 layout above.
- Steam on-screen keyboard: Steam + X.

## Credits

InputPlumber by ShadowBlip (GPL-3.0-or-later); this repo ships only a profile in InputPlumber's documented YAML format and calls its D-Bus API, it does not copy InputPlumber code. GTA Connected by Jack's Mini Network. Steam's on-screen keyboard is Valve's.
