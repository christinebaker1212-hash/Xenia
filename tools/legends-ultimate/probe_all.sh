#!/bin/bash
# One-shot read-only survey of an AtGames Legends Ultimate, run through
# OneSauce's Scripter. Collects everything needed to design the auto-boot loader
# and the native ports into ONE archive on the USB drive:
#
#     <USB root>/legends_probe_<date>.tgz
#
# Install: copy to <USB root>/OneSauce/scripter/00_probe_all.sh, start OneSauce
# once, then send back that .tgz (and delete 00_probe_all.sh again).
#
# Nothing on the cabinet is changed. The only writes are the archive and its
# folder on the USB drive. $SUDO (Scripter's root helper) is used to read files a
# guest user can't. Wi-Fi keys, Bluetooth pairings, passwords, tokens and SSH keys
# are skipped or redacted, so the archive is safe to share with whoever helps you.

set -u
START=$(cut -d' ' -f1 /proc/uptime)

# ---- helpers -----------------------------------------------------------------
asroot() {
  if [ -n "${SUDO:-}" ] && [ -x "$SUDO" ]; then "$SUDO" /bin/busybox "$@"
  elif [ -x /bin/busybox ]; then /bin/busybox "$@"
  else "$@"; fi
}
redact() {
  sed -E 's/((psk|password|passwd|pass|token|secret|sae_password|wep_key[0-9]?|auth|apikey|api_key|private_key)[^=]*[=:][[:space:]]*).*/\1<redacted>/I'
}
secret_name() {   # paths never copied, even redacted
  case "$1" in
    *wpa_supplicant*|*shadow*|*token*|*/bluetooth/*|*/bluetoothd/*|*/ssh/*|*dropbear*|\
    *.pem|*.key|*_key|*/storage/*|*.magicpixel*|*/recovery/log*|*cookie*|*credential*) return 0 ;;
  esac
  return 1
}

USB=$(echo "${UCE_FULL_PATH:-}" | sed -n 's#^\(/media/usb[0-9]\)/.*#\1#p')
[ -n "$USB" ] || USB=/media/usb0
[ -n "${PROBE_USB:-}" ] && USB=$PROBE_USB   # for testing off the cabinet
NAME="legends_probe_$(date +%Y%m%d_%H%M%S)"
OUT="$USB/$NAME"
asroot mkdir -p "$OUT/files" "$OUT/bin" || { echo "probe_all: cannot create $OUT"; exit 1; }

put() { asroot tee "$OUT/$1" >/dev/null; }                  # stdin -> $OUT/<name>
run() { echo "\$ $*"; "$@" 2>&1; echo; }                     # labelled command output

copy_text() {     # copy_text <file>...  (redacted, skips secrets and big files)
  for f in "$@"; do
    asroot test -f "$f" || continue
    secret_name "$f" && continue
    sz=$(asroot stat -c %s "$f" 2>/dev/null || echo 0)
    [ "$sz" -le 262144 ] || { echo "skipped (size $sz): $f" | asroot tee -a "$OUT/skipped.txt" >/dev/null; continue; }
    asroot mkdir -p "$OUT/files$(dirname "$f")"
    asroot cat "$f" | redact | asroot tee "$OUT/files$f" >/dev/null
  done
}
copy_tree_text() {  # copy_tree_text <dir> <maxdepth> : text-like files only
  for f in $(asroot find "$1" -maxdepth "$2" -type f \( -name '*.sh' -o -name '*.ini' -o -name '*.conf' \
      -o -name '*.cfg' -o -name '*.json' -o -name '*.xml' -o -name '*.txt' -o -name '*.rules' \
      -o -name 'at_app_info' -o -name 'production' -o -name '*.service' \) 2>/dev/null); do
    copy_text "$f"
  done
}
copy_bin() {      # copy_bin <file>... : exact copies for analysis (size-capped)
  for f in "$@"; do
    asroot test -f "$f" || continue
    sz=$(asroot stat -c %s "$f" 2>/dev/null || echo 0)
    [ "$sz" -le 20000000 ] || { echo "skipped (size $sz): $f" | asroot tee -a "$OUT/skipped.txt" >/dev/null; continue; }
    asroot mkdir -p "$OUT/bin$(dirname "$f")"
    asroot cp "$f" "$OUT/bin$f"
  done
}

echo "probe_all: writing to $OUT"

