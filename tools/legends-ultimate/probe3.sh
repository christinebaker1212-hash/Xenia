#!/bin/bash
# Third read-only probe of the Legends Ultimate: every helper script the stock
# menu runs at boot and at game launch, to find one that reads from a writable
# partition or the USB drive (a place a boot hook can live without changing
# system files). Copy to <USB root>/OneSauce/scripter/00_probe3.sh, start OneSauce
# once, send back <USB root>/scripter.log. Nothing on the cabinet is changed.

hdr() { echo; echo "======== $*"; }
cap() { head -c "${1:-6000}"; echo; }
asroot() { if [ -n "${SUDO:-}" ] && [ -x "$SUDO" ]; then "$SUDO" /bin/busybox "$@"; else /bin/busybox "$@"; fi; }
# Hide Wi-Fi keys, passwords and tokens: logs get shared.
redact() { sed -E 's/((psk|password|passwd|pass|token|secret|sae_password|wep_key[0-9]?|auth)[^=]*[=:][[:space:]]*).*/\1<redacted>/I'; }
show() { for f in "$@"; do asroot test -e "$f" || { echo "--- $f (missing)"; continue; }; echo "--- $f"; asroot cat "$f" | redact | cap "${CAP:-6000}"; done; }

E=/emulator/easymode
SEEN="tableDB.sh run_game.sh start_wifi.sh"

hdr "files in $E"; asroot ls -la $E | cap 6000

hdr "which helper scripts touch writable partitions or USB"
asroot grep -lE '/upgrade|/userdata|/download|/malibu|/media/usb|/data/' $E/*.sh 2>/dev/null

hdr "helper scripts run at boot (by run_game.sh)"
for n in get_environment.sh get_device.sh get_preload.sh start_sshd.sh start_video.sh start_audio.sh \
         start_otg.sh start_network.sh wait_for_hdmi.sh start_easyguard.sh start_android.sh \
         fix_wrong_fw.sh make_folder.sh init_default_value.sh start_bitlcd.sh \
         start_bluetooth.sh start_bluetooth_service.sh; do
  show "$E/$n"
done

hdr "helper scripts run at game launch (by tableDB.sh)"
for n in tableDB_addon.sh tableDB_retroplayer.sh tableDB_USB.sh tableDB_package.sh; do
  CAP=12000 show "$E/$n"
done

hdr "any other .sh in $E not shown yet"
for f in $(asroot ls $E 2>/dev/null | grep '\.sh$'); do
  case " $SEEN get_environment.sh get_device.sh get_preload.sh start_sshd.sh start_video.sh start_audio.sh start_otg.sh start_network.sh wait_for_hdmi.sh start_easyguard.sh start_android.sh fix_wrong_fw.sh make_folder.sh init_default_value.sh start_bitlcd.sh start_bluetooth.sh start_bluetooth_service.sh tableDB_addon.sh tableDB_retroplayer.sh tableDB_USB.sh tableDB_package.sh " in
    *" $f "*) ;;
    *) CAP=3000 show "$E/$f" ;;
  esac
done | cap 40000

hdr "retroplayer on /upgrade (writable)"
asroot ls -la /upgrade/opt/retroplayer
show /upgrade/opt/retroplayer/pre_game.sh /upgrade/opt/retroplayer/core.sh \
     /upgrade/opt/retroplayer/at_app_info /upgrade/opt/retroplayer/alumanifest.json \
     /upgrade/opt/retroplayer/retroplayer_ro.ini
asroot ls -la /tmp/retrofe /tmp/easymode 2>/dev/null

hdr "app store package example"
show /upgrade/opt/app_store/bitlcd/at_app_info /upgrade/opt/app_store/bitlcd/alumanifest.json /upgrade/opt/app_store/bitlcd/stop.sh

hdr "USB mount hooks"
show /etc/usbmount/mount.d/00_create_model_symlink /etc/usbmount/umount.d/00_remove_model_symlink

hdr "misc"
show /download/production /upgrade/advanced_features_status /userdata/recovery/command
asroot ls -la /upgrade/Game_Pack /upgrade/mnt 2>/dev/null | cap 3000

hdr "done at uptime $(cut -d' ' -f1 /proc/uptime)"
