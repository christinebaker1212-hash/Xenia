#!/bin/bash
# Second read-only probe of the Legends Ultimate: the boot scripts that start
# the stock menu (EasyMode), and what lives on the writable partitions.
# Copy to <USB root>/OneSauce/scripter/00_probe2.sh, start OneSauce once, send
# back <USB root>/scripter.log. Nothing on the cabinet is changed.
#
# Scripter gives scripts $SUDO (a setuid wrapper) for root. It is used here only
# to read things a guest user can't (other processes' folders, root-only files).

hdr() { echo; echo "======== $*"; }
cap() { head -c "${1:-8000}"; echo; }
asroot() { if [ -n "${SUDO:-}" ] && [ -x "$SUDO" ]; then "$SUDO" /bin/busybox "$@"; else /bin/busybox "$@"; fi; }
# Hide Wi-Fi keys, passwords and tokens: logs get shared.
redact() { sed -E 's/((psk|password|passwd|pass|token|secret|sae_password|wep_key[0-9]?|auth)[^=]*[=:][[:space:]]*).*/\1<redacted>/I'; }
show() { for f in "$@"; do asroot test -e "$f" || { echo "--- $f (missing)"; continue; }; echo "--- $f"; asroot cat "$f" | redact | cap "${CAP:-8000}"; done; }

hdr "root check"; asroot id

hdr "stock menu processes: exe and folder"
for d in /proc/[0-9]*; do
  cmd=$(tr '\0' ' ' < "$d/cmdline" 2>/dev/null)
  case "$cmd" in
    *menu_launcher*|*run_game*|*EasyMode*|*EasyGuard*|*VirtualGamepad*|*tableDB*|*atg_lcdboard*|*start_wifi*|*start_bluetooth*|*retroplayer*)
      echo "pid=${d#/proc/} exe=$(asroot readlink "$d/exe") cwd=$(asroot readlink "$d/cwd")"
      echo "   cmd: $(echo "$cmd" | cut -c1-200)" ;;
  esac
done

hdr "S50launcher.sh after the asound.conf block"
asroot sed -n '/^EOF/,$p' /etc/init.d/S50launcher.sh | cap 6000

hdr "boot scripts in /emulator"
show /emulator/menu_launcher.sh /emulator/init.sh /emulator/fstab

hdr "run_game.sh and friends (wherever they are)"
for f in $(asroot find /emulator /upgrade /userdata /download /malibu /rom -maxdepth 5 \
    \( -name run_game.sh -o -name 'start_wifi.sh' -o -name tableDB.sh -o -name EasyMode -o -name EasyGuard \) 2>/dev/null); do
  case "$f" in *.sh) show "$f" ;; *) echo "--- binary: $(asroot ls -la "$f")" ;; esac
done

hdr "fstab and usb mount hooks"
show /etc/fstab /etc/usbmount/usbmount.conf
ls -la /etc/usbmount /etc/usbmount/mount.d /etc/usbmount/umount.d 2>/dev/null

hdr "writable partitions (2 levels)"
for m in /upgrade /userdata /download /malibu /data; do
  echo "--- $m"; asroot find "$m" -maxdepth 2 2>/dev/null | head -80
done
echo "--- /upgrade/opt (3 levels)"; asroot find /upgrade/opt -maxdepth 3 2>/dev/null | head -80

hdr "small config files on writable partitions"
CAP=1500 show $(asroot find /upgrade /userdata /download /malibu -maxdepth 3 -type f \
  \( -name '*.ini' -o -name '*.conf' -o -name '*.cfg' -o -name '*.sh' -o -name '*.json' -o -name '*.txt' \) \
  -size -8k ! -name 'wpa_supplicant*' 2>/dev/null | head -25)

hdr "/backup (factory copy?)"; asroot find /backup -maxdepth 2 2>/dev/null | head -40

hdr "SDL and GPU"
asroot ls -la /usr/lib/libSDL2-2.0.so.0* /usr/lib/libmali* /usr/lib/libMali* 2>/dev/null
grep -aoE 'SDL_VIDEODRIVER=[a-z]+|(KMSDRM|kmsdrm|mali|wayland|fbcon|directfb)' /usr/lib/libSDL2-2.0.so.0 2>/dev/null | sort | uniq -c
cat /sys/class/drm/*/status 2>/dev/null; cat /sys/class/graphics/fb0/virtual_size 2>/dev/null

hdr "done at uptime $(cut -d' ' -f1 /proc/uptime)"