# ---- 1. system ---------------------------------------------------------------
{
  run uname -a; run cat /proc/cmdline; run cat /proc/device-tree/model; echo
  run cat /proc/cpuinfo; run cat /proc/meminfo; run cat /proc/uptime; run id
  run cat /proc/partitions; run cat /proc/mounts; run df -h
  run asroot lsmod; run cat /proc/modules
  run cat /proc/bus/input/devices
  run ls -la /dev/input /dev/input/by-id /dev/input/by-path
  run cat /proc/asound/cards; run cat /proc/asound/pcm; run ls -la /dev/snd
  run ls -la /dev/dri /dev/fb0 /dev/mali /dev/ion /dev/rga /dev/mpp_service /dev/dma_heap
  for c in /sys/class/drm/card*-*; do echo "== $c"; cat "$c/status" "$c/modes" "$c/enabled" 2>/dev/null; done
  run cat /sys/class/graphics/fb0/virtual_size /sys/class/graphics/fb0/bits_per_pixel /sys/class/graphics/fb0/modes
  run cat /sys/devices/platform/ff300000.gpu/devfreq/ff300000.gpu/available_frequencies
  run cat /sys/devices/system/cpu/cpufreq/policy0/scaling_available_frequencies
  run ls -la /lib /usr/lib
  run ls -la /usr/local/lib /opt
  run cat /etc/os-release; run cat /etc/issue; run cat /etc/hostname
  run cat /proc/sys/kernel/random/boot_id
  run ulimit -a
  echo "== tools present"
  for t in bash sh ssh sshd dropbear scp sftp-server evtest jstest strace gdb python python3 perl \
           openssl curl wget nc telnetd tar gzip unzip xz losetup mount umount mksquashfs unsquashfs \
           e2fsck mkfs.ext4 resize2fs tune2fs dumpe2fs fbset modetest kmscube weston es2gears glmark2-es2 \
           aplay amixer alsactl ffmpeg ffplay gst-launch-1.0 retroarch dotnet mono; do
    p=$(command -v "$t" 2>/dev/null); [ -n "$p" ] && echo "  $t -> $p"
  done
} 2>&1 | put system.txt

# ---- 2. processes, environments, boot timeline -------------------------------
{
  hz=$(getconf CLK_TCK 2>/dev/null); [ -n "$hz" ] || hz=100
  echo "start_s  pid  ppid  exe  cwd  cmdline"
  for d in /proc/[0-9]*; do
    st=$(sed 's/^.*) //' "$d/stat" 2>/dev/null | awk '{print $20}'); [ -n "$st" ] || continue
    pp=$(awk '/^PPid:/{print $2}' "$d/status" 2>/dev/null)
    printf '%8.2f %6s %6s  %s  %s  %s\n' "$(echo "$st $hz" | awk '{print $1/$2}')" "${d#/proc/}" "$pp" \
      "$(asroot readlink "$d/exe")" "$(asroot readlink "$d/cwd")" "$(tr '\0\n' '  ' < "$d/cmdline" 2>/dev/null | cut -c1-300)"
  done | sort -n
} 2>&1 | put processes.txt

{
  for d in /proc/[0-9]*; do
    cmd=$(tr '\0' ' ' < "$d/cmdline" 2>/dev/null)
    case "$cmd" in
      *EasyMode*|*EasyGuard*|*run_game*|*menu_launcher*|*retroplayer*|*VirtualGamepad*|*tableDB*|*easymode_mount*)
        echo "== pid ${d#/proc/}: $cmd"
        asroot cat "$d/environ" | tr '\0' '\n' | redact
        echo "-- open files"; asroot ls -la "$d/fd" 2>/dev/null | sed 's/.* -> /  /' | sort -u | head -60
        echo "-- maps (libraries)"; asroot cat "$d/maps" 2>/dev/null | awk '{print $6}' | grep '\.so' | sort -u
        echo ;;
    esac
  done
} 2>&1 | put process_env.txt

{ asroot dmesg 2>/dev/null || dmesg; } 2>&1 | put dmesg.txt
{ asroot cat /var/log/messages 2>/dev/null | tail -3000; } 2>&1 | redact | put syslog_tail.txt

# ---- 3. file lists -----------------------------------------------------------
asroot find / -xdev 2>/dev/null | put list_rootfs.txt
for m in /emulator /tmp /run /etc /mnt /malibu /backup "$USB/OneSauce"; do     # with details
  n=$(echo "$m" | tr '/' '_')
  asroot find "$m" -maxdepth 4 -exec ls -lad {} \; 2>/dev/null | head -20000 | put "list$n.txt"
