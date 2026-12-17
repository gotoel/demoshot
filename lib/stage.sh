#!/usr/bin/env bash
# Runs inside the hidden desktop: defines the helpers scenes use, then runs setup and the scenes.
#   stage.sh --inside WORK SCENES_FILE scene...
# Writes its log to WORK/logs/stage.log: "done" on the last line when every scene ran.
set -uo pipefail
shift # --inside
WORK=$1 file=$2
shift 2
exec >"$WORK/logs/stage.log" 2>&1
cd "$(dirname "$file")" || exit 1
t0=$(date +%s%N)
log() { printf '[%6.2f] %s\n' "$(($(date +%s%N) - t0))e-9" "$*"; }

read -r SCREEN_W SCREEN_H < <(swaymsg -t get_outputs | jq -r '.[0].rect | "\(.width) \(.height)"')
export SCREEN_W SCREEN_H WORK
mkdir -p "$WORK/peek" "$WORK/state"
# A fresh home: apps start with default settings, and nothing personal (names, paths, history,
# your own config) ends up in a recording. Set a file's `home=` to another folder to use it.
export HOME=$WORK/home XDG_CONFIG_HOME=$WORK/home/.config XDG_CACHE_HOME=$WORK/home/.cache \
  XDG_DATA_HOME=$WORK/home/.local/share XDG_STATE_HOME=$WORK/home/.local/state
mkdir -p "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME"
# Shells started in apps: no personal prompt (user@host) from /etc/bashrc.
export PS1='$ ' ENV=/dev/null
screen=1280x720 scale=2 fps=30 formats=gif quality=90

# ---- running things

# launch NAME CMD...: starts CMD in the background, its output in logs/NAME.log.
launch() {
  local name=$1
  shift
  "$@" >"$WORK/logs/$name.log" 2>&1 &
  echo $! >>"$WORK/state/pids"
}

# wait_for [-t SECONDS] WHAT CMD...: waits until CMD succeeds (checked 10 times a second).
# Fails the scene after SECONDS (default 10), naming WHAT.
wait_for() {
  local t=10
  [[ $1 == -t ]] && t=$2 && shift 2
  local what=$1 end=$(($(date +%s%N) + t * 1000000000))
  shift
  until "$@" >/dev/null 2>&1; do
    if (($(date +%s%N) > end)); then log "timed out after ${t}s waiting for $what"; return 1; fi
    sleep 0.1
  done
}

_has_name() { dbus-send "--$1" --dest=org.freedesktop.DBus --type=method_call --print-reply \
  /org/freedesktop/DBus org.freedesktop.DBus.NameHasOwner "string:$2" | grep -q 'boolean true'; }
# wait_bus NAME [SECONDS]: until NAME is on the session bus.
wait_bus() { wait_for -t "${2:-10}" "bus name $1" _has_name session "$1"; }
# wait_system_bus NAME [SECONDS]: the same on the stand-in system bus (see fake_upower).
wait_system_bus() { wait_for -t "${2:-10}" "system bus name $1" _has_name system "$1"; }
# wait_file PATH [SECONDS]
wait_file() { wait_for -t "${2:-10}" "file $1" test -e "$1"; }

# settle [SECONDS] [where]: waits until the screen (or a region, as for record) stops changing
# for a moment, up to SECONDS (default 5). For pages and apps that load in steps.
settle() {
  local t=${1:-5} g prev='' cur end same=0
  shift || true
  g=$(_geometry "$@") || return 1
  end=$(($(date +%s%N) + t * 1000000000))
  while (($(date +%s%N) < end)); do
    cur=$(grim -s 0.25 -t ppm -g "$g" - | md5sum)
    if [[ $cur == "$prev" ]]; then ((++same >= 3)) && return 0; else same=0; fi
    prev=$cur
    sleep 0.3
  done
  log "settle: still changing after ${t}s"
}

# ---- windows (sway): every window floats, so it goes where it is put

