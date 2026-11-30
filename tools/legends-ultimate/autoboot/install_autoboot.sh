#!/bin/bash
# Installs the autoboot hook. Put this in <USB>/OneSauce/scripter/, start OneSauce
# once, then delete it. Result is printed to <USB>/scripter.log.
# What it does: writes /userdata/.profile (backing up any existing one).
as_root() { "$SUDO" /bin/busybox "$@"; }
[ -x "${SUDO:-}" ] || { echo "install_autoboot: no \$SUDO, run this from OneSauce's Scripter"; exit 1; }
cat > /tmp/autoboot_hook.sh <<'HOOK_EOF'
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
HOOK_EOF
bash -n /tmp/autoboot_hook.sh || { echo "install_autoboot: hook failed a syntax check, nothing changed"; exit 1; }
if as_root test -f /userdata/.profile && ! as_root grep -q 'Legends Ultimate autoboot hook' /userdata/.profile; then
  as_root cp /userdata/.profile /userdata/.profile.before_autoboot && echo "backed up existing /userdata/.profile"
fi
as_root cp /tmp/autoboot_hook.sh /userdata/.profile && as_root chmod 644 /userdata/.profile && as_root sync
rm -f /tmp/autoboot_hook.sh
if as_root grep -q 'Legends Ultimate autoboot hook' /userdata/.profile; then
  echo "install_autoboot: installed /userdata/.profile. Now delete this script from the scripter folder."
else
  echo "install_autoboot: FAILED to write /userdata/.profile"
fi
