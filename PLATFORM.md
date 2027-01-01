# Platform notes: GTA Connected on the Retroid Pocket 6

Research date: 2026-12-05. This file is the plan for v1. It does not install anything.

v1 is one idempotent command, logging to a file, that sets up x86 translation, Proton, DXVK, the GTA Connected client, a controller profile (menus, driving, combat, phone, text chat on a rear button, on-screen keyboard), and a Gamescope / Steam launcher entry. Game files come only from the owner's Steam account. See [What this repository will not do](#what-this-repository-will-not-do).

A fact without a link was not found. It is marked **unknown**, with the check that would settle it. A frame rate printed below is somebody else's report. Nothing in this file is a measurement, or an estimate, for this Retroid Pocket 6.

## Answers

**Supported game build.** The GTA Connected wiki lists GTA IV executables 1.0.6.0, 1.0.7.0, and 1.0.8.0, and says a Steam or Rockstar Launcher install requires the retail 1.0.7.0 or 1.0.8.0 patch ([Games & Versions](https://wiki.gtaconnected.com/GamesAndVersions)). The same wiki's Complete Edition page tells you to keep the Complete Edition tree and point the launcher at `GTAIV\Retail\GTAIV.exe` from a 1.0.8.0 archive (1.0.7.0 is the other choice) ([Patching GTA IV](https://wiki.gtaconnected.com/DowngradingIV)). Client 1.10.1 (2026-11-04) still treats 1.0.7.0 and 1.0.8.0 as the builds whose behaviour it matches, and it also ships Complete Edition-specific fixes ([client history](https://gtaconnected.com/versions/client/)). Whether client 1.10.2 accepts the Complete Edition `GTAIV.exe` that Steam installs today is **unknown** until that launcher's own executable check is run on the owner's files. The plan of record is a retail 1.0.7.0 or 1.0.8.0 executable.

**Depot rollback.** Yes, of the owner's own Steam copy, if the launcher rejects the Complete Edition executable. A Steam community guide (June 2026) prints `download_depot 12210 12211 7948020046445760716` and calls that manifest the 2018-05-02 standalone build, game version 1.0.8.0 ([guide](https://steamcommunity.com/sharedfiles/filedetails/?id=3749927783)). SteamDB lists the same manifest id for depot 12211 with seen date 2 May 2018, and lists app 12210 as Grand Theft Auto IV: The Complete Edition ([depot 12211 manifests](https://steamdb.info/depot/12211/manifests/)). The version string inside that depot was behind SteamDB's sign-in wall on this pass, so the owner confirms the exe's file version after the download. This repository will not download the wiki's patch archive or any other copy of the game.

**Stack to test first.** The one Armada already documents as installed: native ARM64 Steam, FEX for x86 translation, and CachyOS Proton 11, which brings Wine and DXVK ([Armada](https://armadaos.dev/), [Using Armada](https://armadaos.dev/using-armada/)). GTA IV's `GTAIV.exe` samples that have been published as PE dumps are 32-bit, and DXVK's D3D9 path is the graphics path, because the game is Direct3D 9.0c. Box64 stays a fallback experiment. Details are in [Emulation stack](#emulation-stack).

**Best reported handheld result.** On 1 August 2025 a Winlator CMOD poster wrote that a Snapdragon 8 Gen 2, running GTA IV Complete Edition "v1.2.0.59" under FEX (WOW64 unchecked), Turnip 25.1.0, and DXVK 2.3.1, was "getting 50-60 fps" without screen recording, at medium settings with shadows off ([r/winlator](https://www.reddit.com/r/winlator/comments/1mf7s53/ultimate_guide_for_gta_iv_on_cmod_v13_running/)). That is Android, a different Complete Edition build from the retail executable this plan uses, and it is not GTA Connected. No GTA Connected session on Snapdragon, Turnip, or Armada was found. There is no frame-rate estimate for this device.

## What this repository will not do

- It will not download, mirror, or commit Grand Theft Auto IV files. The only acceptable copy is one Steam delivers to the owner's account ([Steam guide](https://steamcommunity.com/sharedfiles/filedetails/?id=3749927783), and the rule for this repo).
- It will not recommend a crack, a SecuROM or GFWL bypass, a third-party `xlive.dll`, a downgrader that replaces the executable with somebody else's file, a cheat, or an exploit. The June 2026 Steam guide also tells its readers to use FusionFix's Legacy Addon to disable GFWL. This plan stops before that step. If the owner's 1.0.8.0 depot build will not start, that is a recorded result, and the next decision is a separate ticket.
- It will not open issues, pull requests, or comments on GTA Connected, FEX-Emu, Box64, Wine, DXVK, Proton, Mesa, or Armada.

GTA Connected's client 1.10.1 notes include the line "The game's piracy lag is turned off" ([client history](https://gtaconnected.com/versions/client/)). That is quoted only to record that the client patches the game process. It is not a reason to use a pirated copy.

## Device

The hardware product page and the OS the owner runs are different things. Retroid's product page lists Android 13, a Snapdragon 8 Gen 2, an Adreno 740 at 680 MHz, 8 GB or 12 GB LPDDR5x, a 5.5 inch 1080p 120 Hz AMOLED, analog L2/R2, hall sticks, and active cooling ([Retroid Pocket 6](https://www.goretroid.com/products/retroid-pocket-6-handheld)). Armada lists the Retroid Pocket 6 as SM8550 ([supported devices](https://armadaos.dev/devices/supported-devices/)).

The installed OS was measured over SSH on 2026-12-03 and written up in the owner's OpenSpades fork ([PORTING.md at `63bbfeca`](https://github.com/LardOn4Bacon/openspades/blob/63bbfecaac27dd1dbf60f0824c74796a3747131a/PORTING.md)):

| Fact | Source | Notes |
| --- | --- | --- |
| Armada `20261116.298ad1a`, `ID_LIKE=fedora`, `VERSION_ID=44` | PORTING.md, `/etc/os-release` that day | The public Armada release notes on the downloads page are for image 20261109, not 20261116 ([downloads](https://armadaos.dev/downloads/)). |
| Login name `armada` | PORTING.md | Home directory path was not recorded there. |
| freedreno, FD740, OpenGL 4.6 core and compatibility, Mesa 26.3.0, GLSL 4.60; OpenGL ES 3.2. A second EGL device was llvmpipe. | PORTING.md, `eglinfo -B` | Wayland and X11 `eglInitialize` failed in that SSH session, which the notes say is expected with no display. |
| Mesa package set includes Turnip and SM8550 Freedreno patches | PORTING.md, citing [armada-packages `mesa/build.sh`](https://github.com/armada-os/armada-packages/blob/main/mesa/build.sh) and [PATCHES.md](https://github.com/armada-os/armada-packages/blob/main/mesa/PATCHES.md) | `vulkaninfo` was not run. Turnip working on this unit is **unknown**. |
| Game Mode is Gamescope, Desktop Mode is KDE Plasma | [Armada](https://armadaos.dev/), [desktop mode](https://armadaos.dev/using-armada/desktop-mode/) | `$XDG_SESSION_TYPE` was not measured. PORTING.md says the SSH login had no graphical session. |
| Two rear buttons on `gpio-keys`: `BTN_Z` (309) and `BTN_C` (306). The same node also reports `KEY_VOLUMEUP`. | PORTING.md, measured on the device | InputPlumber grabs the node. On the `xbox-series` target those buttons never appear. `xbox-elite` emits `BTN_TRIGGER_HAPPY7` for `BTN_Z` and `BTN_TRIGGER_HAPPY5` for `BTN_C`. `armada-controller-type.service` puts `xbox-series` back on the next boot. Image 20260907's notes say "Added rear-button support for Retroid Pocket 6" ([downloads](https://armadaos.dev/downloads/)). The later 20261116 measurement still found the buttons dropped while the live target was `xbox-series`, so that changelog line does not mean the buttons reach a game on the Series target. |

### Probe, 2026-12-05

`scripts/probe.sh` was run on the device. The saved output, with the Vulkan `deviceUUID` and `driverUUID` lines removed, is [tests/fixtures/probe/device-20261205.log](tests/fixtures/probe/device-20261205.log). The run's missing-command section is `none`. `$XDG_SESSION_TYPE` was `tty` and `WAYLAND_DISPLAY` was unset; the script then queried the `wayland-1` socket.

| Fact | What that log shows |
| --- | --- |
| Account | `getent passwd` for the running user: `armada`, home `/var/home/armada`, shell `/bin/bash`. |
| Arch and page size | `uname -m` is `aarch64`. `getconf PAGE_SIZE` is `4096`. |
| Panel | `wl_output` name `DSI-1`, description "Built-in Screen". Current mode `1080x1920` at `120.000 Hz`, `output_transform` 90°, scale 2, physical size 120×68 mm. The same output's `xdg_output` logical size is 1280×720. The globals include `org_kde_plasma_shell` and `kde_output_management_v2`, so this socket is KDE Plasma (Desktop Mode), not Gamescope. |
| Vulkan | GPU0 is `Turnip Adreno (TM) 740`, Mesa 26.3.0, driver name `turnip`. GPU1 is llvmpipe, Mesa 26.3.0. The extension check prints `result: yes` for `VK_EXT_map_memory_placed`. |
| InputPlumber | `inputplumber 0.83.0`. Device 0 targets are `keyboard`, `ds5-edge` (Sony DualSense Edge), and `mouse`. `xbox-series` is not in that list. |
| FEX | On `PATH`: `/usr/bin/FEX`, `/usr/bin/FEXBash`, `/usr/bin/FEXRootFSFetcher`, `/usr/bin/FEXServer`. No `FEXInterpreter`. The FEX library-directory search found none. `FEX --version` exited 248 and stderr said `--version: command not found`. On this build that argument is a guest program name, not a version flag, so the FEX version string is still **unknown**. |
| Proton | `/usr/share/steam/compatibilitytools.d/proton-cachyos-11.0-arm64`, version file `1791145021 cachyos-11.0-20261005-slr`. User tools, each also listed via `~/.steam/root` and `~/.steam/steam`: `GE-Proton11-7-ESO-BNet-arm64` (`1789520806 GE-Proton11-7-ESO-BNet-arm64-v0.4.0`), `Proton-CachyOS Latest-arm64` (`1792526967 cachyos-11.0-20261015-slr`), `Proton-GE Latest-aarch64` (`1792433767 GE-Proton11-11`). |

### Installed executable, 2026-12-06

Jhmaal ran `scripts/exe-version.sh` on the device. The output is [tests/fixtures/exe/device-20261206.txt](tests/fixtures/exe/device-20261206.txt):

```
path: /run/media/armada/SR256/steamapps/common/Grand Theft Auto IV/GTAIV/GTAIV.exe
layout: complete-edition
machine: PE32
file version: 1.2.0.59
```

The Steam library that holds the game is on the SD card, `/run/media/armada/SR256/steamapps`, not under `~/.local/share/Steam`. The file is Complete Edition 1.2.0.59, PE32. The versions wiki still lists 1.0.6.0, 1.0.7.0, and 1.0.8.0, so this installed build is not one of those.

### Depot download, 2026-12-14

Measured on the device, image Armada `20261205`, Steam client `steamrtarm64` (`-steamdeck`, arm64). `download_depot 12210 12211 7948020046445760716` did not write under a library `steamapps/content`. Steam's console line was:

```
Depot download complete : "/var/home/armada/.local/share/Steam/steamrtarm64\steamapps\content\app_12210\depot_12211" (manifest 7948020046445760716)
```

The internal `/var/home` filesystem is 92 GB. It filled to 100% at about 10.6 GB written of the 14.3 GB Steam was fetching. Steam then looped `Assertion Failed: CDepotDownloadMgr::BYldRequestDepotChunks: same chunk requested twice for depot 12211` and logged `Depot download complete` at 07:41 for an incomplete tree. A 8 December attempt failed the same way. That "complete" line is not proof the depot is whole.

The hand fix, after quitting Steam, was to move `steamrtarm64/steamapps/content` to `/run/media/armada/SR256/steamapps/content` and symlink the old path at the SD directory. The same `download_depot` command then resumed and finished at 08:20. The SD card was write-bound: Steam's rate sat at 0 Mbps while the flush ran. The flush rate is an estimate from that session, about 13 MB/s, not a timed benchmark. `--fetch` copied to `/run/media/armada/SR256/gtaiv-1080/GTAIV` and verified PE32 file version 1.0.8.0. A second run printed `verified 1.0.8.0 already` and `nothing to copy`, and exited 0 with no further copy (measured, about 0 seconds). The finished depot is 15 GB (measured). 1.0.8.0 for `GTAIV.exe` came from depot 12211 alone (measured for that file; other files in the tree were not versioned one by one). The copy rate onto the SD card is an estimate, about 0.8 GB/min.

InputPlumber's live target on this boot was `xbox-elite`. The 2026-12-05 probe, on image `20261116`, had listed `ds5-edge` instead. Both readings are measurements of the boot they came from.

`scripts/fetch-108.sh` now also looks under `<steam-root>/steamrtarm64/steamapps/content`, refuses to print the download steps when the receiving filesystem or the destination has under 16 GB free (16 GB is a margin over Steam's 13678 MB / 5258 files, not a second measurement), and treats a short file count, a short byte count, or a leftover `state_12210_12211.patch` as incomplete even if Steam logged complete. `--content-to` does the symlink move only while Steam is not running.

### Proton directories, 2026-12-14

Measured on the same boot as the depot notes above (Armada `20261205`, Fedora 44 aarch64). `wine`, `wine64`, `box64`, `umu-run`, and `proton` were not on `PATH`. `/usr/bin` has `FEX`, `FEXBash`, `FEXServer`, and `FEXRootFSFetcher`, and does not have `FEXInterpreter`. `/usr/bin/protontricks` and `/usr/bin/winetricks` exist. The Steam client is the native arm64 one (`steamrtarm64`). Steam's root is `~/.local/share/Steam`. Free space that day was about 15 GB on `/var/home` and about 25 GB on the SD card.

`~/.local/share/Steam/compatibilitytools.d` contained `Proton-CachyOS Latest-arm64`, `Proton-GE Latest-aarch64`, `GE-Proton11-7-ESO-BNet-arm64`, and `pz-arm64`. `~/.local/share/Steam/steamapps/common` contained `Proton 11.0 (ARM64)`, `Proton Experimental (ARM64)`, `Proton - Experimental`, `FEX-Emu`, `SteamLinuxRuntime_4-arm64`, `SteamLinuxRuntime_4`, and `SteamLinuxRuntime_soldier`. The SD library `/run/media/armada/SR256` held the Complete Edition (app 12210) and the prefix `steamapps/compatdata/12210`. The verified 1.0.8.0 copy was `/run/media/armada/SR256/gtaiv-1080/GTAIV/GTAIV.exe`. After the owner removed Steam's GTA IV copy, that Steam prefix was gone. The GTAC client prefix was rebuilt at `/run/media/armada/SR256/gtac/prefix` (compat-data layout: the Wine prefix is `pfx/`). The game stays at `/run/media/armada/SR256/gtaiv-1080/GTAIV`. Scripts now default to `<library>/gtac/prefix`. `GTAC_PFX` still overrides. Device behavior of that repo default is untested; the same path was set up by hand on 2026-12-31 and the launcher opened from it.

`scripts/proton-smoke.sh` tries `Proton 11.0 (ARM64)` first when `--proton` is omitted. That is a choice: Armada's homepage names CachyOS Proton 11, and this directory is the installed Valve-named Proton 11 on the device. It is not a measurement of the tool Steam selects for app 12210. The script reads `toolmanifest.vdf` and, when `require_tool_appid` is set, `appmanifest_<id>.acf` for that runtime's `installdir`. It does not read Steam's login or config files. The smoke prefix is `~/.local/state/gtac-retroid/smoke-prefix`, not the GTAC client prefix and not `compatdata/12210`.

### Proton smoke, 2026-12-14

At 10:33 PT the owner ran `scripts/proton-smoke.sh` on the Pocket 6. The selected Proton was `Proton 11.0 (ARM64)`, launched through Steam Linux Runtime's `_v2-entry-point`. That toolmanifest, and the Proton toolmanifest, contain the placeholder `%verb%`. The script passed the placeholder through unchanged. Proton exited 1 and printed `Proton: Need a verb.`

The same command with `%verb%` replaced by `waitforexitandrun` then succeeded. The argv was `_v2-entry-point --verb=waitforexitandrun --`, then `Proton 11.0 (ARM64)/proton waitforexitandrun`, then `smoke-i686.exe --marker=Z:\...`. The process exit was 42. The marker contained `machine: I386` and `exit: 42`. The run took about 8 seconds. The log included `ntsync: up and running.` Creating the prefix also logged `Error while copying ... amdxcffx64.dll: No such file or directory`. That copy error did not stop the run. The device has no mingw. The stand-in used for this measurement was built on the device. The repository commits `src/smoke/smoke-i686.exe` so a clone does not need a compiler. Its sha256 is `64cc040b219626dd122fbbbc965e72fec37970cad7d47e75e89020dc189c4f7f`. The script revision that performs the `%verb%` substitution has not been re-run on the device.

### Client install, 2026-12-14

From 10:33 to 10:37 PT the owner ran the client installer in the app 12210 prefix at `/run/media/armada/SR256/steamapps/compatdata/12210`, with `Proton 11.0 (ARM64)` through `SteamLinuxRuntime_4-arm64`'s `_v2-entry-point`, verb `waitforexitandrun`, and `SteamAppId` and `SteamGameId` both 12210. The zip and `GTAC-Setup.exe` sha256 values matched the pins. `GTAC-Setup.exe /silent` finished headless, exit 0, in about one minute, with no window.

The install directory was `C:\users\steamuser\AppData\Local\Jack's Mini Network\Grand Theft Auto Connected\`, not Program Files. `install.manifest` line 1 was `ModLauncherInstaller 1` and line 2 was `1.10.2`. The files were `Client.dll`, `GTAC.pak`, `GTACRenderer.exe`, `GTACRenderer64.exe`, `Launcher.exe`, `ScriptingHost.exe`, `Updater.exe`, `xlive.dll`, `mozjs-140.dll`, `SDL2.dll`, `sqlite3.dll`, `WebView2Loader.dll`, `dbghelp.dll`, `update.rpf`, `resources.xml`, `resources/freecam.tar`, `resources/speedometer.tar`, and `Uninstall.exe`. Proton also wrote `pfx/drive_c/proton_shortcuts/*.desktop` and a Start Menu `.lnk`. The install writes `HKCU\Software\Jack's Mini Network\Grand Theft Auto Connected` value `Installation Directory`, and an `Uninstall\GTAC` key whose `DisplayVersion` is `1.10.2`. Idempotence uses that `DisplayVersion`. `install.manifest` line 2 is the same version and is how the script finds `Launcher.exe` when the registry key is absent.

Starting `Launcher.exe` with a working directory other than that install directory opened a Wine dialog, `Unable to open Launcher.xml`. Starting it from the install directory opened the launcher, which said `Connected to server listing` and listed public servers. The default Game tab was Grand Theft Auto III. `Launcher.xml` was not in the install directory after that launch. The installer now writes `HKCU\Software\Jack's Mini Network\Grand Theft Auto Connected` value `Game` as `gta:iv`.

At 10:48 PT the owner saved settings from the GUI. The game path is not `Launcher.xml`. It is in `pfx/user.reg`, key `HKCU\Software\Jack's Mini Network\Grand Theft Auto Connected\Grand Theft Auto IV`, value `Game EXE Path` (`REG_SZ`). The saved data was `D:\gtaiv-1080\GTAIV\GTAIV.exe`. The prefix's `dosdevices` map `d:` to `/run/media/armada/SR256` and `z:` to `/`. Proton creates `d:`. `Z:` is the stable path, so the script writes a `Z:\` path and only when `GTAIV.exe` verifies as file version 1.0.8.0. The same save wrote `HKCU\Software\Jack's Mini Network\Grand Theft Auto Connected\Mods\DisableStoryMode` value `Enabled` as `dword:1`, and a `Mods\DiscordRichPresence` key. The script does not write those Mods values.

`Launcher.exe` on that install contains the strings `Version 59 of Grand Theft Auto IV: The Complete Edition is not currently supported.`, the same sentence for versions 32 and 43, and `Patch 1..8 ... not currently supported`. That is string evidence from the binary that Complete Edition 1.2.0.59 is rejected. It is not a message from a GUI run.

That 12210 prefix was created by GE-Proton11-11. Proton 11.0 logged `Upgrading prefix from GE-Proton11-11 to 11.0-100` and `Prefix has an invalid version?!` and continued. During the upgrade it also logged `wine: failed to start C:\windows\sysarm32\rundll32.exe: c0000135`. That rundll32 line was harmless for this install. The script reads the prefix `version` and `config_info` files and prefers the Proton those files name. If the chosen Proton does not match, it warns and continues. The 2026-12-14 measurement used the Steam `compatdata/12210` prefix. Later installs use `<library>/gtac/prefix`.

A headless screenshot on this KDE session works with `spectacle -b -n -f -o file.png` and `XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-1 DISPLAY=:0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus`. That is a test aid. The install script does not take screenshots.

Reconciled differences:

- **Panel size.** The product page says 5.5 inch, 1080p, 120 Hz. It does not print `1920x1080`. PORTING.md's 2026-12-03 device check says the panel's pixel size was not measured, and a later section of that file once calls the panel 7 inch. Treat 7 inch as a mistake in that note. The 2026-12-05 probe log is the measurement: hardware mode 1080×1920, rotated 90°, 120 Hz, scale 2, 120×68 mm, with a 1280×720 logical size. Later tickets use that log, not a 1920×1080 assumption.
- **Home directory.** `getent passwd` on the device printed `/var/home/armada`. That matches this repo's brief. PORTING.md had the login `armada` and did not record the path.
- **Mesa, InputPlumber, FEX, and Proton.** Image 20261109's release notes list Mesa 26.2.6 and InputPlumber 0.83.0 ([downloads](https://armadaos.dev/downloads/)). The 20261116 unit's earlier `eglinfo` reported Mesa 26.3.0, and the probe log repeats Mesa 26.3.0 for Turnip and llvmpipe. InputPlumber in the log is 0.83.0. Proton version files are in the table above. The FEX version string was not printed, because `FEX --version` is not a version query on this build.
- **Upstream Mesa docs versus this GPU.** The Mesa freedreno page fetched on 2026-12-05 still describes Freedreno as the GL driver for Adreno 2xx–6xx, up to OpenGL 4.5, and Turnip as a Vulkan 1.3 driver for Adreno 6xx ([freedreno](https://docs.mesa3d.org/drivers/freedreno.html)). The device's `eglinfo` reported OpenGL 4.6 on FD740. Armada's Mesa patch list includes an A740 workaround for "GPU translation-fault storms" that disables Turnip sparse-queue cross-sync ([PATCHES.md](https://github.com/armada-os/armada-packages/blob/main/mesa/PATCHES.md)). Use the device log and the Armada patch list for this GPU. The upstream docs page does not mention A740.

Armada describes itself as SteamOS-like Linux for ARM64 handhelds, built on Fedora bootc, with device support from ROCKNIX, and with native ARM64 Steam, FEX, CachyOS Proton 11, and a KDE desktop ([Armada](https://armadaos.dev/), [credits](https://armadaos.dev/project/credits/)). Its overview says FEX and CachyOS Proton 11 are set up so that most Steam games install and launch with no extra setup ([Using Armada](https://armadaos.dev/using-armada/)).

## Launch, verified on device 2026-12-14 (LAN server)

In the KDE desktop session, GTA IV under Proton 11.0 (ARM64) and FEX froze on the loading screen. Presentation stopped after 3 frames. The same launch inside gamescope reached the menu at about 60 fps. Multiplayer frame rate has not been measured.

Steam Game Mode is already inside gamescope, so `scripts/gtac-launch.sh` does not start a second one. It also does not replace `SteamGameId` when that variable is already set. Forcing `SteamGameId=12210` left only the Steam logo, because gamescope focuses the window whose id matches the shortcut. With Steam's own id left in place, Quick Join started from Game Mode and joined a LAN server. After Start at the GTA IV menu, `Launcher.exe /iv /connect host:port` joins that server. The client log showed the server's `/resources` path being fetched. The server address is not stored in this repository. `scripts/gtac-connect.sh` reads `~/.config/gtac-retroid/server`. An empty file is filled with a commented example and the script stops.

`scripts/install-shortcuts.sh` copies the launch scripts to `~/.local/share/gtac-retroid/` and adds non-Steam shortcuts named "GTA Connected", "GTA Connected (Quick Join)", and "GTA Connected (RP6 Launcher)" in each Steam user's `shortcuts.vdf`. The RP6 entry runs `gtac-native.sh`. It keeps every shortcut that was already there. Steam has to be closed first.

## Supported GTA IV builds

### What GTA Connected publishes

Current client listed on the downloads page: 1.10.2, "fully compatible with Windows XP or later" ([downloads](https://gtaconnected.com/downloads/)). The homepage says the project "Support[s] Windows XP and WINE" and covers GTA III, Vice City, San Andreas, and GTA IV ([gtaconnected.com](https://gtaconnected.com/)). The version history dates 1.10.2 at 2026-11-10 and 1.10.1 at 2026-11-04 ([client history](https://gtaconnected.com/versions/client/)).

The versions wiki, fetched 2026-12-05, lists these GTA IV game versions and no others ([Games & Versions](https://wiki.gtaconnected.com/GamesAndVersions)):

- 1.0.6.0
- 1.0.7.0
- 1.0.8.0
- Steam: requires the retail 1.0.7.0 or retail 1.0.8.0 patch
- Rockstar Launcher: requires the retail 1.0.7.0 or retail 1.0.8.0 patch

The Complete Edition instructions say the edition already contains every episode in one directory. They tell the reader to download a 1.0.8.0 archive (recommended) or a 1.0.7.0 archive, extract a `Retail` folder, and place that folder inside the existing `GTAIV` directory without overwriting it. The launcher's Game EXE Path is then `GTAIV\Retail\GTAIV.exe`. The Steam example path in the wiki is `C:\Program Files (x86)\Steam\steamapps\common\Grand Theft Auto IV\GTAIV\Retail\GTAIV.exe`. The page says the original files stay in place, Steam or the Rockstar Launcher will not overwrite `Retail`, and GTA Connected uses only that folder ([Patching GTA IV](https://wiki.gtaconnected.com/DowngradingIV)). The general downgrade page points GTA IV at that article and does not offer a single-file exe swap for IV ([Downgrading](https://wiki.gtaconnected.com/Downgrading)).

The player FAQ says a Steam, Rockstar Launcher, or disc copy can be used, and points at the downgrade page for a downgraded exe ([FAQ](https://wiki.gtaconnected.com/FAQ)).

Client notes that mention Complete Edition or the retail patches, from [the version history](https://gtaconnected.com/versions/client/):

- 1.2.0 (2020-10-06): "Fixed episode scanning logic so it supports Complete Edition and retail layouts."
- 1.5.22 (2023-11-05): removed the option "Enable Complete Edition radio" because it detects automatically.
- 1.6.0 (2024-01-07): "Verify game executable when browsing in the launcher" and "Acknowledge the newest Grand Theft Auto IV: The Complete Edition version."
- 1.6.3 (2024-01-28): "All executables are now large address aware which means on 64-bit systems 4 GB of memory can be used by GTAC."
- 1.6.11 (2024-06-15): "Fix EFLC 1120 not being recognised." The history does not expand "1120" into a dotted version. What 1120 means is **unknown**.
- 1.10.1 (2026-11-04): a Complete Edition radio-station fix; "Everything that worked on 1.0.8.0 alone now works on 1.0.7.0 too"; "Sessions, sockets, the player's identity and achievements go through the launcher's xlive.dll."
- 1.10.2 (2026-11-10): "Fixed GTAC failing to start (or crashing under Wine) when the game's folder has a DLL with the same name as one of GTAC's, such as a GFWL replacement's xlive.dll: GTAC's own DLLs are loaded first now."

"Acknowledge the newest Complete Edition version" does not say the Complete Edition executable is itself a supported multiplayer binary. The page that tells a Complete Edition owner what to click still points at `Retail\GTAIV.exe`.

### Conflicts, kept as conflicts

- A server forum post (10 August 2023, author Mark4, not the GTA Connected wiki) says patches above 1.0.6.0 work, that "anything past 1.20 is supported," that Complete Edition "latest is 1.2.0.32," and that downgrading is not required ([Argonath RPG forum](https://forum.argonathrpg.eu/t/gta-connected-installation-guide-troubleshooting/131172)). That disagrees with the versions wiki as fetched in 2026. The wiki is the plan of record. The forum claim is a reason to spend one device check on the Complete Edition exe, not a reason to skip the retail executable.
- PCGamingWiki's network table says to use GTA Connected for 1.0.7.0 and 1.0.8.0, and names a different client for the Complete Edition ([PCGamingWiki](https://www.pcgamingwiki.com/wiki/Grand_Theft_Auto_IV)). That table matches the versions wiki and is silent on the later Complete Edition lines in the GTA Connected changelog. This repository is about GTA Connected.
- A mod-pack site says the Complete Edition build that Steam and the Rockstar launcher "install and keep up to date today" is 1.2.0.59 ([Liberty Garage](https://libertygrage.github.io/help/game-versions.html)). A PE report of one uploaded `GTAIV.exe` shows `PE32 executable (GUI) Intel 80386`, `FileVersion` 1.2.0.59, and a compile timestamp of 2023-01-27 ([Gridinsoft report](https://gridinsoft.com/online-virus-scanner/id/08759a5516f9837920ea504436236bbab89d0826a8e4d04ff106345177b5345d)). Another sample is 1.2.0.43, `IMAGE_FILE_MACHINE_I386`, large-address aware, PDB path `x:\gta\build\GTA4_Win32_Final.pdb` ([Manalyzer](https://manalyzer.org/report/f2139278a370493cc99993b6bad4e033fe161dfb3a1b65e11bb87da4f188242d)). These are reports about files somebody uploaded. The owner's install was read on 2026-12-06: Complete Edition `GTAIV.exe` at `/run/media/armada/SR256/steamapps/common/Grand Theft Auto IV/GTAIV/GTAIV.exe`, PE32, file version 1.2.0.59 ([tests/fixtures/exe/device-20261206.txt](tests/fixtures/exe/device-20261206.txt)).

PCGamingWiki, on the retail patches themselves: Social Club is not required to run 1.0.6.0, 1.0.7.0, or 1.0.8.0. The March 2020 Steam update replaced the previous game with the Complete Edition, added Rockstar Games Launcher DRM, removed Games for Windows - LIVE and SecuROM, and removed official multiplayer. Patches after 1.0.8.0 exist only for the digital versions; the first of those was referred to as "1.20", and later builds use a 1.2.x.x numbering ([PCGamingWiki](https://www.pcgamingwiki.com/wiki/Grand_Theft_Auto_IV)).

### Depot ids that a source actually prints

From the June 2026 Steam guide, for an account that can still download the old depot ([guide](https://steamcommunity.com/sharedfiles/filedetails/?id=3749927783)):

| Piece | Id | What the guide says it is |
| --- | --- | --- |
| App | 12210 | GTA IV, which SteamDB now titles Grand Theft Auto IV: The Complete Edition ([app depot list via the manifest page](https://steamdb.info/depot/12211/manifests/)) |
| Depot | 12211 | "Grand Theft Auto IV Data" on SteamDB |
| Manifest | 7948020046445760716 | 2018-05-02, called game version 1.0.8.0 by the guide |

SteamDB's "previously seen manifests" row for that id is dated 2 May 2018 – 14:05:06 UTC. The manifest SteamDB displayed as current when the page was fetched was `8070600747380932868`, dated 10 April 2024, build id 14009960, last public update 11 June 2024 ([depot 12211 manifests](https://steamdb.info/depot/12211/manifests/)). SteamDB did not show `version.txt` without a Steam sign-in. A separate write-up of the same command says the files landed under the Steam `steamapps/content/app_12210/depot_12211` tree and that the exe was at `GTAIV/GTAIV.exe` inside that tree ([CachyOS notes, 2026-10-24](https://www.nickstambaugh.dev/posts/gta-iv-cachyos)).

The same guide also prints `download_depot 12220 12221 3724368639462495704` for standalone Episodes from Liberty City, which it calls app 12220, depot 12221, and game version 1.1.3.0. v1 does not need that download. The Complete Edition already includes the episodes ([PCGamingWiki](https://www.pcgamingwiki.com/wiki/Grand_Theft_Auto_IV)), and the GTA Connected page says the retail folder is what the launcher runs ([Patching GTA IV](https://wiki.gtaconnected.com/DowngradingIV)).

The guide's command is Steam's own console, while logged in. The guide describes the download for an account that owns the game, and it tells the reader to move the downloaded `GTAIV` folder somewhere other than the depot directory. It does not say the Complete Edition files have to remain installed. Whether `download_depot` still runs after Steam uninstalls app 12210 is **unverified**. `scripts/fetch-108.sh` keeps the verified 1.0.8.0 tree outside `steamapps` (on the SD card drive when that is where the library is) and does not delete the Complete Edition folder. `--remove-ce` only opens Steam's own `steam://uninstall/12210` ([Steam browser protocol](https://developer.valvesoftware.com/wiki/Steam_browser_protocol)). The default is to leave the current install alone.

No source read for this note names a second GTA IV data depot, such as 12212, as part of manifest `7948020046445760716`. SteamDB's page for depot 12211 calls that depot "Grand Theft Auto IV Data" and lists `GTAIV/GTAIV.exe` inside it ([depot 12211](https://steamdb.info/depot/12211/)). The script polls only `depot_12211`. The guide's separate Episodes from Liberty City command stays out of v1.

DepotDownloader ([SteamRE/DepotDownloader](https://github.com/SteamRE/DepotDownloader)) is a third-party program that logs into Steam as the owner. It is optional. This repository does not run it, and the wrapper does not accept a username or password. The acceptance check is still the owner's login, these three ids, and file version 1.0.8.0. Credentials do not go in the repo, the log, or a command line that would be committed.

The wiki's "download the patch" links were not followed. Those archives are not a source this repository will fetch.

### Bitness

Published `GTAIV.exe` dumps above are PE32 / Intel 80386. A Wine log write-up of the Complete Edition distinguishes `PlayGTAIV.exe` (PE32+, x86-64) from `GTAIV.exe` (PE32, i386) ([gtaiv-apple-silicon](https://github.com/Calebe-Dev/gtaiv-apple-silicon)). A 2019 sandbox report of a file whose version resource says 1.0.8.0 also calls it a PE32 Intel 80386 executable ([Hybrid Analysis](https://hybrid-analysis.com/sample/3d90e7c516fa450ca002e5031e62c0f66b404590f33e6cc9793b0da4fffbfd0f/5e01460bb6f08e1f73742b0d)).

The GTA Connected client's own PE machine type was not found on a public page. Version 1.6.3 says every executable is large-address aware and can use 4 GB on a 64-bit system ([client history](https://gtaconnected.com/versions/client/)). That is the wording used for 32-bit LAA binaries. Confirm with `file` on the installed `Launcher.exe` after ticket 6.

PCGamingWiki's API row for the game is Direct3D 9.0c. Its minimum GPU row says "DirectX 9.0c compatible" ([PCGamingWiki](https://www.pcgamingwiki.com/wiki/Grand_Theft_Auto_IV)).

## Emulation stack

### First stack to test

Armada's current overview says FEX and CachyOS Proton 11 are already set up, and that Steam games are installed and launched from there ([Using Armada](https://armadaos.dev/using-armada/)). The homepage calls the Steam client the ARM64 one ([Armada](https://armadaos.dev/)). The 20260817 image notes say Armada was "Updated for Steam's integrated FEX flow" and that "FEX Multiblock [was] enabled by default." The 20261109 notes say x86 Linux games use the host OpenGL and Vulkan drivers through FEX's thunks, and that new installs default to the stable Steam client ([downloads](https://armadaos.dev/downloads/)).

That is the stack for v1:

1. ARM64 Steam, already on the image, signed in as the owner.
2. FEX, already on the image, translating the 32-bit game and the GTA Connected client.
3. The Proton build Armada registers for Windows games. The homepage names CachyOS Proton 11. Image 20260714's notes say Proton 11 (ARM) is auto-registered when installed, and that FEX and Proton CachyOS 11 (ARM64) were updated. Image 20260907's notes say non-SM8250 devices then defaulted to Proton Experimental ([downloads](https://armadaos.dev/downloads/)). The Retroid Pocket 6 is SM8550 ([supported devices](https://armadaos.dev/devices/supported-devices/)). Which tool Steam will actually select for app 12210 on image 20261116 is **unknown** until the compatibility screen is read on the device.
4. DXVK's `d3d9.dll`, which Proton ships ([Proton `dist.LICENSE` on `proton_11.0`](https://github.com/ValveSoftware/Proton/blob/proton_11.0/dist.LICENSE), [DXVK README](https://github.com/doitsujin/dxvk/blob/master/README.md)).
5. The host Vulkan driver. On this GPU that means Turnip, if `vulkaninfo` shows it. It has not been run.

A 2023 Proton write-up installs the GTA Connected installer into the prefix Steam already created for app 12210 (`protontricks-launch --appid 12210`) and then points the launcher at `Retail\GTAIV.exe` ([lightwo, 1 September 2023](https://blog.lightwo.net/gta-connected-gtaiv-on-linux.html)). That prefix layout is the one to copy. The write-up also says fsync and esync, as Proton implemented them then, stopped the client from working. GTA Connected has shipped many Wine fixes since, including the 1.10.2 DLL-order fix. Whether 1.10.2 still requires fsync and esync to be off is **unknown**.

Valve's Pierre-Loup Griffais told PCWorld (7 November 2026) that Proton ARM uses FEX to translate the application's CPU code, that Proton can switch to native ARM at the Win32 boundary, and that FEX's on-disk code cache is enabled in Proton Experimental for Arm. He also said Arm GPUs differ from the desktop GPUs games target, and that there was no published timetable for Steam pre-caching of that translated code ([PCWorld](https://www.pcworld.com/article/3276245/valve-wants-steam-to-kill-arm-gaming-stutter-before-you-even-hit-play.html)). Armada's August 2026 note about "Steam's integrated FEX flow" is the same area of work. It does not say GTA IV or GTA Connected have been tried.

### FEX, and why it is ahead of Box64 here

FEX emulates x86 and x86-64 on ARM64 and is documented to run beside Wine or Proton. It needs an x86-64 root filesystem for Linux binaries, fetched with `FEXRootFSFetcher` or supplied by the distro. Stated requirements are ARMv8.0-a with FEAT_FP and FEAT_CRC32. Fedora is on its tested-distro list ([FEX README](https://github.com/FEX-Emu/FEX/blob/main/Readme.md)).

The Fedora 42 change proposal, last edited 2024-10-14, says FEX and QEMU emulate both x86 and x86-64 on aarch64, and that Box64 emulates x86-64 and does not emulate 32-bit x86. The authors call that out because Steam needs both. They also say FEX requires a 4k page-size kernel, which is Fedora's default, and that a 16k host (Fedora Asahi) was going to run FEX inside muvm. "Integrate FEX with muvm" was still listed as TODO on that page ([Changes/FEX](https://fedoraproject.org/wiki/Changes/FEX)).

FEX's Steam page says the Steam client itself is a 32-bit binary, that FEX uses a userspace virtual memory allocator and ioctl emulation to run it, and that the matching kernel patches have been hard to upstream. For Fedora it tells the reader to fetch an i686 Steam RPM and run `FEXBash -c steam`. The RPM url on that page is a third-party Fedora 44 mirror, and the copy-into-rootfs steps are marked TODO ([FEX wiki: Steam](https://wiki.fex-emu.com/index.php/Steam)). That page describes installing x86 Steam under FEX. Armada's homepage describes a native ARM64 Steam client with FEX integrated. On this machine the Armada description is the one to follow. Re-installing Steam from the FEX wiki's RPM is not part of v1.

FEX's Proton page says choosing a Proton game in Steam is enough, that the pressure-vessel chroot can take minutes to build, and that DXVK needs a Vulkan driver that is new enough ([FEX wiki: Proton](https://wiki.fex-emu.com/index.php/Proton)).

Asahi's 6.16 report (7 August 2025) describes the newer arrangement: AArch64 Wine implements WoW64, FEX supplies the WoW64 CPU DLL (`libwow64fex.dll` placed as `xtajit.dll`), and Wine then runs 32-bit x86 Windows programs while calling native AArch64 code for the OS and the driver. The same report says this still fails for programs that assume 4k pages, that amd64 Windows code was not supported in that style yet (an ARM64EC screenshot is captioned "Yet"), and that "This is not currently the case for Fedora" regarding an AArch64 Wine build with WoW64 enabled, "but is coming soon" ([Asahi progress report](https://asahilinux.org/2025/08/progress-report-6-16/)). Mesa 25.2's `VK_EXT_map_memory_placed` is what that report says Wine uses so 32-bit DXVK can keep GPU allocations inside a 32-bit address space. Whether Mesa 26.3.0 Turnip on this device advertises that extension is **unknown** until `vulkaninfo` is captured.

The kernel page size on this Pocket 6 was not in the SSH notes. It is **unknown**. `getconf PAGE_SIZE` is on the probe ticket. Armada ships FEX on this supported device, so a 4k kernel is the expected case, and it is still a measurement.

### Box64, Box86, and Wine WOW64

Box64's Wine document describes four layouts ([docs/WINE.md](https://github.com/ptitSeb/box64/blob/main/docs/WINE.md)):

- x86 Wine runs 32-bit Windows programs and needs a 32-bit environment. Box86 is the ARM tool for that, and it needs an armhf userspace.
- x86-64 Wine runs 64-bit Windows programs under Box64.
- x86-64 Wine WOW64 runs both 32-bit and 64-bit Windows programs with no 32-bit Linux environment. Box64's own note says WineD3D performance for 32-bit programs in that mode is poor and says to use DXVK.
- ARM64 Wine WOW64 runs 32-bit and 64-bit x86 Windows programs only if a CPU DLL is present (WoW64 for 32-bit, ARM64EC for 64-bit). Box64 can build `wowbox64.dll` with `-DWOW64=ON`. The same document says ARM64EC support was still planned.

Box32 (`-DBOX32=ON`) emulates a 32-bit Linux environment inside Box64. The compile notes call WowBox64 experimental ([docs/COMPILE.md](https://github.com/ptitSeb/box64/blob/main/docs/COMPILE.md)).

Fedora 44's `box64` package is version 0.3.6-3.fc44, summary "Linux userspace x86_64 emulator", license MIT ([Fedora packages](https://packages.fedoraproject.org/pkgs/box64/box64/)). The rawhide file list that was fetched shows `/usr/bin/box64`. It does not show `wowbox64.dll`. Whether the Fedora RPM is built with `BOX32` or `WOW64` was not in that listing. **Unknown.** Do not assume `dnf install box64` provides a 32-bit Wine CPU DLL.

On 7 January 2026 the Box64 maintainer wrote that the Steam version of GTA IV Complete Edition, launched with Proton and WoW64, was "Working" on Box64 0.4.0 on an Ampere 64-core machine at 3.2 GHz with an NVIDIA RTX 4060, and again on a LoongArch machine with an AMD RX 7600 ([box86-compatibility-list issue 100](https://github.com/ptitSeb/box86-compatibility-list/issues/100)). No frame rate is given. The GPU is not Turnip. An earlier comment in that issue describes an unauthorized copy; that result is ignored here.

Box64 is the fallback if Armada's FEX plus Proton cannot run the 32-bit executable. It is not the first install, because Armada already integrates FEX, and because the Fedora change proposal's reason for preferring FEX still matches this game: the game executable is 32-bit.

### Wine and Proton on aarch64 Fedora

Fedora's `wine` package page lists 11.22-1.fc44 as the Fedora 44 stable build, license LGPL-2.1-or-later ([Fedora wine](https://packages.fedoraproject.org/pkgs/wine/wine/)). A subpackage page fetched the same day, `wine-core` on Fedora 44, showed 11.0-3.fc44 and was labeled "Data from x86_64 build" ([wine-core](https://packages.fedoraproject.org/pkgs/wine/wine-core/fedora-44.html)). The aarch64 build's configure flags, including WoW64 and ARM64EC, were not on either page. Combined with the August 2025 Asahi sentence that Fedora's AArch64 Wine did not yet enable WoW64, the stock Fedora `wine` RPM is not the v1 runtime. Rechecking the aarch64 RPM's file list (`aarch64-windows` versus `i386-windows`, and whether `xtajit.dll` exists) is part of the probe, in case Armada's image is the stock package plus a Proton build.

A Fedora Copr, `lacamar/wine-arm64ec`, publishes Wine and `fex-emu-wine` RPMs built for a Fedora 44 aarch64 root, and its README says the result is experimental and that most software should be expected not to run ([lacamar/wine-arm64ec-rpm](https://github.com/lacamar/wine-arm64ec-rpm)). A Fedora discussion points at that Copr for the WoW64-plus-FEX setup ([thread](https://discussion.fedoraproject.org/t/wine-fex-without-muvm/164536)). Use it only if Armada's Proton cannot host the client. Armada is a bootc image; layering a Copr Wine over the image is a last resort and needs its own ticket, because it fights the image update model Armada inherits from bootc ([credits](https://armadaos.dev/project/credits/)).

### DXVK on Turnip

DXVK translates Direct3D 8, 9, 10, and 11 to Vulkan. D3D9 needs `d3d9.dll`. The README says Steam Play sets this up when it is enabled, and it warns that replacing Direct3D libraries in a multiplayer game can be treated as cheating and can lead to a ban ([DXVK README](https://github.com/doitsujin/dxvk/blob/master/README.md)). GTA Connected 1.5.31 lists `dxvk.dll` as a plugin the client will load from `scripts`, `plugins`, or the `update` folder ([client history](https://gtaconnected.com/versions/client/)). Public servers here are GTA Connected servers, not Rockstar services. The ban warning is still a risk to keep in the log: record the DXVK version, and do not add a second, unofficial D3D wrapper on top.

PCGamingWiki's DXVK section for this game says to install the DLLs next to `GTAIV.exe` and mentions `d3d9.maxFrameLatency`, `d3d9.presentInterval`, and `d3d9.numBackBuffers`. It also says that under DXVK the game may report 512 MB of VRAM and may ignore the requested resolution, and that command-line switches exist for both ([PCGamingWiki](https://www.pcgamingwiki.com/wiki/Grand_Theft_Auto_IV)). Those switches are recorded in the ticket that measures the first launch. They are not applied in advance.

Turnip on this unit is unverified. The A740 sparse-sync workaround in Armada's Mesa tree is a known driver patch, which means DXVK faults on this GPU are a live risk, not a hypothetical ([PATCHES.md](https://github.com/armada-os/armada-packages/blob/main/mesa/PATCHES.md)).

### Fedora packaging, as checked on 2026-12-05

| Package | What was found |
| --- | --- |
| `box64` | In Fedora 44, 0.3.6-3.fc44 ([packages](https://packages.fedoraproject.org/pkgs/box64/box64/)). |
| `wine` | Fedora 44 stable listed as 11.22-1.fc44 on the source package page. aarch64 WoW64 status not shown. |
| `fex-emu` | The 2024 Fedora change says it was packaged ([change](https://fedoraproject.org/wiki/Changes/FEX), [src.fedoraproject.org/rpms/fex-emu](https://src.fedoraproject.org/rpms/fex-emu)). `https://packages.fedoraproject.org/pkgs/fex-emu/fex-emu/` returned 404. The src site returned 403, so the spec was not read. Whether Fedora 44 still ships the RPM is **unknown**. Armada documents FEX as preinstalled, which is the fact that matters on device. |
| FEX rootfs | The Fedora change lists an RPM, `fex-emu-rootfs-fedora`, produced from a Kiwi definition. Whether that RPM is installed on Armada 20261116 is **unknown**. Armada's 20260907 notes mention "FEX guest filesystem mounting," so the image has its own guest filesystem ([downloads](https://armadaos.dev/downloads/)). |

## Reported results on Snapdragon, Turnip, and ARM Linux

No report found of GTA Connected joining a server under FEX, Box64, or Wine on ARM. The rows below are the game itself.

| Report | Hardware | What it says | What it is not |
| --- | --- | --- | --- |
| [r/winlator, 1 Aug 2025](https://www.reddit.com/r/winlator/comments/1mf7s53/ultimate_guide_for_gta_iv_on_cmod_v13_running/) | "sd8 gen2". Same SoC family as this device (SM8550, Adreno 740) ([product page](https://www.goretroid.com/products/retroid-pocket-6-handheld)). | Complete Edition "v1.2.0.59". FEX container with WOW64 off, which the poster says removes a camera glitch. Turnip 25.1.0. DXVK 2.3.1 arm64ec gplasync. FEXCore 2505, TSOMode Fastest, X87Mode Fast, MultiBlock on. "Without screen recording getting 50-60 fps." A follow-up by the same poster says 55–70 fps with FEXCore 2508. Medium settings, shadows off, in a later comment. | Android Winlator. Not Armada, not Gamescope, not GTA Connected. The numbers are the poster's. |
| [r/winlator, 30 Aug 2026](https://www.reddit.com/r/winlator/comments/1w2uiub/how_can_i_optimize_gta_iv_the_complete_edition_to/) | Galaxy S23 Ultra, Snapdragon 8 Gen 2, Adreno 740, 12 GB, the same GPU. | The original poster describes 15-minute loads, streaming stutter, and bad audio at 960x544 with Proton 10 arm64ec, Turnip 26.2.0, and DXVK 2.4.1. A comment says "stable 40FPS with High Settings" using Proton 11, FEXCore 2608, and DXVK 2.3.1 gplasync. | Android. Two posters, two results, on the same SoC class. |
| [r/EmulationOnAndroid, 30 Sep 2025](https://www.reddit.com/r/EmulationOnAndroid/comments/1nu3rah/gta_iv_sd_8s_gen_3_4060fps_winlator_cmod_131/) | Snapdragon 8s Gen 3, not this SoC. | "Lite Vulkan Mod", not the Complete Edition. About 50–60 fps at 1280x720, Turnip 25.1.0, FEXCore 2508. A comment from an 8 Gen 2 owner says their device "runs this game like garbage." | Different game build, and the 8 Gen 2 comment is the opposite of the August 2025 guide. |
| [box86-compatibility-list #100, 7 Jan 2026](https://github.com/ptitSeb/box86-compatibility-list/issues/100) | Ampere 64-core, RTX 4060. Also a LoongArch box with an RX 7600. | Steam Complete Edition, Proton + WoW64, Box64 0.4.0, "Working." | Discrete desktop GPUs. No fps. Not a handheld. |
| [lightwo, 1 Sep 2023](https://blog.lightwo.net/gta-connected-gtaiv-on-linux.html) | Not an ARM device. Proton on Linux, app id 12210. | GTA Connected can be installed into the game's Proton prefix. fsync and esync were the breakage. VRAM above about 2 GB makes the game drop to safe mode; the 1.0.8.0 workaround named there is `-availablevidmem 2452.0`, passed on the launcher command line because `commandline.txt` is ignored when GTA Connected starts the game. | x86-64 desktop. The VRAM failure mode is the one to watch on a shared-memory Adreno, where the "detected VRAM" number is **unknown**. |

A search for a Fedora aarch64 or Gamescope session of this game did not return one. That result is **unknown**.

## Risks and unknowns

Each row is either a sourced behavior or an explicit unknown.

| Topic | What is known | What is unknown, and how to find out |
| --- | --- | --- |
| Complete Edition exe accepted by GTAC 1.10.2 | The versions wiki still requires retail 1.0.7.0 or 1.0.8.0 for Steam. The launcher verifies the exe (1.6.0). | Point the launcher at the owner's CE `GTAIV.exe` once and record the message. Then point it at the depot exe. |
| 2018 depot still entitled | The June 2026 guide and the October 2026 write-up both say `download_depot` returned that manifest for an account that owns the game. | Run it on the owner's account. A refusal means the manifest is no longer available to that account. Do not substitute another download. |
| GFWL on that depot build | PCGamingWiki says Social Club is not required for 1.0.8.0. The Steam guide's author treats the 2018 build as a GFWL game and points at a mod that disables it. | First launch of the unmodified depot files. If it stops on GFWL, stop. No bypass. |
| Rockstar launcher | PCGamingWiki says the Complete Edition uses Rockstar Games Launcher DRM, and that the March 2020 update removed official multiplayer. The retail-folder layout is how the GTA Connected wiki avoids launching the Complete Edition exe. | Confirm the process list on first launch. `PlayGTAIV.exe` has been described as the 64-bit launcher in front of the 32-bit game ([Wine log notes](https://github.com/Calebe-Dev/gtaiv-apple-silicon)). |
| Client injection under Wine | The client loads its own DLLs, including its `xlive.dll` (1.10.1). A same-named DLL in the game directory used to crash it under Wine; 1.10.2 loads GTAC's DLLs first. lightwo (2023) needed fsync and esync off. The server browser under Wine is mentioned as fixed in the history ("Fix the server browser under Wine"). | Launch 1.10.2 in Armada's Proton with a clean prefix. Save the log. Try once with the image's default sync setting before changing it. |
| 32-bit address space | Client binaries are described as LAA with a 4 GB ceiling (1.6.3). The game exe samples are PE32. Asahi says 32-bit DXVK needs `VK_EXT_map_memory_placed`. The device has 8 GB or 12 GB of RAM ([product page](https://www.goretroid.com/products/retroid-pocket-6-handheld)), which a 32-bit process cannot map all of. | `vulkaninfo` for the extension. Watch the Proton log for allocation failures. |
| VRAM safe mode | lightwo: over about 2 GB of detected VRAM drops the game into safe mode. PCGamingWiki: under DXVK the game may show 512 MB. The documented 1.0.8.0 argument is `-availablevidmem 2452.0`, and it has to be on the GTA Connected launcher command because `commandline.txt` is ignored. | Read the graphics menu's resource-usage line on device. Apply the argument only if safe mode happens. |
| High frame rate | PCGamingWiki says the helicopter climb in "Out of Commission" was reported fixed in 1.0.8.0 and may still break above 60 fps. | If a later ticket measures a frame rate above the panel's 60 Hz mode, re-check that mission. The panel can do 120 Hz ([product page](https://www.goretroid.com/products/retroid-pocket-6-handheld)); Armada's 20261109 notes say Steam's refresh slider can select 60 Hz on 60/120 Hz panels ([downloads](https://armadaos.dev/downloads/)). |
| Turnip faults | Armada carries a patch described as a workaround for A740 translation-fault storms. | `vulkaninfo`, then a DXVK log (`DXVK_LOG_PATH`) from the first menu. |
| WOW64 camera glitch | The August 2025 Winlator post says leaving WOW64 unchecked removed a camera glitch under FEX. | If the picture goes black when the camera moves, record whether the Proton/FEX path in use is the WoW64 DLL path, and compare one launch with the other path. Do not copy Android container checkboxes onto Armada without that log. |
| Page size | FEX, as documented by Fedora and by Asahi, wants 4k pages unless the new WoW64 path is in use, and even that path fails programs that hard-code 4k. | `getconf PAGE_SIZE` on device. |
| Rear buttons and the gamepad target | Measured: `xbox-series` drops `BTN_Z` and `BTN_C`; `xbox-elite` exposes them as paddles; a reboot returns `xbox-series` because `armada-controller-type.service` calls `SetTargetDevices` ([PORTING.md](https://github.com/LardOn4Bacon/openspades/blob/63bbfecaac27dd1dbf60f0824c74796a3747131a/PORTING.md)). | Reuse that finding. The OpenSpades tree already installs a user-level systemd unit that runs after `armada-controller-type.service`. This repo should do the same kind of unit for its own launcher, in its own ticket, and should not patch the OpenSpades repo. |
| In-game keys the profile has to cover | The GTA Connected IV page says Up opens the phone, and Y opens chat ([Patching GTA IV](https://wiki.gtaconnected.com/DowngradingIV)). Driving, combat, and weapons are the game's own controls. A full binding list for the retail exe was not copied into this note. | Read the game's `default0.cfg` from the owner's install (PCGamingWiki lists `GTAIV/common/data/Controls/default0.cfg` on the SteamDB file listing as well). Map Y, or whichever control the cfg assigns to chat, to one rear button. |
| On-screen keyboard | PORTING.md says Game Mode's Steam keyboard is the first thing to try, and that it was not proven for OpenSpades. It is not proven for a Proton game here either. | Focus a chat field in GTA Connected and invoke the Game Mode keyboard. Record whether Proton sees the key events. |
| Public-server join | Not attempted. Host port, master-server hostname, and whether the client speaks through the launcher's `xlive.dll` in a way Proton's networking accepts are **unknown** beyond the 1.10.1 note that sessions go through that DLL. | Join one public server on device. Capture the client log. Look up the port in the server manual before any firewall change; it was not confirmed in the pages read for this note. |
| Anti-cheat | Rockstar's official multiplayer was removed in the Complete Edition ([PCGamingWiki](https://www.pcgamingwiki.com/wiki/Grand_Theft_Auto_IV)). No GTA Connected anti-cheat document was found. DXVK's general multiplayer warning is quoted above. | None until a server operator's rule or a client log says otherwise. Do not go looking for a bypass. |
| Memory pressure and population | 1.10.1 raises dummy peds to 512 and sets vehicle density to 1.0 for network games. The device has 8 GB or 12 GB, shared with the GPU, and the process is 32-bit. | Watch RSS and the Proton log during a session. `-low-memory-mode` exists in the 1.10.1 notes ("turns on the game's low-memory mode"). Try it only if the process is actually running out of address space, and record before and after. |

Engine-specific behavior beyond those rows was not established from a primary source in this pass. A page that names the runtime engine and lists its ARM or Wine quirks was not found. Treat further engine claims as **unknown**.

## Ticket plan

One pull request each, against this repo. Acceptance is what must be true before the next ticket starts. "CI" means GitHub Actions on this repo. "Device" means the owner on the Pocket 6. A ticket does not download game files unless it says the owner runs Steam while logged in.

1. **Read-only probe.** A script prints, and only prints, `/etc/os-release`, `uname -m`, `getconf PAGE_SIZE`, `getent passwd armada`, `$XDG_SESSION_TYPE`, the current display mode, `vulkaninfo --summary` plus a yes/no for `VK_EXT_map_memory_placed`, `inputplumber device 0 targets list`, and the names of any Proton and FEX binaries on `PATH`. Non-zero if a command is missing, with the missing name in the log. CI: `shellcheck`, and a `--fixture` mode that reads sample files from the repo instead of `/proc`. Device: run it once and commit the log (no secrets; Steam logs stay out).

2. **Version of the installed exe, if it is already installed.** If `GTAIV.exe` exists under the owner's Steam library, print its file version (PE version resource) and whether it is PE32 or PE32+. If the game is not installed, exit 0 and say so. CI: a checked-in tiny PE fixture with a known version resource. Device: run against the real library and paste the two lines into the ticket.

3. **Owner depot fetch.** Document, and wrap, `download_depot 12210 12211 7948020046445760716` so it runs only when the owner passes a flag and Steam is already logged in. The wrapper does not accept a username or password. On success it records the completion path and the exe file version. CI: the flag parser and a test that the default invocation prints the command and does not execute it. Device: the owner runs it. If Steam refuses the manifest, the ticket ends with that log. No alternate URL.

4. **Launcher check of both exes.** After the client exists (ticket 6 can swap order with this if the client is installed first), point GTA Connected at the Complete Edition exe and at `Retail\GTAIV.exe`, and save both verify messages. Acceptance is a written result for each path. CI: none, the launcher is a GUI on device. The retail path is the one later tickets use if both succeed or if only the retail path succeeds. If only the Complete Edition path succeeds, stop and update this file before continuing. If neither succeeds, stop.

5. **Proton smoke with a stand-in.** A 32-bit PE built in CI (a window that prints its machine type and exits) is launched with the Proton binary the probe found, under a throwaway prefix. CI: build the PE and unit-test the command line the script would execute. Device: the window appears, or the log contains the Wine/Proton error. This ticket exists so a failure is attributed to Proton before the game is involved. `scripts/proton-smoke.sh` and the committed `src/smoke/smoke-i686.exe` are the CI half. The stand-in is a console PE that prints `machine: I386`, writes a marker, and returns 42. A manual `waitforexitandrun` launch on 2026-12-14 wrote that marker. The script's `%verb%` substitution has not been re-run on the device.

6. **Official client into the GTAC prefix.** Download the 1.10.2 installer from [the downloads page](https://gtaconnected.com/downloads/) (the client, not the game). Run it in the Steam-independent prefix `<library>/gtac/prefix`, matching the compat-data layout lightwo describes. Acceptance: `Launcher.exe` starts and shows the server browser. CI: dry-run prints the command; a test refuses any URL that is not the official host. Device: the browser window. `scripts/install-gtac-client.sh` is the CI half. The pinned file is the online installer zip on that page, not a redistributed copy. The installer and the launcher both use the smoke script's Proton command, which replaces `%verb%` with `waitforexitandrun`. The 2026-12-14 device install is recorded under Client install. This revision of manifest detection, the launch directory, and the prefix Proton check has not been re-run on the device.

7. **First menu, DXVK, safe mode.** Launch through the retail exe. Acceptance: the title menu, a DXVK log that shows D3D9, and a note of the VRAM number the graphics menu displays. If the game is in safe mode, relaunch once with `-availablevidmem 2452.0` on the GTA Connected command line and record whether it leaves safe mode. CI: the command builder's unit test includes the argument only when the config flag is set. Device: both launches if the first is safe mode.

8. **Controller profile.** The plan starts from the target the 2026-12-05 probe log actually lists, not from the earlier `xbox-series` observation in PORTING.md. That log shows InputPlumber 0.83.0 and device 0 targets `keyboard`, `ds5-edge` (DualSense Edge), and `mouse` ([tests/fixtures/probe/device-20261205.log](tests/fixtures/probe/device-20261205.log)). A later boot on 2026-12-14, image Armada `20261205`, measured the live target as `xbox-elite` instead, so the reboot check below is the acceptance, not either single boot. A systemd unit, installed under `/etc` by the owner, runs after `inputplumber.service` and `armada-controller-type.service` and leaves the target on `ds5-edge` when a reboot still shows that id. DualSense Edge back paddles are the two removable rear levers. The hid-playstation mapping for that Edge report, which is what a `ds5-edge` target emits, is `BTN_TRIGGER_HAPPY3` for the left paddle and `BTN_TRIGGER_HAPPY4` for the right ([kernel patch notes](https://github.com/ROCKNIX/distribution/commit/ae737a981ed39a9c2c83923cdea814d008e8b619), and the follow-up that points InputPlumber's `ds5-edge` target at those bits: [275deef](https://github.com/ROCKNIX/distribution/commit/275deef69a84d87358050966f8be350bc7078f0f)). Whether this Pocket 6's `BTN_Z` and `BTN_C` already arrive as those paddles is **unknown** until `evtest` on the live target. If they do not, the next experiment is PORTING.md's `xbox-elite` mapping (`BTN_TRIGGER_HAPPY7` for `BTN_Z`, `BTN_TRIGGER_HAPPY5` for `BTN_C`), not the first install. A binding map sends the game's chat control to one rear button and documents the other as free. Menus, driving, combat, and the phone have to be reachable from the built-in pad. Acceptance: after a reboot, `targets list` shows `ds5-edge` or the log names whatever `armada-controller-type.service` selected instead; `evtest` shows the two rear buttons on that live target; and a device pass walks the title menu, enters a car, fires, opens the phone, and opens chat. CI: the map is valid YAML, and a fixture test locks the two evdev codes to the two actions. The on-screen keyboard acceptance is a separate line in the same ticket: chat receives text from Game Mode's keyboard, or the log says it does not, in which case an in-game keyboard is a follow-up ticket and v1 does not claim it.

9. **Gamescope / Steam entry.** A non-Steam shortcut in Game Mode runs the same command as ticket 7. Armada's 20261109 notes say non-Steam game profiles were fixed ([downloads](https://armadaos.dev/downloads/)). Acceptance: from a cold Game Mode boot, the pad opens the shortcut and the GTA Connected window appears. CI: `desktop-file-validate` on the `.desktop` file the shortcut is generated from.

10. **v1 installer.** One command, safe to run twice. Second run changes nothing and says so. Log path is a file under the user's home (the probe's home path, not a hardcoded one). `--dry-run` prints every step and performs none. The command refuses to run the depot download unless the owner flag from ticket 3 is present. CI: `shellcheck`, dry-run in a container with no Steam and no device nodes, and a test that the dry-run log contains no URL except the official client host. Device: install, reboot, launch from Game Mode, join one public server, and keep the log.

Tickets 1 through 3 and the CI halves of 5 through 10 do not need the GPU. Tickets 4, 7, 8, 9, and the device half of 10 are the owner on the handheld. No ticket adds FusionFix, a GFWL disabler, or a copy of the game to the git tree.

## Credits and licenses

GTA Connected is copyright 2010–2026 Jack's Mini Network. The homepage says it is not affiliated with Rockstar Games ([gtaconnected.com](https://gtaconnected.com/)). No open-source license was found on the homepage, the downloads page, or the version history. The client license is **unknown** until the installer's license screen is read on device. The pinned stub's license screen was not executed. Do not redistribute the client installer from this repo; point at the official downloads page.

The downloads page, fetched 2026-12-14, links the client as "Grand Theft Auto Connected 1.10.2 (Online Installer)" at [GTAC-Setup.zip](https://gtaconnected.com/downloads/client/GTAC-Setup.zip). The zip sha256 computed from that response is `42559acc238f439ada6db52a3b84c317ca1803160cca73b7fba604fdc077719d`. Its only member, `GTAC-Setup.exe`, is sha256 `35580b48986e128c364bd2ec9889d58758f09e9a445fbf02e65a82e5735c629a`. That exe is a PE32 GUI build of Mod Launcher Installer. It has no NSIS signature and no Inno Setup signature. Its own strings include `/silent`. The version history lists 1.10.2 on 2026-11-10, while the zip's HTTP `Last-Modified` was 28 October 2026. The page calls the file an online installer, and the stub says it downloads the latest version when run. The payload URL is not stored as text in the stub, so the host of that later request is **unknown** until a device log shows it. `scripts/install-gtac-client.sh` fetches only the pinned zip and refuses any other host.

| Project | License, from the project | Where |
| --- | --- | --- |
| FEX-Emu | MIT. Copyright (c) 2019 Ryan Houdek. | [FEX `LICENSE`](https://github.com/FEX-Emu/FEX/blob/main/LICENSE) |
| Box64 | MIT. Copyright (c) 2020 ptitSeb. | [Box64 `LICENSE`](https://github.com/ptitSeb/box64/blob/main/LICENSE) |
| Wine | GNU LGPL, version 2.1 or, at the project's option, any later version. Copyright (c) 1993–2026 the Wine project authors, as the current `LICENSE` file states. | [Wine `LICENSE`](https://github.com/wine-mirror/wine/blob/master/LICENSE) |
| Proton | Proton's own `LICENSE.proton` on the `proton_11.0` branch is the 3-clause BSD license, copyright 2018–2022 Valve Corporation. The same branch's `dist.LICENSE` says the distribution also contains Wine under the LGPL 2.1, DXVK under the zlib/libpng license, and vkd3d-proton under the LGPL 2.1. | [LICENSE.proton](https://github.com/ValveSoftware/Proton/blob/proton_11.0/LICENSE.proton), [dist.LICENSE](https://github.com/ValveSoftware/Proton/blob/proton_11.0/dist.LICENSE) |
| DXVK | zlib/libpng license. Copyright (c) 2017 Philip Rebohle, (c) 2019 Joshua Ashton, (c) 2019 Robin Kertels, (c) 2023 Jeffrey Ellison. | [DXVK `LICENSE`](https://github.com/doitsujin/dxvk/blob/master/LICENSE) |

Grand Theft Auto IV is a commercial game. Nothing in this repository replaces a copy the owner buys on Steam.