_tree() { swaymsg -t get_tree; }
_crit() { echo "[app_id=\"^$1\$\"]"; }
# window_rect APP_ID: prints "x y width height" of the window (logical pixels).
window_rect() {
  _tree | jq -er --arg a "$1" 'first(.. | objects | select(.app_id? == $a or .window_properties?.class? == $a))
    | .rect | "\(.x) \(.y) \(.width) \(.height)"'
}
# wait_window APP_ID [SECONDS]
wait_window() { wait_for -t "${2:-15}" "window $1" window_rect "$1"; }
# app APP_ID CMD...: starts an app and waits for its window.
app() {
  local id=$1
  shift
  launch "$id" "$@"
  wait_window "$id"
}
# place APP_ID X Y WIDTH HEIGHT
place() { swaymsg "$(_crit "$1") resize set $4 $5, move position $2 $3" >/dev/null; }
# center APP_ID [WIDTH HEIGHT]
center() {
  if (($# == 3)); then swaymsg "$(_crit "$1") resize set $2 $3" >/dev/null; fi
  swaymsg "$(_crit "$1") move position center" >/dev/null
}
focus() { swaymsg "$(_crit "$1") focus" >/dev/null; }
close() { swaymsg "$(_crit "$1") kill" >/dev/null; }
fullscreen() { swaymsg "$(_crit "$1") fullscreen ${2:-enable}" >/dev/null; }

# browser URL: opens URL in a fresh Firefox profile in kiosk mode (the page fills the screen; app
# id "browser"). Set DEMOSHOT_BROWSER to use another command; it gets the URL last.
browser() {
  if [[ -n ${DEMOSHOT_BROWSER:-} ]]; then
    app browser $DEMOSHOT_BROWSER "$1"
    return
  fi
  local p=$WORK/firefox
  mkdir -p "$p"
  cat >"$p/user.js" <<'EOF'
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("browser.aboutwelcome.enabled", false);
user_pref("browser.startup.homepage_override.mstone", "ignore");
user_pref("datareporting.policy.dataSubmissionEnabled", false);
user_pref("toolkit.telemetry.reportingpolicy.firstRun", false);
user_pref("app.update.auto", false);
user_pref("browser.sessionstore.resume_from_crash", false);
user_pref("general.smoothScroll", true);
user_pref("ui.prefersReducedMotion", 0);
user_pref("layout.css.prefers-color-scheme.content-override", 0);
EOF
  MOZ_ENABLE_WAYLAND=1 app browser firefox --new-instance --no-remote --profile "$p" --name browser --kiosk "$1"
}

# ---- pretend services

# system_bus: starts a private bus standing in for the system bus (once).
system_bus() {
  [[ -n ${DBUS_SYSTEM_BUS_ADDRESS:-} ]] && return
  DBUS_SYSTEM_BUS_ADDRESS=$(dbus-daemon --config-file="$DBUS_CONF" --fork --print-address)
  export DBUS_SYSTEM_BUS_ADDRESS
}
# fake_player NAME [paused] [video] [songs=FILE]: a pretend MPRIS music player on the session bus
# (org.mpris.MediaPlayer2.NAME) with made-up songs and covers. See fakes/mpris.py.
fake_player() {
  launch "player-$1" python3 -I "$DEMOSHOT_LIB/fakes/mpris.py" "$WORK/covers" "$@"
  wait_bus "org.mpris.MediaPlayer2.$1"
}
# fake_upower [FILE]: pretend batteries (a headset, a mouse, a controller, or those in FILE).
fake_upower() {
  system_bus
  launch upower python3 -I "$DEMOSHOT_LIB/fakes/upower.py" "$@"
  wait_system_bus org.freedesktop.UPower
}
# player NAME METHOD: calls Next, Previous, PlayPause... on an MPRIS player.
player() {
  dbus-send --session --type=method_call --dest="org.mpris.MediaPlayer2.$1" \
    /org/mpris/MediaPlayer2 "org.mpris.MediaPlayer2.Player.$2"
}

# ---- pictures

# Where to film, in logical pixels (the screen is SCREEN_W x SCREEN_H):
#   (nothing) | --full     the whole screen
#   --top W H              top centre
#   --center W H           centre
#   --at X Y W H           anywhere
#   --window APP_ID [PAD]  around a window, PAD pixels wider on each side
_geometry() {
  case ${1:---full} in
    --full) echo "0,0 ${SCREEN_W}x${SCREEN_H}" ;;
    --top) echo "$(((SCREEN_W - $2) / 2)),0 $2x$3" ;;
    --center) echo "$(((SCREEN_W - $2) / 2)),$(((SCREEN_H - $3) / 2)) $2x$3" ;;
    --at) echo "$2,$3 $4x$5" ;;
    --window)
      local x y w h p=${3:-0}
      read -r x y w h < <(window_rect "$2") || { log "no window $2"; return 1; }
      echo "$((x - p < 0 ? 0 : x - p)),$((y - p < 0 ? 0 : y - p)) $((w + 2 * p))x$((h + 2 * p))" ;;
    *) log "unknown place: $1"; return 1 ;;
  esac
}
_where_args() { # how many arguments a place takes
  case $1 in --full) echo 1 ;; --top | --center) echo 3 ;; --at) echo 5 ;;
    --window) [[ ${3:-} =~ ^[0-9]+$ ]] && echo 3 || echo 2 ;; *) echo 0 ;; esac
}

