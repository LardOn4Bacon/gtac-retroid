# Resolution

Steam Game Mode and the desktop gamescope window do not offer GTA IV the same list of video modes. `SETTINGS.CFG` stores a mode index, not a width and height, so the same file picks a different size in each place.

Measured on the Retroid Pocket 6, Armada OS, 2026-12-15:

- Desktop gamescope at `-W 1920 -H 1080 -w 1920 -h 1080` logged `Direct3D reset ... 1280x720`.
- Real Steam Game Mode, with that same `SETTINGS.CFG`, logged `960x600`.
- Starting another gamescope inside Steam's Game Mode gamescope does not work. The log was `[gamescope] xdg_backend: Couldn't create Wayland objects. Failed to create backend.` The game never started. The launcher does not do this.
- `GTAIV/commandline.txt` with `-width 1280` and `-height 720` forces the size. Under desktop gamescope at `-w 1280 -h 800` the unforced pick was `1280x800`, and at `-w 960 -h 600` the unforced pick was `800x500`. With the two lines present, the game log showed `1280x720` both times.

`scripts/gtac-launch.sh` adds those two lines before it starts the launcher, in desktop mode and in Game Mode. If the game directory is not there, it creates nothing. A second run leaves the file unchanged. Real Game Mode with this pin is untested until the user reports it.

Desktop path, with the pin, at 1280x720: 29.42 average fps. The earlier tuned baseline on that path was 30.08. Settings for that measurement: textures high, shadows high, view 7, detail 5, vehicle 7, vsync off.
