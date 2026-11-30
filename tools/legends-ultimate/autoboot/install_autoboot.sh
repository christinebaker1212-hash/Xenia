#!/bin/bash
# Installs (or repairs) the autoboot hook and reports everything it finds.
# Put this in <USB>/OneSauce/scripter/ and start OneSauce. It is safe to leave it
# there: each run re-checks and refreshes the hook. Output goes to <USB>/scripter.log.
# The only file it writes on the cabinet is /userdata/.profile.

PROFILE=${AB_PROFILE:-/userdata/.profile}
as_root() { if [ -x /bin/busybox ]; then "$SUDO" /bin/busybox "$@"; else "$SUDO" "$@"; fi; }
say() { echo "[autoboot] $*"; }

say "===== installer run at uptime $(cut -d' ' -f1 /proc/uptime) ====="
[ -x "${SUDO:-}" ] || { say "ERROR: no \$SUDO; this must run from OneSauce's Scripter"; exit 1; }
say "root check: $(as_root id)"

# --- 1. what happened during THIS boot -------------------------------------------
say "--- this boot"
if [ -e /tmp/.autoboot_ran ]; then say "hook RAN this boot (marker present)"; else say "hook did NOT run this boot (no marker)"; fi
if as_root test -f /tmp/autoboot_hook.log; then say "hook trace:"; as_root cat /tmp/autoboot_hook.log | sed 's/^/    /'; else say "no hook trace (hook v1 or not run)"; fi
for u in /media/usb0 /media/usb1 /media/usb2 /media/usb3; do
  [ -f "$u/autoboot/autoboot.log" ] || continue
  say "last 60 lines of $u/autoboot/autoboot.log:"; tail -60 "$u/autoboot/autoboot.log" | sed 's/^/    /'
done

# --- 2. state before install ---------------------------------------------------
say "--- current $PROFILE"
if as_root test -f "$PROFILE"; then
  as_root ls -la "$PROFILE"
  as_root head -3 "$PROFILE" | sed 's/^/    /'
else
  say "$PROFILE does not exist"
fi
say "--- start_sshd.sh (what the stock boot runs)"
as_root ls -la /emulator/easymode/start_sshd.sh
as_root cat /emulator/easymode/start_sshd.sh | sed 's/^/    /'
say "--- USB drives and autoboot folders"
grep ' /media/usb' /proc/mounts | sed 's/^/    /'
for u in /media/usb0 /media/usb1 /media/usb2 /media/usb3; do
  [ -d "$u" ] || continue
  if [ -d "$u/autoboot" ]; then say "$u/autoboot:"; ls -la "$u/autoboot" | sed 's/^/    /'
  else say "$u has no autoboot folder. Top level:"; ls "$u" | sed 's/^/    /'; fi
done

# --- 3. install / refresh the hook ---------------------------------------------
say "--- installing hook"
cat > /tmp/autoboot_hook.sh <<'HOOK_EOF'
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
HOOK_EOF
if ! bash -n /tmp/autoboot_hook.sh; then say "ERROR: hook failed a syntax check; nothing changed"; exit 1; fi
if as_root test -f "$PROFILE" && ! as_root grep -q 'Legends Ultimate autoboot hook' "$PROFILE"; then
  as_root cp "$PROFILE" "$PROFILE.before_autoboot"; say "backed up existing $PROFILE (exit $?)"
fi
as_root cp /tmp/autoboot_hook.sh "$PROFILE";  say "cp exit $?"
as_root chmod 644 "$PROFILE";                say "chmod exit $?"
as_root sync
if [ "$(as_root cat "$PROFILE")" = "$(cat /tmp/autoboot_hook.sh)" ]; then
  say "OK: $PROFILE written and verified"
else
  say "ERROR: $PROFILE does not match what was written"; as_root ls -la "$PROFILE"
fi

# --- 4. self-test: run the hook exactly as start_sshd.sh would, but harmlessly --
say "--- self-test"
T=/tmp/ab_selftest.$$; mkdir -p "$T/usb/autoboot"
echo 'echo "SELFTEST_OK uid=$(id -u) dir=$AUTOBOOT_DIR"' > "$T/usb/autoboot/autoboot.sh"
chmod -R 777 "$T"
cat > "$T/start_sshd.sh" <<SSHD_EOF
#!/bin/bash
source "$PROFILE"
SSHD_EOF
chmod 755 "$T/start_sshd.sh"
"$SUDO" /bin/bash -c "cd '$T' && AB_MARKER='$T/mark' AB_TRACE='$T/trace' AB_MEDIA='$T/usb' AB_EASYMODE='$T' /bin/bash ./start_sshd.sh"
say "self-test trace:"; sed 's/^/    /' "$T/trace" 2>/dev/null
if grep -q SELFTEST_OK "$T/usb/autoboot/autoboot.log" 2>/dev/null; then
  say "SELF-TEST PASSED: $(cat "$T/usb/autoboot/autoboot.log")"
else
  say "SELF-TEST FAILED"; cat "$T/usb/autoboot/autoboot.log" 2>/dev/null
fi
as_root rm -rf "$T"; rm -f /tmp/autoboot_hook.sh
say "===== done. Power-cycle the cabinet to test autoboot. ====="
