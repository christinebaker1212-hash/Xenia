#!/bin/bash
# Removes the autoboot hook. Put this in <USB>/OneSauce/scripter/, start OneSauce
# once, then delete it. Restores a /userdata/.profile that existed before install.
as_root() { "$SUDO" /bin/busybox "$@"; }
[ -x "${SUDO:-}" ] || { echo "uninstall_autoboot: no \$SUDO, run this from OneSauce's Scripter"; exit 1; }
if as_root grep -q 'Legends Ultimate autoboot hook' /userdata/.profile 2>/dev/null; then
  as_root rm -f /userdata/.profile
  as_root test -f /userdata/.profile.before_autoboot && as_root mv /userdata/.profile.before_autoboot /userdata/.profile
  as_root sync
  echo "uninstall_autoboot: removed. Now delete this script from the scripter folder."
else
  echo "uninstall_autoboot: hook not installed, nothing to do"
fi
