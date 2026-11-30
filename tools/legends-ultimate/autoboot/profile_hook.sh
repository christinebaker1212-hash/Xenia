# Legends Ultimate autoboot hook v2. Installed as /userdata/.profile by
# install_autoboot.sh; delete that file (or run uninstall_autoboot.sh) to remove it.
#
# The stock boot runs /emulator/easymode/start_sshd.sh as root about 15 s after
# power-on, before the EasyMode menu loads. That script sources /userdata/.profile,
# which normally doesn't exist. This hook only looks for <USB>/autoboot/autoboot.sh
# and runs it; all real logic lives on the USB drive. No USB drive, no autoboot
# folder, or an autoboot/disabled file means a completely normal boot.
# Every boot leaves a short trace in /tmp/autoboot_hook.log (RAM, gone at power-off).
case "$0" in
  *start_sshd.sh)
    _ab_mark=${AB_MARKER:-/tmp/.autoboot_ran}
    _ab_trace=${AB_TRACE:-/tmp/autoboot_hook.log}
    if [ ! -e "$_ab_mark" ]; then
      : > "$_ab_mark"
      echo "hook v2 start: uptime=$(cut -d' ' -f1 /proc/uptime) uid=$(id -u) cwd=$(pwd) \$0=$0" >> "$_ab_trace"
      _ab_found=""
      # Wait up to 5 s for a USB drive to appear; stop as soon as one is mounted.
      for _ab_try in 1 2 3 4 5 6 7 8 9 10; do
        for _ab_usb in ${AB_MEDIA:-/media/usb0 /media/usb1 /media/usb2 /media/usb3}; do
          if [ -f "$_ab_usb/autoboot/autoboot.sh" ]; then _ab_found=$_ab_usb; break 2; fi
        done
        [ -z "${AB_MEDIA:-}" ] && grep -q ' /media/usb' /proc/mounts && break
        sleep 0.5
      done
      echo "  try=$_ab_try found=${_ab_found:-none} uptime=$(cut -d' ' -f1 /proc/uptime)" >> "$_ab_trace"
      grep ' /media/usb' /proc/mounts >> "$_ab_trace" 2>&1
      if [ -n "$_ab_found" ] && [ ! -e "$_ab_found/autoboot/disabled" ]; then
        ( cd "${AB_EASYMODE:-/emulator/easymode}" && \
          AUTOBOOT_DIR="$_ab_found/autoboot" bash "$_ab_found/autoboot/autoboot.sh" ) \
          >> "$_ab_found/autoboot/autoboot.log" 2>&1
        echo "  autoboot.sh exit=$? uptime=$(cut -d' ' -f1 /proc/uptime)" >> "$_ab_trace"
      elif [ -n "$_ab_found" ]; then
        echo "  disabled file present, normal boot" >> "$_ab_trace"
      fi
      unset _ab_mark _ab_trace _ab_found _ab_try _ab_usb
    fi
    ;;
esac
