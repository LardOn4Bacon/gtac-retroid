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

`scripts/exe-version.sh` reads Steam `libraryfolders.vdf` for app 12210 and, when `GTAIV.exe` is present, prints whether it is PE32 or PE32+ and its file version. The parser is Python 3's standard library. Wine is not used. The game is not installed on the device yet: the script then prints `not installed` and exits 0. It has not been run on the device.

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
