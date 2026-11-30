#!/bin/bash
# Lives on the USB drive as <USB>/autoboot/autoboot.sh. Edit it on your PC.
# Run as root by the /userdata/.profile hook, about 15 s after power-on, from
# /emulator/easymode, before the stock menu (EasyMode) loads. Output goes to
# <USB>/autoboot/autoboot.log.
#
# It boots the first .uce in this folder (by name) through AtGames' own launcher
# (tableDB.sh -> tableDB_addon.sh), exactly as if you had picked it in the menu.
#
# Options, as files in this folder:
#   target.txt    path of a .uce to boot where it already is, e.g.
#                 /media/usb0/OneSauce/scripter.uce   (boots OneSauce)
#                 Without it, the first .uce in this folder is booted.
#   disabled      present = skip autoboot, boot the normal menu
#   after_exit    "menu" (default): leaving the game opens the normal menu
#                 "restart": leaving the game starts it again (kiosk mode)

AB=${AUTOBOOT_DIR:?run by the /userdata/.profile hook}
echo "==== $(date) uptime $(cut -d' ' -f1 /proc/uptime)"

if [ -f "$AB/target.txt" ]; then
  uce=$(head -1 "$AB/target.txt" | tr -d '\r')
  [ -f "$uce" ] || { echo "target.txt points at a missing file: '$uce', normal boot"; exit 0; }
else
  uce=$(ls "$AB"/*.uce "$AB"/*.UCE 2>/dev/null | sort | head -1)
  if [ -z "$uce" ]; then echo "no .uce in $AB, normal boot"; exit 0; fi
  n=$(ls "$AB"/*.uce "$AB"/*.UCE 2>/dev/null | wc -l)
  [ "$n" -gt 1 ] && echo "note: $n .uce files here, using the first: $uce"
fi
mode=menu
[ -f "$AB/after_exit" ] && mode=$(tr -d ' \r\n' < "$AB/after_exit")
[ -n "$mode" ] || mode=menu
echo "booting $uce (after_exit=$mode)"

# The setup run_game.sh would do before the menu: window/audio/HDMI-in config.
./start_video.sh
./start_audio.sh
./start_otg.sh
for i in $(seq 1 20); do                       # wait up to 10 s for the screen
  [ "$(cat /sys/class/drm/card0-HDMI-A-1/status 2>/dev/null)" = connected ] && break
  sleep 0.5
done
mkdir -p /tmp/easymode

# The stock mount helper (easymode_mount) only accepts paths that start with
# /media/usb0/ or /mnt/udisk/ and contain no "..". The launcher also base64-decodes
# the path with openssl, which can choke on long lines. So: pass the real path if it
# qualifies (plain characters only: the helper splits its arguments, so spaces are
# risky) and survives a round trip through the cabinet's own decoder; otherwise hand
# over a short link under /mnt/udisk/ (/mnt is a RAM overlay, so this is safe).
real=$(readlink -f "$uce")
launch_path=""
case "$real" in
  *..*|*[!A-Za-z0-9._/-]*) ;;        # "..", spaces or unusual characters: use the link
  /media/usb0/*|/mnt/udisk/*)
    b64=$(printf %s "$real" | openssl enc -base64 -A)
    [ "$(echo "$b64" | openssl enc -base64 -d)" = "$real" ] && launch_path=$real ;;
esac
LINKDIR=${AB_LINKDIR:-/mnt/udisk}               # override only for testing off the cabinet
if [ -z "$launch_path" ]; then
  mkdir -p "$LINKDIR"
  ln -sf "$real" "$LINKDIR/autoboot.uce"
  launch_path=$LINKDIR/autoboot.uce
fi
echo "launch path: $launch_path"
while :; do
  echo "addon uce=$(printf %s "$launch_path" | openssl enc -base64 -A)" > /tmp/easymode/easy_mode_return
  echo "launching at uptime $(cut -d' ' -f1 /proc/uptime)"
  source ./tableDB.sh
  echo "game exited at uptime $(cut -d' ' -f1 /proc/uptime)"
  [ "$mode" = restart ] && [ ! -e "$AB/disabled" ] || break
done
[ "$launch_path" = "$LINKDIR/autoboot.uce" ] && rm -f "$LINKDIR/autoboot.uce"
echo "returning to the normal boot (menu)"
