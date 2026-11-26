#!/bin/sh
# Detail snapshot for the jaf.sysmon panel, run every couple of seconds while
# the panel is open (never while it is closed). One "KEY value..." line per
# fact; the widget parses them. Everything is read from /proc and /sys except
# the process list, so a run costs a few milliseconds.

printf 'HOST %s\n' "$(cat /proc/sys/kernel/hostname)"
printf 'UP %s\n' "$(cut -d' ' -f1 /proc/uptime)"
printf 'LOAD %s\n' "$(cut -d' ' -f1-3 /proc/loadavg)"
printf 'THREADS %s\n' "$(grep -c '^processor' /proc/cpuinfo)"

# Average current clock across cores, in MHz.
awk '{ s += $1; n++ } END { if (n) printf "FREQ %d\n", s / n / 1000 }' \
  /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq 2>/dev/null

awk '/^SwapTotal:/ { t = $2 } /^SwapFree:/ { f = $2 } END { print "SWAP", t - f, t }' /proc/meminfo

# Graphics memory: dedicated carve-out (VRAM) and borrowed system RAM (GTT).
# $1 = "nvidia" when the bar reads the GPU through nvidia-smi (NVIDIA is the
# rendering GPU); its memory and temperature are not in sysfs.
if [ "$1" = nvidia ]; then
  nvidia-smi --query-gpu=memory.used,memory.total,temperature.gpu --format=csv,noheader,nounits 2>/dev/null |
    awk -F', *' 'NR == 1 { printf "VRAM %d %d\nSENSOR GPU %d\n", $1 * 1048576, $2 * 1048576, $3 * 1000 }'
fi
[ "$1" = nvidia ] || for c in /sys/class/drm/card*/device; do
  if [ -r "$c/mem_info_vram_total" ]; then
    printf 'VRAM %s %s\n' "$(cat "$c/mem_info_vram_used")" "$(cat "$c/mem_info_vram_total")"
    printf 'GTT %s %s\n' "$(cat "$c/mem_info_gtt_used")" "$(cat "$c/mem_info_gtt_total")"
    break
  fi
done

# Temperatures, labelled by what they measure rather than by driver.
for h in /sys/class/hwmon/hwmon*; do
  [ -r "$h/temp1_input" ] || continue
  case "$(cat "$h/name" 2>/dev/null)" in
    k10temp | zenpower | coretemp | cpu_thermal) label=CPU ;;
    amdgpu | i915 | xe | nouveau) label=GPU ;;
    nvme) label=SSD ;;
    iwlwifi*) label=Wi-Fi ;;
    *) continue ;;
  esac
  printf 'SENSOR %s %s\n' "$label" "$(cat "$h/temp1_input")"
done

# Fan speeds from any hwmon device that reports them (acer_wmi on the Nitro,
# with predator_v4=1; thinkpad_acpi on a ThinkPad). "FAN <rpm> <label...>",
# using the driver's own label where it gives one.
for f in /sys/class/hwmon/hwmon*/fan[0-9]*_input; do
  [ -r "$f" ] || continue
  rpm=$(cat "$f" 2>/dev/null) || continue
  label=$(cat "${f%_input}_label" 2>/dev/null) || label="Fan $(basename "$f" _input | tr -dc 0-9)"
  printf 'FAN %s %s\n' "$rpm" "$label"
done

# Top three processes by current CPU. top's first frame averages since boot,
# so take two frames half a second apart and read the second; top itself is
# skipped.
top -b -n 2 -d 0.5 -o %CPU -w 256 2>/dev/null |
  awk '/^ *PID/ { frame++; next } frame == 2 && NF >= 12 && $12 != "top" && n < 3 { printf "PROC %s %s %s\n", $9, $10, $12; n++ }'
