# Legends Ultimate autoboot hook. Installed as /userdata/.profile by
# install_autoboot.sh; delete that file (or run uninstall_autoboot.sh) to remove it.
#
# The stock boot runs /emulator/easymode/start_sshd.sh as root about 15 s after
# power-on, before the EasyMode menu loads. That script sources /userdata/.profile,
# which normally doesn't exist. This hook only looks for <USB>/autoboot/autoboot.sh
# and runs it; all real logic lives on the USB drive. No USB drive, no autoboot
# folder, or an autoboot/disabled file means a completely normal boot.
case "$0" in
  *start_sshd.sh)
    if [ ! -e /tmp/.autoboot_ran ]; then
      : > /tmp/.autoboot_ran
      for _ab_usb in ${AB_MEDIA:-/media/usb0 /media/usb1 /media/usb2 /media/usb3}; do
        if [ -f "$_ab_usb/autoboot/autoboot.sh" ] && [ ! -e "$_ab_usb/autoboot/disabled" ]; then
          ( cd "${AB_EASYMODE:-/emulator/easymode}" && \
            AUTOBOOT_DIR="$_ab_usb/autoboot" bash "$_ab_usb/autoboot/autoboot.sh" ) \
            >> "$_ab_usb/autoboot/autoboot.log" 2>&1
          break
        fi
      done
      unset _ab_usb
    fi
    ;;
esac
