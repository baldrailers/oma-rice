// Samples /proc and /sys every 5 s while the System widget is on: CPU (from
// /proc/stat deltas), memory in use, the CPU sensor (k10temp, zenpower,
// coretemp or cpu_thermal), the root filesystem, the first battery, and GPU
// load and temperature. GPU detection mirrors jaf.sysmon: amdgpu's gpu_busy_percent, Intel's
// act/max frequency as a proxy, or a long-lived nvidia-smi when NVIDIA is the
// GPU Hyprland renders on (first AQ_DRM_DEVICES entry) or the only one, so an
// idle hybrid dGPU is never polled awake.
import QtQuick
import Quickshell.Io

Item {
  id: src
  property var host
  property var manifest
  property var settings: ({})
  property string dir: ""          // the provider's folder

  // { cpu, mem, temp, disk, battery (-1 without one), gpu, gpuTemp (-1 without one) }
  property var stats: ({ cpu: 0, mem: 0, temp: 0, disk: 0, battery: -1, gpu: -1, gpuTemp: -1 })
  property real gpuSmoothed: 0
  // The last 60 samples (five minutes) of each, oldest first, for the Graphs style.
  property var history: ({ cpu: [], gpu: [], mem: [], temp: [], gpuTemp: [], disk: [], battery: [] })
  property var cpuLast: null

  Process {
    running: true
    command: ["sh", "-c",
      'hw=; for h in /sys/class/hwmon/hwmon*; do ' +
      '  case "$(cat "$h/name" 2>/dev/null)" in k10temp|zenpower|coretemp|cpu_thermal) hw=$h/temp1_input; break;; esac; ' +
      'done; ' +
      'gpudir=; nvdir=; ' +
      // GPU temperature by hwmon driver name (NVIDIA's comes from nvidia-smi).
      'gtemp=; for h in /sys/class/hwmon/hwmon*; do ' +
      '  case "$(cat "$h/name" 2>/dev/null)" in amdgpu|i915|xe|nouveau) [ -r "$h/temp1_input" ] && { gtemp=$h/temp1_input; break; };; esac; ' +
      'done; ' +
      'for c in /sys/class/drm/card*/; do ' +
      '  d=$(readlink -f "$c/device/driver" 2>/dev/null); d=${d##*/}; ' +
      '  case "$d" in amdgpu|i915|xe) [ -z "$gpudir" ] && gpudir=$c;; nvidia) [ -z "$nvdir" ] && nvdir=$c;; esac; ' +
      'done; ' +
      'nv=; ' +
      'if [ -n "$nvdir" ] && command -v nvidia-smi >/dev/null 2>&1; then ' +
      '  primary=$(readlink -f "${AQ_DRM_DEVICES%%:*}" 2>/dev/null); ' +
      '  if [ -z "$gpudir" ] || [ "${primary##*/}" = "$(basename "$nvdir")" ]; then nv=1; fi; ' +
      'fi; ' +
      'if [ -n "$nv" ]; then ' +
      '  nvidia-smi --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits -l 5 ' +
      '    | awk -F", *" \'{ print "GPUNV", $1 + 0, $2 + 0; fflush() }\' & ' +
      '  nvpid=$!; trap \'kill $nvpid 2>/dev/null; exit\' INT TERM HUP; ' +
      'fi; ' +
      'bat=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -1); ' +
      'while :; do ' +
      '  awk \'/^cpu /{t=0; for(i=2;i<=NF;i++) t+=$i; print "CPU", t, $5+$6; exit}\' /proc/stat; ' +
      '  awk \'/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} END{print "MEM", t, a}\' /proc/meminfo; ' +
      '  [ -n "$hw" ] && echo "TEMP $(cat "$hw" 2>/dev/null)"; ' +
      '  df -P / | awk \'NR==2{sub("%","",$5); print "DISK", $5}\'; ' +
      '  [ -n "$bat" ] && echo "BAT $(cat "$bat/capacity" 2>/dev/null)"; ' +
      '  if [ -z "$nv" ] && [ -n "$gpudir" ]; then ' +
      '    if [ -r "$gpudir/device/gpu_busy_percent" ]; then echo "GPU $(cat "$gpudir/device/gpu_busy_percent")"; ' +
      '    elif [ -r "$gpudir/gt_act_freq_mhz" ]; then echo "GPUFREQ $(cat "$gpudir/gt_act_freq_mhz") $(cat "$gpudir/gt_max_freq_mhz")"; fi; ' +
      '  fi; ' +
      '  [ -z "$nv" ] && [ -n "$gtemp" ] && echo "GTEMP $(cat "$gtemp" 2>/dev/null)"; ' +
      '  echo END; ' +
      '  sleep 5; ' +
      'done']
    stdout: SplitParser {
      property var acc: ({ battery: -1 })
      onRead: function (line) {
        var f = String(line).split(" ")
        switch (f[0]) {
        case "CPU": {
          var total = Number(f[1]), idle = Number(f[2])
          if (src.cpuLast && total > src.cpuLast.total)
            acc.cpu = 100 * (1 - (idle - src.cpuLast.idle) / (total - src.cpuLast.total))
          src.cpuLast = { total: total, idle: idle }
          break
        }
        case "MEM": if (Number(f[1]) > 0) acc.mem = 100 * (1 - Number(f[2]) / Number(f[1])); break
        case "TEMP": if (Number(f[1]) > 0) acc.temp = Number(f[1]) / 1000; break
        case "DISK": acc.disk = Number(f[1]); break
        case "BAT": acc.battery = Number(f[1]); break
        // nvidia-smi ticks on its own clock, so it lands between frames; it
        // is kept in acc and published with the next END.
        case "GPUNV":
          if (Number(f[2]) > 0) acc.gpuTemp = Number(f[2])
          // fall through
        case "GPU": acc.gpu = Math.max(0, Math.min(100, Number(f[1]) || 0)); break
        case "GTEMP": if (Number(f[1]) > 0) acc.gpuTemp = Number(f[1]) / 1000; break
        case "GPUFREQ": {
          // Intel's frequency slams between floor and max; smooth the proxy.
          var max = Number(f[2]), pct = max > 0 ? 100 * Number(f[1]) / max : 0
          src.gpuSmoothed = src.gpuSmoothed * 0.6 + pct * 0.4
          acc.gpu = Math.max(0, Math.min(100, src.gpuSmoothed))
          break
        }
        case "END":
          src.stats = { cpu: acc.cpu || 0, mem: acc.mem || 0, temp: acc.temp || 0, disk: acc.disk || 0,
                        battery: isFinite(acc.battery) ? acc.battery : -1,
                        gpu: acc.gpu === undefined ? -1 : acc.gpu,
                        gpuTemp: acc.gpuTemp === undefined ? -1 : acc.gpuTemp }
          var h = {}
          for (var k in src.history) h[k] = src.history[k].concat([src.stats[k]]).slice(-60)
          src.history = h
          break
        }
      }
    }
  }
}
