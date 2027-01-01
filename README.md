# gtac-retroid

GTA Connected (GTA IV) on a Retroid Pocket 6 running Armada OS.

The research notes, sources, and the ticket plan for v1 are in [PLATFORM.md](PLATFORM.md).

## Probe

`scripts/probe.sh` reads the device and writes a timestamped log under your home directory, then prints that path. It records os-release, architecture, page size, the running user's passwd entry, session type, display mode, `vulkaninfo --summary`, whether `VK_EXT_map_memory_placed` is present, InputPlumber targets, and Proton and FEX paths. The owner ran it on the Retroid on 2026-12-05 and the log reported no missing commands.

After this probe is on `main`, paste this on the Retroid:

```bash
curl -fsSL https://raw.githubusercontent.com/LardOn4Bacon/gtac-retroid/main/scripts/probe.sh | bash
```

Until that merge, the script is on branch `cursor/read-only-probe-ca81`:

```bash
curl -fsSL https://raw.githubusercontent.com/LardOn4Bacon/gtac-retroid/cursor/read-only-probe-ca81/scripts/probe.sh | bash
```

Cloning the repository works as well:

```bash
git clone -b cursor/read-only-probe-ca81 https://github.com/LardOn4Bacon/gtac-retroid.git "$HOME/gtac-retroid" && bash "$HOME/gtac-retroid/scripts/probe.sh"
```

After the probe is on `main`:

```bash
git clone https://github.com/LardOn4Bacon/gtac-retroid.git "$HOME/gtac-retroid" && bash "$HOME/gtac-retroid/scripts/probe.sh"
```

Display mode comes from `wayland-info` with no arguments. That reads the Wayland `wl_output` global, which KDE Plasma and Gamescope both publish, and it does not change the mode. The active mode is the one whose flags include `current`. When `WAYLAND_DISPLAY` is unset, the script queries a discovered `wayland-*` or `gamescope-*` socket before the default display.

## Executable version

`scripts/exe-version.sh` reads Steam `libraryfolders.vdf` for app 12210 and, when `GTAIV.exe` is present, prints whether it is PE32 or PE32+ and its file version. The parser is Python 3's standard library. Wine is not used. On 2026-12-06 it reported Complete Edition 1.2.0.59, PE32, on the SD card at `/run/media/armada/SR256/steamapps/common/Grand Theft Auto IV/GTAIV/GTAIV.exe`.

## 1.0.8.0 depot

`scripts/fetch-108.sh` prints Steam's console command for the owner's 2018 depot and, with `--fetch`, copies that download to a `gtaiv-1080` folder outside `steamapps`. On an SD card library that folder is on the same drive. It looks in the `steamrtarm64` client tree as well as library `steamapps/content`, and it does not treat Steam's "Depot download complete" line as proof. It keeps the copy only when the file version is 1.0.8.0 and the tree is not a short download. If the disk that would receive the depot has under 16 GB free, it stops and prints how to quit Steam and symlink `steamrtarm64/steamapps/content` onto the SD card (`--content-to` does that move). `--remove-ce` opens `steam://uninstall/12210` after the check; the script does not delete the game folder. A non-interactive run leaves the Complete Edition in place. The 2026-12-14 device run verified 1.0.8.0 after that symlink; this revision of the checks is untested on device.

Paste this on the Retroid. It prints the Steam command and does not download:

```bash
curl -fsSL https://raw.githubusercontent.com/LardOn4Bacon/gtac-retroid/cursor/fetch-108-ca81/scripts/fetch-108.sh | bash
```

After this script is on `main`:

```bash
curl -fsSL https://raw.githubusercontent.com/LardOn4Bacon/gtac-retroid/main/scripts/fetch-108.sh | bash
```

`--fetch` needs `scripts/exe_version.py` beside the shell script, so run it from a clone:

```bash
git clone -b cursor/fetch-108-ca81 https://github.com/LardOn4Bacon/gtac-retroid.git "$HOME/gtac-retroid" && bash "$HOME/gtac-retroid/scripts/fetch-108.sh" --fetch
```

After this script is on `main`:

```bash
curl -fsSL https://raw.githubusercontent.com/LardOn4Bacon/gtac-retroid/main/scripts/exe-version.sh | bash
```

Until that merge, it is on branch `cursor/exe-version-ca81`:

```bash
curl -fsSL https://raw.githubusercontent.com/LardOn4Bacon/gtac-retroid/cursor/exe-version-ca81/scripts/exe-version.sh | bash
```