# record NAME [where] [--fps N] [--as gif,mp4,webm] [--quality 1-100]: films until `stop`.
# Defaults come from the file's settings fps, formats and quality.
record() {
  local name=$1
  shift
  local where=() n f=$fps as=$formats q=$quality
  if [[ ${1:-} == --* ]]; then
    n=$(_where_args "$@")
    ((n)) && where=("${@:1:n}") && shift "$n"
  fi
  while (($#)); do
    case $1 in --fps) f=$2 ;; --as) as=$2 ;; --quality) q=$2 ;; *) log "record: unknown option $1"; return 1 ;; esac
    shift 2
  done
  local g
  g=$(_geometry "${where[@]}") || return 1
  REC_CLIP=$WORK/clips/$name
  printf 'name=%s\nformats=%s\nfps=%s\nquality=%s\ngeometry=%q\n' "$name" "$as" "$f" "$q" "$g" >"$REC_CLIP.meta.part"
  # -D: a frame every 1/fps s even when nothing moves, so the clip's timing is the real one.
  wf-recorder -D -y -o HEADLESS-1 -r "$f" -g "$g" -c libx264rgb -p crf=0 -p preset=ultrafast -p tune=zerolatency \
    -f "$REC_CLIP.mkv" >"$WORK/logs/rec-$name.log" 2>&1 &
  REC_PID=$!
  # Filming starts with the first frame, when wf-recorder sets up its output, not when it starts.
  wait_for -t 5 "the recorder" grep -q '^Output #0' "$WORK/logs/rec-$name.log" || { _kill_rec; return 1; }
  echo "start=$(date +%s%N)" >>"$REC_CLIP.meta.part"
  log "recording $name at $g"
}
_kill_rec() { # wf-recorder ends at its next frame; it gets 5 s
  kill -INT "$REC_PID" 2>/dev/null
  local i
  for ((i = 0; i < 50; i++)); do kill -0 "$REC_PID" 2>/dev/null || break; sleep 0.1; done
  kill -9 "$REC_PID" 2>/dev/null || true
  wait "$REC_PID" 2>/dev/null || true
}
# stop: stops the recording.
stop() {
  [[ -n ${REC_PID:-} ]] || { log "stop: nothing is recording"; return 1; }
  echo "end=$(date +%s%N)" >>"$REC_CLIP.meta.part"
  _kill_rec
  mv "$REC_CLIP.meta.part" "$REC_CLIP.meta"
  log "stopped $(basename "$REC_CLIP")"
  REC_PID=''
}
# still NAME [where]: a PNG picture, saved with the recordings.
still() {
  local name=$1
  shift
  grim -g "$(_geometry "$@")" "$WORK/clips/$name.still.png"
  log "still $name"
}
# peek NAME [where]: a picture for checking a layout, saved only in ~/.cache/demoshot/last.
peek() {
  local name=$1
  shift
  grim -g "$(_geometry "$@")" "$WORK/peek/$name.png"
}

# ---- pointer and keyboard (through a VNC connection, started on first use)

