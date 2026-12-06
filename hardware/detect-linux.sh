#!/usr/bin/env bash
# Shows whether the macropad (1189:8890) is connected, its input devices and
# whether this user can read them (needs the udev rule from install-linux.sh).
echo "== USB =="
lsusb -d 1189:8890 2>/dev/null || echo "No encontrado"
echo; echo "== Interfaces de entrada =="
found=0
for d in /sys/class/input/event*; do
  [[ "$(cat "$d/device/id/vendor" 2>/dev/null):$(cat "$d/device/id/product" 2>/dev/null)" == "1189:8890" ]] || continue
  found=1
  node="/dev/input/${d##*/}"
  if [[ -r "$node" ]]; then access="lectura: sí"; else access="lectura: NO (falta la regla udev)"; fi
  printf '%s  %-28s %s\n' "$node" "$(cat "$d/device/name")" "$access"
done
[[ $found == 1 ]] || echo "Ninguna"
