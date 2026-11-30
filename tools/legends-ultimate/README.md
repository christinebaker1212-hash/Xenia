# Legends Ultimate tools

Tools for running custom `.uce` cartridges (OneSauce, the Protect Me Knight port)
on an AtGames Legends Ultimate, and an auto-boot loader.

**Target firmware (fixed, will not be updated):** Legends Ultimate 60.0.17 / 1.0.17
live v.2.1.6.34, built Feb 21 2025 11:09:19 (kernel 4.4.159 #18, Feb 21 2025).
Everything here is written and checked against that exact build; no other firmware
versions are supported or need to be.

| File | What it does |
|---|---|
| `probe_all.sh` | **Use this one.** One-shot read-only survey: writes `legends_probe_<date>.tgz` to the USB root with system info, boot timeline, process environments, file lists, redacted scripts and configs, and copies of the menu's binaries. Install as `OneSauce/scripter/00_probe_all.sh`. |
| `probe.sh` | Read-only survey of the cabinet: boot chain, init scripts, mounts, process start times, GPU/input/audio libraries. Changes nothing. |
| `probe2.sh` | Second read-only probe: the scripts that start EasyMode, and the writable partitions. |
| `probe3.sh` | Third read-only probe: the EasyMode helper scripts and launch handlers. |
| `onesauce/03_max_clocks.sh` | OneSauce Scripter script: CPU 1296 MHz / GPU 500 MHz (highest stock steps; the stock launcher caps the GPU at 400 MHz) with the performance governor while OneSauce runs. |
| `autoboot/` | **The loader.** Boots one `.uce` straight from power-on, skipping the EasyMode menu. See below. |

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

The SquashFS holds `exec.sh` (ignored by this firmware), `cartridge.xml`, `boxart/`, `emu/*.so`, `roms/`,
`bin/sudo` (Scripter only) and an empty `save/`. The save image holds `upper/` and
`work/`: the stock menu overlays it on the read-only cartridge, so a game can write
anywhere inside it and the changes persist.

The stock launcher (`tableDB_addon.sh`) never runs `exec.sh`: it mounts the cartridge with
`easymode_mount`, then runs `retroplayer <first emu/*.so> <first file in roms/>` as `guest`.
So a `.uce` must be a libretro core (OneSauce's Scripter is a libretro core that runs scripts).

## Auto-boot loader (`autoboot/`)

**How it hooks in.** During boot, `run_game.sh` runs `start_sshd.sh` as root (~15 s after
power-on, before EasyMode). That script does `source /userdata/.profile`, a file that doesn't
exist on a stock cabinet, on a writable partition. `install_autoboot.sh` creates it with a tiny
hook that only checks for `<USB>/autoboot/autoboot.sh` and runs it. Nothing on the read-only
system partitions is touched.

**Path rule.** The stock mount helper `easymode_mount` only accepts cartridge paths that
start with `/media/usb0/` or `/mnt/udisk/` and contain no `..`. `autoboot.sh` passes the real
path when it qualifies (plain characters, survives the cabinet's base64 decoder), otherwise a
link at `/mnt/udisk/autoboot.uce` (`/mnt` is a RAM overlay).

**How it launches.** `autoboot.sh` runs the setup `run_game.sh` would (`start_video.sh`,
`start_audio.sh`, `start_otg.sh`), writes `addon uce=<base64 path>` to
`/tmp/easymode/easy_mode_return` (the command EasyMode writes when you pick a cartridge) and
sources the stock `tableDB.sh`. AtGames' own code then mounts the cartridge, starts
VirtualGamepad, retroplayer and the watchdog, and cleans up. When the game exits, the normal
boot continues into the menu (or, with `after_exit` = `restart`, the game starts again).

| File | Goes to | Purpose |
|---|---|---|
| `install_autoboot.sh` | `<USB>/OneSauce/scripter/` | Writes `/userdata/.profile` (backing up any existing one), reports the current boot's hook trace, and self-tests the hook. Safe to leave in place until autoboot works |
| `uninstall_autoboot.sh` | `<USB>/OneSauce/scripter/` (once, then delete) | Removes the hook, restores a backup |
| `autoboot.sh` | `<USB>/autoboot/` | The boot logic; edit freely on a PC |
| your game `.uce` | `<USB>/autoboot/` | The first by name is booted |
| `target.txt` (optional) | `<USB>/autoboot/` | One line: path of a `.uce` to boot in place, e.g. `/media/usb0/OneSauce/scripter.uce` for OneSauce (its Scripter needs to stay next to its `scripter/` folder) |

**Turning it off:** unplug the USB drive, or create an empty file `<USB>/autoboot/disabled`.
Either gives a completely stock boot, so OneSauce stays reachable to run the uninstaller.
The hook runs once per boot and only from `start_sshd.sh`. It writes a trace to
`/tmp/autoboot_hook.log` (RAM) every boot, which the installer prints, and the game
launch log goes to `<USB>/autoboot/autoboot.log`.

The hook relies on exact details of the target firmware (`start_sshd.sh` sourcing
`/userdata/.profile`, the `addon uce=` command, `tableDB.sh`). Those stay fixed because
the firmware is never updated.