done
for m in /rom /romoverlay /upgrade /userdata /download; do                       # names only (big)
  n=$(echo "$m" | tr '/' '_')
  asroot find "$m" -maxdepth 4 2>/dev/null | grep -vE 'wpa_supplicant|/bluetooth/|token' | head -20000 | put "list$n.txt"
done
ls -la "$USB" 2>&1 | put list_usb_root.txt

# ---- 4. text files (redacted) ------------------------------------------------
copy_text /etc/inittab /etc/fstab /etc/profile /etc/asound.conf /etc/passwd /etc/group \
          /etc/os-release /etc/hostname /etc/dhcpcd.conf /etc/dnsmasq.conf /etc/hosts /etc/alsa.state
for f in $(asroot ls /etc/init.d 2>/dev/null); do copy_text "/etc/init.d/$f"; done
for f in $(asroot find /etc/usbmount /etc/udev /etc/profile.d /etc/default /etc/ifplugd_script -type f 2>/dev/null); do copy_text "$f"; done
copy_tree_text /etc 1
copy_tree_text /emulator 1
for f in $(asroot find /emulator -maxdepth 1 -type f -name '*.sh' 2>/dev/null); do copy_text "$f"; done
copy_text /emulator/key_mapping.ini /emulator/production /emulator/fstab
for f in $(asroot find /emulator/easymode -maxdepth 2 -type f 2>/dev/null); do
  case "$f" in *.sh|*.ini|*.conf|*.cfg|*.json|*.xml|*.txt|*.qml|*.js|*.lua|*.csv) copy_text "$f" ;; esac
done
copy_tree_text /upgrade 4
copy_tree_text /download 2
copy_tree_text /malibu/CarbonClient 2
copy_text /userdata/retroplayer.ini /userdata/mame.ini /userdata/key_mapping.ini /userdata/ocrparam.ini \
          /userdata/customer_controller_db_3rd.txt /userdata/screen_setting/flip /userdata/SSF_calibration_volume.conf \
          /userdata/recovery/command /data/volume.ini
for f in $(asroot find /tmp/easymode /tmp/retrofe -maxdepth 2 -type f -size -256k 2>/dev/null); do
  case "$f" in *.png|*.jpg|*.so|*.bin|*.uce) ;; *) copy_text "$f" ;; esac
done
for f in $(asroot find /rom /romoverlay -maxdepth 3 -type f \( -name '*.sh' -o -name 'alumanifest.json' -o -name 'at_app_info' -o -name '*.ini' -o -name '*.xml' \) 2>/dev/null | head -200); do
  copy_text "$f"
done
for f in "$USB"/OneSauce/scripter/*.sh "$USB/RETROFE_PATH"; do copy_text "$f"; done
copy_tree_text "$USB/OneSauce" 2

# ---- 5. binaries for analysis ------------------------------------------------
copy_bin /emulator/easymode/EasyMode /emulator/easymode/easymode_mount /emulator/easymode/easymode_watchdog \
         /upgrade/opt/retroplayer/retroplayer /upgrade/opt/retroplayer/VirtualGamepad /tmp/retrofe/retroplayer \
         /usr/lib/libSDL2-2.0.so.0.7.0 /lib/libc-2.26.so /usr/lib/libstdc++.so.6 /usr/bin/hdmi_sw \
         /etc/init.d/rcS /proc/config.gz
for f in $(asroot ls /usr/lib 2>/dev/null | grep -E '^libstdc\+\+\.so\.6\.[0-9.]+$'); do copy_bin "/usr/lib/$f"; done
asroot zcat /proc/config.gz 2>/dev/null | put kernel_config.txt

# ---- 6. pack -----------------------------------------------------------------
END=$(cut -d' ' -f1 /proc/uptime)
{ echo "probe_all finished"; echo "uptime start=$START end=$END"; echo "out=$OUT"; } | put README.txt
cd "$USB" && { asroot tar -czf "$NAME.tgz" "$NAME" 2>/dev/null || asroot tar -cf "$NAME.tar" "$NAME"; }
ls -la "$USB/$NAME".t* 2>/dev/null
echo "probe_all: done in $(echo "$START $END" | awk '{printf "%.0f", $2-$1}') s. Send $USB/$NAME.tgz"