Cloning works as well:

```bash
git clone -b cursor/exe-version-ca81 https://github.com/LardOn4Bacon/gtac-retroid.git "$HOME/gtac-retroid" && bash "$HOME/gtac-retroid/scripts/exe-version.sh"
```

After the script is on `main`:

```bash
git clone https://github.com/LardOn4Bacon/gtac-retroid.git "$HOME/gtac-retroid" && bash "$HOME/gtac-retroid/scripts/exe-version.sh"
```

## Proton smoke

`scripts/proton-smoke.sh` launches a 32-bit stand-in, `src/smoke/smoke-i686.exe`, under a Proton directory it finds in `compatibilitytools.d` or `steamapps/common`. The clone includes that exe (sha256 `64cc040b219626dd122fbbbc965e72fec37970cad7d47e75e89020dc189c4f7f`); the Pocket 6 has no mingw. Steam's toolmanifest writes `%verb%`. The script replaces that with `waitforexitandrun`. `--proton` picks the directory. Without it, the script tries `Proton 11.0 (ARM64)` first. That order is a choice, not the tool Steam selects for app 12210. The prefix is `~/.local/state/gtac-retroid/smoke-prefix`. It does not use the GTAC client prefix. `--dry-run` prints the command and does not start Proton. A later run that already has a good marker exits 0. Device behavior is untested.

Paste this on the Retroid. It prints the command and does not start Proton:

```bash
git clone -b cursor/proton-smoke-ca81 https://github.com/LardOn4Bacon/gtac-retroid.git "$HOME/gtac-retroid" && bash "$HOME/gtac-retroid/scripts/proton-smoke.sh" --dry-run
```

To run it, drop `--dry-run`. The log is under `~/.local/state/gtac-retroid/`. Success is a marker file there that contains `machine: I386` and `exit: 42`.

## GTA Connected client

`scripts/install-gtac-client.sh` downloads the client installer from `gtaconnected.com` and runs it in the Steam-independent GTAC prefix. The default is the library root plus `/gtac/prefix`. On the Pocket 6 that is `/run/media/armada/SR256/gtac/prefix`. `GTAC_PFX` and `--prefix` still override it. Steam `compatdata/12210` is not selected. The pinned file is the online installer linked as Grand Theft Auto Connected 1.10.2 on the downloads page: `https://gtaconnected.com/downloads/client/GTAC-Setup.zip` (sha256 `42559acc238f439ada6db52a3b84c317ca1803160cca73b7fba604fdc077719d`). Any other host is refused. The zip's `GTAC-Setup.exe` is Mod Launcher Installer, not NSIS and not Inno Setup, and the script passes that binary's `/silent` switch. If that does not leave a `Launcher.exe`, run again with `--gui` and complete the window. A prefix whose `install.manifest` already has a version line is left alone. The 2026-12-14 install landed in `drive_c/users/steamuser/AppData/Local/Jack's Mini Network/Grand Theft Auto Connected/`, and `--launch` changes to that directory before starting `Launcher.exe`. When a `GTAIV.exe` verifies as 1.0.8.0, the script sets the registry value `Game EXE Path` to a `Z:\` path. It also sets `HKCU\Software\Jack's Mini Network\Grand Theft Auto Connected` value `Game` to `gta:iv`, because a fresh install otherwise opens on GTA III. The installed version is `DisplayVersion` under `Uninstall\GTAC` in `pfx/user.reg`. `--no-fsync`, `--no-esync`, and `--availablevidmem` are off unless you pass them. Device behavior is untested.

Paste this on the Retroid. It prints the download and the Proton command and does not install:

```bash
git clone -b cursor/install-gtac-ca81 https://github.com/LardOn4Bacon/gtac-retroid.git "$HOME/gtac-retroid" && bash "$HOME/gtac-retroid/scripts/install-gtac-client.sh" --dry-run
```

To install, drop `--dry-run`. To start the launcher afterwards over SSH, using the session measured on 2026-12-14:

```bash
XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-1 DISPLAY=:0 bash "$HOME/gtac-retroid/scripts/install-gtac-client.sh" --launch
```

## Launch

Verified on device 2026-12-14 against a LAN server. On the KDE desktop, GTA IV under Proton 11.0 (ARM64) and FEX froze on the loading screen after 3 frames. Inside gamescope the menu ran at about 60 fps. Multiplayer frame rate has not been measured.

