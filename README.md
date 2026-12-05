# gtac-retroid

GTA Connected (GTA IV) on a Retroid Pocket 6 running Armada OS.

The research notes, sources, and the ticket plan for v1 are in [PLATFORM.md](PLATFORM.md). This repository does not contain an installer yet.

## Probe

`scripts/probe.sh` reads the device and writes a timestamped log under your home directory, then prints that path. It records os-release, architecture, page size, the running user's passwd entry, session type, display mode, `vulkaninfo --summary`, whether `VK_EXT_map_memory_placed` is present, InputPlumber targets, and Proton and FEX paths. Device behavior is untested on device.

The repository is private, so clone it while signed in to GitHub. A signed-out download of the raw script is rejected.

The probe is on branch `cursor/read-only-probe-ca81` until that pull request merges. On the Retroid:

```bash
git clone -b cursor/read-only-probe-ca81 https://github.com/LardOn4Bacon/gtac-retroid.git "$HOME/gtac-retroid" && bash "$HOME/gtac-retroid/scripts/probe.sh"
```

After the probe is on `main`:

```bash
git clone https://github.com/LardOn4Bacon/gtac-retroid.git "$HOME/gtac-retroid" && bash "$HOME/gtac-retroid/scripts/probe.sh"
```

Downloading `scripts/probe.sh` from the file page on that same branch, or from `main` after the merge, while signed in, then running `bash probe.sh`, is the same check.

Display mode comes from `wayland-info` with no arguments. That reads the Wayland `wl_output` global, which KDE Plasma and Gamescope both publish, and it does not change the mode. The active mode is the one whose flags include `current`.
