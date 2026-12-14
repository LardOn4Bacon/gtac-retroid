# gtac-retroid

GTA Connected (GTA IV) on a Retroid Pocket 6 running Armada OS.

The research notes, sources, and the ticket plan for v1 are in [PLATFORM.md](PLATFORM.md). This repository does not contain an installer yet.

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

## Launch

Verified on device 2026-12-14 against a LAN server. On the KDE desktop, GTA IV under Proton 11.0 (ARM64) and FEX froze on the loading screen after 3 frames. Inside gamescope the menu ran at about 60 fps. Multiplayer frame rate has not been measured.

`scripts/gtac-launch.sh` wraps itself in gamescope only when `GAMESCOPE_WAYLAND_DISPLAY` is unset. In Steam Game Mode that variable is already set, so the script does not nest a second gamescope, and it keeps the `SteamGameId` Steam provided. Forcing `12210` there left only the Steam logo. Quick Join is `scripts/gtac-connect.sh`: it reads `host:port` from `~/.config/gtac-retroid/server` and runs `Launcher.exe /iv /connect host:port`. An empty file gets a commented example (`203.0.113.10:22000`) and the script stops. That address is documentation, not a server this repository contacts.

`scripts/install-shortcuts.sh` installs both scripts under `~/.local/share/gtac-retroid/` and adds the two non-Steam shortcuts. It does not remove shortcuts that are already in `shortcuts.vdf`. Close Steam first, or pass `--restart-steam`.

```bash
git clone -b cursor/gtac-launch-ca81 https://github.com/LardOn4Bacon/gtac-retroid.git "$HOME/gtac-retroid" && bash "$HOME/gtac-retroid/scripts/install-shortcuts.sh" --dry-run
```