_vnc_port() {
  [[ -f $WORK/state/vnc ]] && { cat "$WORK/state/vnc"; return; }
  local port=$((5900 + RANDOM % 1000))
  launch wayvnc wayvnc 127.0.0.1 "$port"
  wait_for "the input connection" bash -c "exec 3<>/dev/tcp/127.0.0.1/$port" || return 1
  # One client held open: its pointer stays, so presses land.
  launch vnc-hold vncdo -s "127.0.0.1::$port" pause 100000
  sleep 0.5
  echo "$port" | tee "$WORK/state/vnc"
}
_vnc() { vncdo -s "127.0.0.1::$(_vnc_port)" "$@"; }
_pos() { cat "$WORK/state/pointer" 2>/dev/null || echo "$((SCREEN_W / 2)) $((SCREEN_H / 2))"; }
# move X Y: puts the pointer at X Y (logical pixels).
move() { _vnc move $(($1 * ${scale:-2})) $(($2 * ${scale:-2})) && echo "$1 $2" >"$WORK/state/pointer"; }
# glide X Y [SECONDS]: moves the pointer there smoothly (default 0.4 s), eased.
glide() {
  local x0 y0
  read -r x0 y0 < <(_pos)
  # shellcheck disable=SC2046
  _vnc $(awk -v t="${3:-0.4}" -v a="$x0" -v b="$y0" -v c="$1" -v d="$2" -v s="${scale:-2}" 'BEGIN {
    n = int(t * 60); if (n < 2) n = 2
    for (i = 1; i <= n; i++) { u = i / n; e = u < .5 ? 2 * u * u : 1 - (-2 * u + 2) ^ 2 / 2
      printf "move %d %d pause 0.016 ", (a + (c - a) * e) * s, (b + (d - b) * e) * s } }') &&
    echo "$1 $2" >"$WORK/state/pointer"
}
# click [BUTTON]: 1 left (default), 2 middle, 3 right.
click() { _vnc mousedown "${1:-1}" pause 0.08 mouseup "${1:-1}"; }
# scroll up|down [TIMES]
scroll() { local b=4 i a=(); [[ $1 == down ]] && b=5; for ((i = 0; i < ${2:-1}; i++)); do a+=(click $b pause 0.05); done; _vnc "${a[@]}"; }
# write TEXT [SECONDS_PER_KEY]: types TEXT like a person (default 0.06 s a key).
write() {
  local a=() i c
  for ((i = 0; i < ${#1}; i++)); do
    c=${1:i:1}
    [[ $c == ' ' ]] && c=space
    a+=(key "$c" pause "${2:-0.06}")
  done
  _vnc "${a[@]}"
}
# key KEY...: presses keys or combinations, as vncdo names them: enter, tab, ctrl-a, alt-f4...
key() { local a=() k; for k in "$@"; do a+=(key "$k" pause 0.05); done; _vnc "${a[@]}"; }

# ---- the run

# shellcheck disable=SC1090
source "$file"
python3 -I "$DEMOSHOT_LIB/backdrop.py" covers "$WORK/covers" >/dev/null 2>&1 &
covers_pid=$!

finish() {
  [[ -f $WORK/state/pids ]] && xargs -r kill <"$WORK/state/pids" 2>/dev/null
  kill $(jobs -p) 2>/dev/null
  swaymsg exit >/dev/null 2>&1
}
wait "$covers_pid"
if declare -F setup >/dev/null; then
  log "setup"
  set -eE
  trap 'log "setup failed at line $LINENO: $BASH_COMMAND"; finish; exit 1' ERR
  setup
  set +eE
  trap - ERR
fi

_failed() {
  echo "failed $1: line $2: $3"
  [[ -n ${REC_PID:-} ]] && _kill_rec
  rm -f "${REC_CLIP:-/nonexistent}".{mkv,meta.part}
  exit 1
}
for s in "$@"; do
  log "scene $s"
  (
    set -eE
    trap '_failed "$s" "$LINENO" "$BASH_COMMAND"' ERR
    "scene_$s"
    [[ -z ${REC_PID:-} ]] || stop # a scene that forgot to stop
  )
done
declare -F teardown >/dev/null && teardown
echo done
finish
