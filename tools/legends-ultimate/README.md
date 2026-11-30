# Legends Ultimate tools

Tools for running custom `.uce` cartridges (OneSauce, the Protect Me Knight port)
on an AtGames Legends Ultimate, and the start of an auto-boot loader.

| File | What it does |
|---|---|
| `probe_all.sh` | **Use this one.** One-shot read-only survey: writes `legends_probe_<date>.tgz` to the USB root with system info, boot timeline, process environments, file lists, redacted scripts and configs, and copies of the menu's binaries. Install as `OneSauce/scripter/00_probe_all.sh`. |
| `probe.sh` | Read-only survey of the cabinet: boot chain, init scripts, mounts, process start times, GPU/input/audio libraries. Changes nothing. |
| `probe2.sh` | Second read-only probe: the scripts that start EasyMode, and the writable partitions. |
| `probe3.sh` | Third read-only probe: the EasyMode helper scripts and launch handlers. |
| `run_uce.sh` | Mounts one `.uce` the way the stock menu does and runs its `exec.sh`. Given a folder, it runs the first `.uce` in it. |

## Running the probe

1. Copy `probe.sh` to `OneSauce/scripter/00_probe.sh` on the USB drive.
2. Start OneSauce once.
3. Send back `scripter.log` from the root of the USB drive.

OneSauce's Scripter (`bash_launcher_libretro.so`) runs every `*.sh`, in name order,
from the folder named after its cartridge (`/media/usb0/OneSauce/scripter.uce` →
`/media/usb0/OneSauce/scripter/`) and appends the output to `/media/usbN/scripter.log`.
`script.d` appears in the binary too, probably as a fallback; unconfirmed. Scripts run
as `guest` with `$SUDO` (the cartridge's setuid wrapper) for root. OneSauce ships
`01_fix_performance.sh`, `02_fix_permissions.sh` and `04_one_sauce.sh`; the last
finds a RetroFE build on the USB drive (`RETROFE_PATH`) and starts it.

## What the cabinet is (from the first probe)

* **HA8801**: Rockchip RK3328-class SoC (4× Cortex-A53), **Mali-450 GPU (OpenGL ES 2.0
  only)**, eMMC, kernel 4.4.159, glibc 2.26, BusyBox init, SDL 2.0.7 in `/usr/lib`.
* Read-only: rootfs (SquashFS), `/emulator`, `/rom`, `/romoverlay`, `/backup`.
  Writable ext4: `/upgrade` (8.7 GB), `/download`, `/userdata`, `/malibu`.
  `/etc` and `/mnt` are RAM overlays, so changes there are lost at reboot.
* Boot chain and timing (seconds after power-on):

  | s | step |
  |---|---|
  | 7.3 | USB drive mounted at `/media/usb0` (NTFS via FUSE, `noexec`) |
  | 13.1 | `S50launcher.sh` → `/emulator/menu_launcher.sh` |
  | 14.8 | `run_game.sh` |
  | 16.9–27.5 | EasyGuard, LCD board, Wi-Fi, Bluetooth |
  | 28.3 | **`EasyMode`**, the stock menu (not RetroFE) |
  | on pick | `tableDB.sh` → `easymode_mount` → `VirtualGamepad` → `/tmp/retrofe/retroplayer` |

* The stock menu mounts a cartridge at `/tmp/retrofe/UCE/BYOG` (SquashFS), its save at
  `/tmp/retrofe/UCE/SAVE`, and overlays `SAVE/upper` on `BYOG/save` only.
* Controls: raw HID `0838:8918`; `VirtualGamepad` turns them into
  `AtGamesGamepad_1P`..`4P` evdev devices before a game starts.

### How the stock menu launches things (from `probe2.sh`)

* `S50launcher.sh` → `/emulator/menu_launcher.sh` (loops forever) → `/emulator/easymode/run_game.sh`.
* `run_game.sh` starts video, audio, network, EasyGuard, Wi-Fi and Bluetooth, then loops:
  run `EasyMode`; when it exits, read `/tmp/easymode/easy_mode_return` and `source tableDB.sh`,
  which picks a launcher by prefix (`addon*`, `retroplayer*`, `USB*`, `package*`, ...).
  So EasyMode quits for every game and is restarted afterwards.
* Everything on that path so far is on read-only partitions. Candidates on writable ones:
  `/upgrade/opt/retroplayer/{pre_game.sh,core.sh,retroplayer}` (game-launch time) and the
  app-store packages in `/upgrade/opt/app_store/*/` (`alumanifest.json`, `at_app_info`).
* SDL 2.0.7 has the KMSDRM video driver; HDMI is connected at 1920×1080.
* `/backup/backup.img` exists: likely the factory image used by recovery.

`probe3.sh` dumps the helper scripts run at boot and launch, to find one that reads a
writable partition. All probes hide Wi-Fi keys, passwords and tokens.

`probe2.sh` (same install steps, as `00_probe2.sh`) dumps the boot scripts and the
writable partitions, to find where a boot hook can go.

## .uce format (checked against OneSauce's `scripter.uce`)

```
[SquashFS (zlib), zero-padded to 4 KiB]
[64 bytes: MD5 of the padded SquashFS | 32 zero bytes | second MD5*]
[4 MiB ext4 save image]        <- always the last 4 MiB of the file
```

\* The second MD5 is probably of the save image as created; not confirmed.

The SquashFS holds `exec.sh`, `cartridge.xml`, `boxart/`, `emu/core.so`, `roms/`,
`bin/sudo` (Scripter only) and an empty `save/`. The save image holds `upper/` and
`work/`: the stock menu overlays it on the read-only cartridge, so a game can write
anywhere inside it and the changes persist. `run_uce.sh` does the same.

## Auto-boot loader plan

Goal: power on straight into one cartridge, skipping the stock menu, with no
selection screen. The loader looks in `<USB>/autoboot/` and runs the `.uce`
there (the first by name if there are several).

1. **Probe** (`probe.sh`) to learn how the stock menu is started, which
   partitions are writable and where boot time goes.
2. **Test `run_uce.sh` by hand** from the stock menu. Expected problem: Scripter's
   own retroplayer still holds the screen, sound and controls, so a second program
   may not get them. It has to stop that first, which the probe will show how to do.
3. **Boot hook**, only if a writable partition is on the boot path. Rules:
   * Never modify or replace the stock menu's files; only add one small hook.
   * Act only when the USB drive has `autoboot/` with a `.uce` in it. Otherwise
     boot normally.
   * A held button at power-on skips the hook.
   * If the cartridge exits or fails to start, fall back to the stock menu.
   * Install and uninstall both run through Scripter, so no PC or serial cable is needed.

If no writable partition is on the boot path, the fallback is a loader that starts
from the stock menu as early as possible. That saves less time, but still needs no
firmware change.