`scripts/gtac-launch.sh` wraps itself in gamescope only when `GAMESCOPE_WAYLAND_DISPLAY` is unset. In Steam Game Mode that variable is already set, so the script does not nest a second gamescope, and it keeps the `SteamGameId` Steam provided. Forcing `12210` there left only the Steam logo. Quick Join is `scripts/gtac-connect.sh`: it reads `host:port` from `~/.config/gtac-retroid/server` and runs `Launcher.exe /iv /connect host:port`. An empty file gets a commented example (`203.0.113.10:22000`) and the script stops. That address is documentation, not a server this repository contacts.

The Steam entry that starts the native RP6 launcher is **GTA Connected (RP6 Launcher)**. It runs `scripts/gtac-native.sh`, installed to `~/.local/share/gtac-retroid/gtac-native.sh`. That wrapper uses the same gamescope and controller setup as `gtac-launch.sh` (shared in `scripts/gtac-session.sh`), then starts `gtac-rp6-launcher` instead of `Launcher.exe`. Desktop mode wraps the UI in gamescope. Steam Game Mode does not nest a second gamescope. The native program picks a server and then replaces itself with `gtac-launch.sh`. **GTA Connected** still starts the original `Launcher.exe`. **GTA Connected (Quick Join)** still joins the server file. Whether the native entry runs inside Steam Game Mode is untested on device. If `gtac-rp6-launcher` is missing, the wrapper exits and writes the reason to `~/.local/state/gtac-retroid/native-*.log`.

`scripts/install-shortcuts.sh` installs the launch scripts under `~/.local/share/gtac-retroid/` and adds the three non-Steam shortcuts. New shortcuts use Armada's launch options, `/usr/libexec/armada/armada-game-launch %command%`. It does not remove shortcuts that are already in `shortcuts.vdf`, and it does not rewrite a shortcut whose exe path is already present. Close Steam first, or pass `--restart-steam`. The rear-button chat profile is described in [docs/CONTROLLER.md](docs/CONTROLLER.md). The 1280x720 pin is described in [docs/RESOLUTION.md](docs/RESOLUTION.md).

```bash
git clone -b cursor/gtac-launch-ca81 https://github.com/LardOn4Bacon/gtac-retroid.git "$HOME/gtac-retroid" && bash "$HOME/gtac-retroid/scripts/install-shortcuts.sh" --dry-run
```

## v1 installer

`scripts/install-v1.sh` runs the setup pieces that already exist: a preflight check, a verified 1.0.8.0 exe, the official GTA Connected client, the controller profile, the launch scripts, and the Steam shortcuts. It also sets five graphics bytes in the prefix `SETTINGS.CFG` and turns the GTA Connected snow mod off. The client, `SETTINGS.CFG`, and the snow key all use the same default prefix, `<library>/gtac/prefix`. If `fc-list` does not already show DejaVu Sans, it copies a `DejaVuSans.ttf` that is already on the machine into the user font directory. It does not download a font. The shortcuts step installs `gtac-native.sh` and the Steam entry **GTA Connected (RP6 Launcher)**, which starts the native launcher. An existing "GTA Connected" or "GTA Connected (Quick Join)" row is not rewritten. `GTAC_LAUNCHER_BIN` installs a built `gtac-rp6-launcher` that is an executable aarch64 ELF. If that variable is unset, nothing is installed yet, and `GTAC_LAUNCHER_SRC` is unset, the two device build outputs under `~/.cache/gtac-retroid-test/` are tried, the newer pr7 build first. Otherwise, when `GTAC_LAUNCHER_SRC` points at a local checkout of the separate gtac-rp6-launcher project, or that checkout sits beside this one, it builds with cmake. If the host has no cmake, that build runs inside the existing toolbox container `gtac-launcher-build` and does not create a container or install packages. It does not clone that repository. It does not download Proton, FEX, or DXVK, and it does not write `commandline.txt` (the 720p pin stays in `scripts/gtac-launch.sh`). Game files come only from the owner's Steam depot. GTA Connected, FEX-Emu, Wine, Proton, and DXVK are credited in [PLATFORM.md](PLATFORM.md). Untested on device. The native Steam entry has not been run in Steam Game Mode.

Paste this on the Retroid. It prints each step and writes nothing:

```bash
git clone -b cursor/fonts-launcher-ca81 https://github.com/LardOn4Bacon/gtac-retroid.git "$HOME/gtac-retroid" && bash "$HOME/gtac-retroid/scripts/install-v1.sh" --dry-run
```
