#!/bin/bash
# OneSauce Scripter script: run the CPU and GPU at their highest STOCK speeds while
# OneSauce runs. Put it in <USB>/OneSauce/scripter/ next to 01_fix_performance.sh.
#
# - Only uses frequencies the cabinet's own firmware lists as supported (CPU 1296 MHz,
#   GPU 500 MHz). This is not an overclock. AtGames' launcher caps the GPU at 400 MHz
#   during games, and OneSauce's 01_fix_performance.sh leaves that cap in place.
# - The kernel's thermal protection still slows the chip down if it gets too hot.
# - Nothing is saved: the stock launcher restores normal clocks when OneSauce exits,
#   and everything resets at power-off. Delete this file to stop using it.

cat > /tmp/max_clocks.sh <<'INNER'
#!/bin/sh
gpu=/sys/devices/platform/ff300000.gpu/devfreq/ff300000.gpu
cpu=/sys/devices/system/cpu/cpufreq/policy0
if [ -d "$gpu" ]; then
  top=$(tr ' ' '\n' < "$gpu/available_frequencies" | grep -E '^[0-9]+$' | sort -n | tail -1)
  echo performance > "$gpu/governor"
  echo "$top" > "$gpu/max_freq"
  echo "max_clocks: GPU governor=$(cat "$gpu/governor") max=$(cat "$gpu/max_freq") now=$(cat "$gpu/cur_freq")"
fi
if [ -d "$cpu" ]; then
  top=$(tr ' ' '\n' < "$cpu/scaling_available_frequencies" | grep -E '^[0-9]+$' | sort -n | tail -1)
  echo performance > "$cpu/scaling_governor"
  echo "$top" > "$cpu/scaling_max_freq"
  echo "max_clocks: CPU governor=$(cat "$cpu/scaling_governor") max=$(cat "$cpu/scaling_max_freq") now=$(cat "$cpu/scaling_cur_freq")"
fi
for z in /sys/class/thermal/thermal_zone*; do
  [ -f "$z/temp" ] && echo "max_clocks: $(cat "$z/type" 2>/dev/null) temp=$(cat "$z/temp")"
done
INNER
chmod +x /tmp/max_clocks.sh
"$SUDO" /tmp/max_clocks.sh
rm -f /tmp/max_clocks.sh
