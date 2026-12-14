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

Display mode comes from `wayland-info` with no arguments. That reads the Wayland `wl_output` global, which KDE Plasma and Gamescope both publish, and it does not change the mode. The active mode is the one whose flags include `current`.
