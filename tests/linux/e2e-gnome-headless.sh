#!/usr/bin/env bash
# End-to-end test of the Linux listener + GNOME Shell extension, isolated from the
# desktop you are using: a headless GNOME Shell with its own D-Bus session, settings
# (dconf) and Wayland socket, a stand-in "Claude" window that logs the keys it gets,
# and the listener reading fake pad events from a FIFO (AICP_DEVICES).
# It proves the wiring (pad event -> listener -> extension -> keys in the focused
# window, focus/target checks, clipboard paste). It does NOT test the real Claude UI.
#   bash tests/linux/e2e-gnome-headless.sh        (needs gnome-shell, python3-gi, gdbus)
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
UUID="ai-controller-pro@rocha134.github.io"
T="$(mktemp -d)"
# The isolated session starts many helpers (portals, gvfs, keyring...) that outlive
# gnome-shell; stop every process whose environment points into $T, then unmount.
cleanup() {
  local pids=() p m
  for p in /proc/[0-9]*; do
    [[ "${p#/proc/}" == "$$" ]] && continue
    grep -qasF "$T/" "$p/environ" 2>/dev/null && pids+=("${p#/proc/}")
  done
  if [[ ${#pids[@]} -gt 0 ]]; then
    kill "${pids[@]}" 2>/dev/null; sleep 1; kill -9 "${pids[@]}" 2>/dev/null
  fi
  for m in $(awk -v t="$T/" 'index($2, t) == 1 {print $2}' /proc/mounts); do
    fusermount3 -u "$m" 2>/dev/null || fusermount -u "$m" 2>/dev/null
  done
  rm -rf "$T"
}
trap cleanup EXIT
mkdir -p "$T/config/ai-controller-pro" "$T/data/gnome-shell/extensions" "$T/cache" "$T/run"
chmod 700 "$T/run"
cp -R "$ROOT/linux/gnome-extension/$UUID" "$T/data/gnome-shell/extensions/"

pass=0; fail=0
check() {
  if eval "$2"; then pass=$((pass+1)); echo "ok   $1"
  else fail=$((fail+1)); echo "FAIL $1"; [[ -n "${VERBOSE:-}" ]] && { echo "     claude.log:"; sed "s/^/       /" "$T/claude.log" 2>/dev/null | tail -8; echo "     focus: $(shellcall GetFocus)"; }; fi
}

ENVV=(HOME="$HOME" PATH="$PATH" USER="${USER:-}" LANG=C.UTF-8 XDG_CONFIG_HOME="$T/config"
      XDG_DATA_HOME="$T/data" XDG_CACHE_HOME="$T/cache" XDG_RUNTIME_DIR="$T/run"
      XDG_DATA_DIRS="${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" WAYLAND_DISPLAY=aicp-test GDK_BACKEND=wayland
      GIO_USE_VFS=local)
env -i "${ENVV[@]}" dbus-run-session -- bash -c "
  echo \"\$DBUS_SESSION_BUS_ADDRESS\" > '$T/bus'
  gsettings set org.gnome.shell disable-user-extensions false
  gsettings set org.gnome.shell enabled-extensions \"['$UUID']\"
  gsettings set org.gnome.desktop.search-providers disable-external true
  # Ctrl+Shift+I would open the GTK Inspector in the stand-in window and steal focus.
  gsettings set org.gtk.gtk4.Settings.Debug enable-inspector-keybinding false
  exec gnome-shell --headless --wayland --no-x11 --virtual-monitor 1280x800 --wayland-display aicp-test
" > "$T/shell.log" 2>&1 &

for _ in $(seq 100); do [[ -s "$T/bus" && -S "$T/run/aicp-test" ]] && break; sleep 0.2; done
run() { env -i "${ENVV[@]}" DBUS_SESSION_BUS_ADDRESS="$(cat "$T/bus")" "$@"; }
shellcall() { run gdbus call --session --dest io.github.rocha134.AIControllerPro.Shell \
  --object-path /io/github/rocha134/AIControllerPro/Shell --method "io.github.rocha134.AIControllerPro.Shell.$1" "${@:2}" 2>&1; }
for _ in $(seq 100); do shellcall GetVersion | grep -q uint32 && break; sleep 0.2; done
check "extension loaded and on D-Bus" '[[ "$(shellcall GetVersion)" == "(uint32 1,)" ]]'
if [[ $fail -gt 0 ]]; then echo "--- shell log"; tail -30 "$T/shell.log"; exit 1; fi

# GNOME starts in the Activities overview; it holds the keyboard until closed.
overview() { run gdbus call --session --dest org.gnome.Shell --object-path /org/gnome/Shell \
  --method org.freedesktop.DBus.Properties.Set org.gnome.Shell OverviewActive "<$1>" >/dev/null 2>&1; }

# Stand-in Claude window (app id com.anthropic.Claude, in the default [app] ids).
run python3 "$ROOT/tests/linux/fake_app.py" com.anthropic.Claude "$T/claude.log" > "$T/claude.out" 2>&1 &
for _ in $(seq 50); do
  overview false
  grep -q ready "$T/claude.log" 2>/dev/null && shellcall GetFocus | grep -q Claude && break; sleep 0.2
done
FOCUS="$(shellcall GetFocus)"
check "GetFocus sees the Claude window ($FOCUS)" '[[ "$FOCUS" == *com.anthropic.Claude* ]]'
WID="$(sed -E 's/.*uint64 ([0-9]+).*/\1/' <<<"$FOCUS")"

overview true; sleep 0.5
R="$(shellcall SendKeys "$WID" "['a']")"
check "nothing is typed while the Activities overview is open ($R)" '[[ "$R" == *focus* ]]'
overview false; sleep 0.5

R="$(shellcall SendKeys "$WID" "['<Control><Shift>i', '3']")"
sleep 0.5
check "SendKeys types combos into Claude ($R)" '[[ "$R" == "(true, '"''"')" ]] && grep -q "key <Shift><Control>i\|key <Control><Shift>i" "$T/claude.log" && grep -q "^key 3$" "$T/claude.log"'
R="$(shellcall SendKeys 999999 "['Escape']")"
check "SendKeys refuses a stale window id ($R)" '[[ "$R" == *focus* ]]'
R="$(shellcall SendKeys "$WID" "['<Hyper>x']")"
check "SendKeys rejects an invalid combo ($R)" '[[ "$R" == *false* ]]'
shellcall SetClipboard "'hola desde el teclado'" >/dev/null
R="$(shellcall GetClipboard)"
check "clipboard round-trip ($R)" '[[ "$R" == *"hola desde el teclado"* ]]'
shellcall SendKeys "$WID" "['<Control>End', '<Control>v']" >/dev/null
sleep 0.5
check "paste lands at the end of the message box" 'grep -q "^text .*hola desde el teclado$" "$T/claude.log"'

# Listener with a fake pad (FIFO of raw input_event structs).
mkfifo "$T/pad"
exec 3<>"$T/pad"
run AICP_DEVICES="$T/pad" python3 "$ROOT/linux/aicp-service.py" > "$T/service.log" 2>&1 &
for _ in $(seq 50); do grep -q "teclado conectado" "$T/service.log" && break; sleep 0.2; done
check "listener started with the fake pad" 'grep -q "teclado conectado" "$T/service.log"'
pad() {  # pad KEYCODE: press + release
  python3 -c "import struct,sys; e=struct.Struct('llHHi'); sys.stdout.buffer.write(e.pack(0,0,1,$1,1)+e.pack(0,0,0,0,0)+e.pack(0,0,1,$1,0)+e.pack(0,0,0,0,0))" >&3
}
: > "$T/claude.log"
pad 183; sleep 1.2   # F13 = FAST: model menu, then position 3
check "pad FAST -> Ctrl+Shift+I then 3" 'grep -q "<Control>i" "$T/claude.log" && grep -q "^key 3$" "$T/claude.log"'
: > "$T/claude.log"
pad 186; sleep 0.6   # F16 = NEW CHAT
check "pad NEW CHAT -> Ctrl+N" 'grep -q "^key <Control>n$" "$T/claude.log"'
: > "$T/claude.log"
pad 188; sleep 0.8   # F18 = REVIEW: pastes the prompt, never Enter
check "pad REVIEW pastes the prompt without Enter" 'grep -q "^text .*Review the relevant code" "$T/claude.log" && ! grep -q "Return" "$T/claude.log"'
: > "$T/claude.log"
pad 190; sleep 0.8; pad 190; sleep 0.3; pad 110; sleep 0.5   # knob right x2, press
check "pad knob -> Ctrl+Shift+E, Down, no Enter (uncalibrated)" 'grep -q "<Control>e" "$T/claude.log" && grep -q "^key Down$" "$T/claude.log" && ! grep -q "^key Return$" "$T/claude.log"'

# Another app in front: the pad must do nothing there.
run python3 "$ROOT/tests/linux/fake_app.py" org.example.Other "$T/other.log" > "$T/other.out" 2>&1 &
for _ in $(seq 50); do overview false; shellcall GetFocus | grep -q org.example.Other && break; sleep 0.2; done
OWID="$(shellcall GetFocus | sed -E 's/.*uint64 ([0-9]+).*/\1/')"
R="$(shellcall SendKeys "$OWID" "['a']")"
check "SendKeys refuses a non-target app ($R)" '[[ "$R" == *not-target* ]]'
R="$(shellcall GetClipboard)"
check "clipboard is refused for a non-target app" '[[ "$R" == *NotTarget* ]]'
: > "$T/other.log"; echo ready > "$T/other.log"
pad 186; pad 183; pad 185; sleep 1.2
check "pad keys do nothing in another app" '[[ "$(grep -c "^key\|^text" "$T/other.log")" == 0 ]]'

echo "$pass passed, $fail failed"
[[ $fail -eq 0 ]] || { echo "--- service log"; tail -20 "$T/service.log"; echo "--- shell log"; grep -i "ai-controller\|JS ERROR\|error" "$T/shell.log" | tail -20; exit 1; }
