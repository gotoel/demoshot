#!/usr/bin/env bash
# Runs inside the hidden desktop: defines the helpers scenes use, then runs setup and the scenes.
#   stage.sh --inside WORK DEMOSCRIPT scene...
# Writes its log to WORK/logs/stage.log: "done" on the last line when every scene ran.
set -uo pipefail
shift # --inside
WORK=$1 file=$2
shift 2
exec >"$WORK/logs/stage.log" 2>&1
cd "$(dirname "$file")" || exit 1
t0=$(date +%s%N)
log() { printf '[%6.2f] %s\n' "$(($(date +%s%N) - t0))e-9" "$*" >&2; }
# However the stage ends (even a demoscript that fails while loading), close the desktop at once
# instead of leaving it to the timeout.
# shellcheck disable=SC2046 # one job id each
trap 'kill $(jobs -p) 2>/dev/null; swaymsg exit >/dev/null 2>&1' EXIT

read -r SCREEN_W SCREEN_H < <(swaymsg -t get_outputs | jq -r '.[0].rect | "\(.width) \(.height)"')
export SCREEN_W SCREEN_H WORK
mkdir -p "$WORK/peek" "$WORK/state"
# A fresh home: apps start with default settings, and nothing personal (names, paths, history,
# your own config) ends up in a recording. Set a file's `home=` to another folder to use it.
export HOME=$WORK/home XDG_CONFIG_HOME=$WORK/home/.config XDG_CACHE_HOME=$WORK/home/.cache \
  XDG_DATA_HOME=$WORK/home/.local/share XDG_STATE_HOME=$WORK/home/.local/state
mkdir -p "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME"
# GTK and Qt apps: dark, the bundled font, drawn on the CPU (no GPU here, and the cheapest path).
for v in 3.0 4.0; do
  mkdir -p "$XDG_CONFIG_HOME/gtk-$v"
  printf '[Settings]\ngtk-application-prefer-dark-theme=1\ngtk-font-name=Inter 10\ngtk-icon-theme-name=Adwaita\ngtk-cursor-theme-name=%s\ngtk-cursor-theme-size=%s\n' \
    "${XCURSOR_THEME:-default}" "${cursor_size:-32}" >"$XDG_CONFIG_HOME/gtk-$v/settings.ini"
done
export XCURSOR_SIZE=${cursor_size:-32}
export GSK_RENDERER=cairo ADW_DEBUG_COLOR_SCHEME=prefer-dark GTK_USE_PORTAL=0 QT_QPA_PLATFORM=wayland
# App settings (GSettings) in a plain file in the fresh home; set them with `gset`.
export GSETTINGS_BACKEND=keyfile
mkdir -p "$XDG_CONFIG_HOME/glib-2.0/settings"
# `demoshot` itself, for demos of demoshot.
mkdir -p "$WORK/bin"
printf '#!/bin/sh\nexec bash %q "$@"\n' "$DEMOSHOT_SELF" >"$WORK/bin/demoshot"
chmod +x "$WORK/bin/demoshot"
export PATH=$WORK/bin:$PATH
# Shells started in apps (terminals use $SHELL): no personal prompt (user@host) or history.
printf '%s\n' "PS1='\[\e[38;5;141m\]❯\[\e[0m\] '" 'HISTFILE=/dev/null' >"$WORK/bin/bashrc"
printf '#!/bin/sh\nexec bash --noprofile --rcfile %q "$@"\n' "$WORK/bin/bashrc" >"$WORK/bin/shell"
chmod +x "$WORK/bin/shell"
export SHELL=$WORK/bin/shell
# shellcheck disable=SC2034 # read by the scenes and the encoder
screen=1280x720 scale=2 fps=30 formats=gif quality=90 cursor=0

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
  local - t=10
  set +eE # what is waited on may fail many times; only the timeout fails the scene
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
  local -
  set +eE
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
_windows() { _tree | jq -r '.. | objects | select(.type? == "con" or .type? == "floating_con") | select(.pid? != null) | .id'; }
_crit() { echo "[con_mark=\"^$1\$\"]"; }
# _find NAME: "id x y width height" of the window named NAME (by app, or wait_window), or of a
# window whose app id or X11 class is NAME.
_find() {
  _tree | jq -er --arg a "$1" 'first(.. | objects | select(.pid? != null)
    | select((.marks // [] | index($a)) or .app_id == $a or .window_properties?.class == $a))
    | "\(.id) \(.rect.x) \(.rect.y) \(.rect.width) \(.rect.height)"'
}
# window_rect NAME: prints "x y width height" of the window (logical pixels).
window_rect() { _find "$1" | cut -d' ' -f2-; }
# wait_window NAME [SECONDS]: waits for a window with app id NAME (or named NAME by app), and
# names it NAME for place, center, focus, close and record --window.
wait_window() {
  wait_for -t "${2:-15}" "window $1" _find "$1" || {
    log "open windows (app id / class): $(_tree | jq -r '[.. | objects | select(.pid? != null) | .app_id // .window_properties?.class // "?"] | join(", ")')"
    return 1
  }
  swaymsg "[con_id=$(_find "$1" | cut -d' ' -f1)] mark --add $1" >/dev/null
}
# app NAME CMD...: starts an app and waits for its first window, which it names NAME.
app() {
  local name=$1 before
  shift
  before=$(_windows | tr '\n' ' ')
  launch "$name" "$@"
  _new() { _windows | grep -vxF -f <(tr ' ' '\n' <<<"$before" | grep . || true) | head -1 | grep .; }
  wait_for -t 15 "a window from $1" _new || return 1
  swaymsg "[con_id=$(_new)] mark --add $name" >/dev/null
}
# place NAME X Y WIDTH HEIGHT
place() { swaymsg "$(_crit "$1") resize set $4 $5, move position $2 $3" >/dev/null; }
# center NAME [WIDTH HEIGHT]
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
user_pref("signon.rememberSignons", false);
user_pref("signon.autofillForms", false);
user_pref("signon.generation.enabled", false);
user_pref("signon.firefoxRelay.feature", "disabled");
user_pref("browser.formfill.enable", false);
user_pref("extensions.formautofill.addresses.enabled", false);
user_pref("extensions.formautofill.creditCards.enabled", false);
EOF
  MOZ_ENABLE_WAYLAND=1 app browser firefox --new-instance --no-remote --profile "$p" --name browser --kiosk "$1"
}

# backdrop PRESET|FILE [SEED]: changes the backdrop (aurora, ember, ocean, forest, dusk, paper,
# a colour like #1e1e2e, or a picture).
backdrop() {
  local f=$1
  if [[ ! -f $f ]]; then
    f=$DEMOSHOT_CACHE/backdrops/$1-${2:-${seed:-4}}-$((SCREEN_W * scale))x$((SCREEN_H * scale)).png
    [[ -f $f ]] || python3 -I "$DEMOSHOT_LIB/backdrop.py" "$1" "${2:-${seed:-4}}" $((SCREEN_W * scale)) $((SCREEN_H * scale)) "$f"
  fi
  swaymsg "output HEADLESS-1 bg $f fill" >/dev/null
}

# gset SCHEMA KEY VALUE: sets an app setting before the app starts, e.g.
#   gset org.gnome.TextEditor style-scheme "'classic-dark'"     (VALUE in GVariant text form)
gset() {
  local f=$XDG_CONFIG_HOME/glib-2.0/settings/keyfile g="[${1//.//}]"
  touch "$f"
  grep -qxF "$g" "$f" || printf '\n%s\n' "$g" >>"$f"
  awk -v g="$g" -v k="$2" -v v="$3" '{ print } $0 == g { print k "=" v }' "$f" >"$f.new" && mv "$f.new" "$f"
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
#   --window NAME [PAD]    around a window, PAD pixels wider on each side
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

# record NAME [where] [--fps N] [--as gif,mp4,webm] [--quality 1-100] [--width PX]: films until
# `stop`. Defaults come from the file's settings fps, formats, quality and width. The picture
# is SCREEN pixels x scale wide unless --width makes it smaller.
record() {
  local name=$1
  shift
  local where=() n f=$fps as=$formats q=$quality wd=${width:-}
  if [[ ${1:-} == --* ]]; then
    n=$(_where_args "$@")
    ((n)) && where=("${@:1:n}") && shift "$n"
  fi
  while (($#)); do
    case $1 in --fps) f=$2 ;; --as) as=$2 ;; --quality) q=$2 ;; --width) wd=$2 ;; *) log "record: unknown option $1"; return 1 ;; esac
    shift 2
  done
  local g
  g=$(_geometry "${where[@]}") || return 1
  REC_CLIP=$WORK/clips/$name REC_GEOM=$g
  printf 'name=%s\nformats=%s\nfps=%s\nquality=%s\nwidth=%s\ngeometry=%q\nskips=()\n' \
    "$name" "$as" "$f" "$q" "$wd" "$g" >"$REC_CLIP.meta.part"
  # -D: a frame every 1/fps s even when nothing moves, so the clip's timing is the real one.
  wf-recorder -D -y -o HEADLESS-1 -r "$f" -g "$g" -c libx264rgb -p crf=0 -p preset=ultrafast -p tune=zerolatency \
    -f "$REC_CLIP.mkv" >"$WORK/logs/rec-$name.log" 2>&1 &
  REC_PID=$!
  # Filming starts with the first frame, when wf-recorder sets up its output, not when it starts.
  wait_for -t 5 "the recorder" grep -q '^Output #0' "$WORK/logs/rec-$name.log" || { _kill_rec; return 1; }
  REC_START=$(date +%s%N)
  echo "start=$REC_START" >>"$REC_CLIP.meta.part"
  log "recording $name at $g"
}
# zoom NAME [SECONDS]              the camera moves in on window NAME
# zoom --rect X Y W H [SECONDS]    ...on a part of the screen, with some room around it
# zoom X Y [FACTOR] [SECONDS]      ...on the screen point X Y, FACTOR times closer (default 2)
# zoom out [SECONDS]               ...and back to the whole picture
# The camera moves like a spring with no bounce over SECONDS (default 1.4): a smooth start and a
# long, gentle settle. It closes in on its target in a straight line, like a lens; zoom waits for it. Recordings are scale times the screen's pixels:
# with the width setting at the recorded size, a close-up up to that factor stays sharp.
zoom() {
  [[ -n ${REC_CLIP:-} && -f $REC_CLIP.meta.part ]] || { log "zoom: not recording"; return 1; }
  local gx gy gw gh r f cx cy d x y w h
  gx=${REC_GEOM%%,*} r=${REC_GEOM#*,}
  gy=${r%% *} r=${r#* } gw=${r%x*} gh=${r#*x}
  _fit() { # how close, for an area W H with a third of room around it
    awk -v a="$gw" -v b="$gh" -v w="$1" -v h="$2" 'BEGIN { z = a / (w * 1.3); if (b / (h * 1.3) < z) z = b / (h * 1.3); printf "%.3f", (z < 1 ? 1 : z > 4 ? 4 : z) }'
  }
  if [[ $1 == out ]]; then
    f=1 cx=$((gx + gw / 2)) cy=$((gy + gh / 2)) d=${2:-1.4}
  elif [[ $1 == --rect ]]; then
    f=$(_fit "$4" "$5") cx=$(($2 + $4 / 2)) cy=$(($3 + $5 / 2)) d=${6:-1.4}
  elif [[ $1 =~ ^[0-9]+$ ]]; then
    f=${3:-2} cx=$1 cy=$2 d=${4:-1.4}
  else
    read -r x y w h < <(window_rect "$1") || { log "zoom: no window $1"; return 1; }
    f=$(_fit "$w" "$h") cx=$((x + w / 2)) cy=$((y + h / 2)) d=${2:-1.4}
  fi
  # When, how long, how close, and the centre as a share of the picture.
  awk -v n="$(date +%s%N)" -v s="$REC_START" -v d="$d" -v f="$f" -v x="$cx" -v y="$cy" -v gx="$gx" -v gy="$gy" -v gw="$gw" -v gh="$gh" \
    'BEGIN { printf "zooms+=(%.3f %.3f %.3f %.4f %.4f)\n", (n - s) / 1e9, d, f, (x - gx) / gw, (y - gy) / gh }' >>"$REC_CLIP.meta.part"
  sleep "$d"
}
# offcamera CMD...: runs CMD and leaves its time out of the recording, for waits nobody wants
# to watch (a build, a page loading). The clip jumps from before to after.
offcamera() {
  local a b
  a=$(($(date +%s%N) - ${REC_START:-0}))
  "$@"
  local rc=$?
  b=$(($(date +%s%N) - ${REC_START:-0}))
  [[ -n ${REC_PID:-} ]] && echo "skips+=($a $b)" >>"$REC_CLIP.meta.part"
  return $rc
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
# mark TEXT [WINDOW | X Y [W H]]: notes TEXT at this moment of the recording (and the window's place), into
# NAME.marks.json beside it: captions, chapters, or timing for a page built around the clip.
mark() {
  [[ -n ${REC_PID:-} ]] || { log "mark: nothing is recording"; return 1; }
  local t rect=null x y w h
  t=$(awk -v n="$(date +%s%N)" -v s="$REC_START" 'BEGIN { printf "%.3f", (n - s) / 1e9 }')
  if [[ ${2:-} =~ ^[0-9]+$ ]]; then rect="[$2,$3,${4:-0},${5:-0}]"
  elif [[ -n ${2:-} ]] && read -r x y w h < <(window_rect "$2"); then rect="[$x,$y,$w,$h]"; fi
  jq -cn --arg text "$1" --argjson t "$t" --argjson rect "$rect" '{t: $t, text: $text, rect: $rect}' >>"$REC_CLIP.marks"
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
  launch wayvnc wayvnc -S "$WORK/state/wayvnc.sock" 127.0.0.1 "$port"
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
_path() { # vncdo moves from the pointer to X Y (lib/pointer.py, ported from ghost-cursor)
  local x0 y0
  read -r x0 y0 < <(_pos)
  SCALE=${scale:-2} SCREEN_W=$SCREEN_W SCREEN_H=$SCREEN_H SEED=${seed:-} POINTER_SPEED=${pointer_speed:-1} POINTER_ARC=${pointer_arc:-1} \
    POINTER_OVERSHOOT=${pointer_overshoot:-1} python3 -I "$DEMOSHOT_LIB/pointer.py" "$x0" "$y0" "$1" "$2" "${3:-}" "${4:-}"
  printf ' pause 0.08' # a beat on the target before a click
}
# glide X Y [SECONDS] [WIDTH]: moves the pointer there along a natural curve, ported from
# ghost-cursor: a bend off to one side, timed by Fitts's law (longer and smaller targets take
# longer; WIDTH is the target's width, default 100), paced like a reaching hand, and on long
# moves a little past the target and back. The same on every run. Settings: pointer_speed
# (default 1; 1.5 is half as fast again), pointer_arc (default 1; 0 is a straight line) and
# pointer_overshoot (default 1; 0 never goes past the target).
glide() {
  # shellcheck disable=SC2046
  _vnc $(_path "$@") && echo "$1 $2" >"$WORK/state/pointer"
}
# drag X Y [X Y...] [SECONDS]: with the left button held, moves through the points on a smooth
# curve, SECONDS for each stretch (default 0.4): to draw, select or move things.
drag() {
  local pts=() x0 y0
  read -r x0 y0 < <(_pos)
  pts=("$x0" "$y0" "$@")
  local t=0.4
  ((${#pts[@]} % 2)) && t=${pts[-1]} && unset 'pts[-1]'
  # shellcheck disable=SC2046
  _vnc mousedown 1 $(printf '%s\n' "${pts[@]}" | awk -v t="$t" -v s="${scale:-2}" '
    { p[n++] = $1 } END {
      m = n / 2; k = int(t * 60); if (k < 2) k = 2
      for (i = 0; i < m - 1; i++) for (j = 1; j <= k; j++) {
        u = j / k
        for (c = 0; c < 2; c++) { # Catmull-Rom through the points
          a = p[2 * (i > 0 ? i - 1 : i) + c]; b = p[2 * i + c]; d = p[2 * (i + 1) + c]; e = p[2 * (i + 2 < m ? i + 2 : i + 1) + c]
          q[c] = 0.5 * (2 * b + (-a + d) * u + (2 * a - 5 * b + 4 * d - e) * u * u + (-a + 3 * b - 3 * d + e) * u * u * u)
        }
        printf "move %d %d pause 0.016 ", q[0] * s, q[1] * s
      } }') mouseup 1 && echo "${pts[-2]} ${pts[-1]}" >"$WORK/state/pointer"
}
# click [BUTTON]: 1 left (default), 2 middle, 3 right.
click() { _vnc mousedown "${1:-1}" pause 0.11 mouseup "${1:-1}"; }
# dclick: a double click with the left button.
dclick() { _vnc mousedown 1 pause 0.06 mouseup 1 pause 0.09 mousedown 1 pause 0.06 mouseup 1; }
# scroll up|down [TIMES]
scroll() { local b=4 i a=(); [[ $1 == down ]] && b=5; for ((i = 0; i < ${2:-1}; i++)); do a+=(click "$b" pause 0.05); done; _vnc "${a[@]}"; }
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
# sway hides an idle pointer only once it has moved: move it out of the way.
((cursor)) || swaymsg "seat seat0 cursor set $((SCREEN_W - 1)) $((SCREEN_H - 1))" >/dev/null
# The pointer's look for apps that ask GSettings (GTK on Wayland) rather than the environment.
gset org.gnome.desktop.interface cursor-theme "'${XCURSOR_THEME:-default}'"
gset org.gnome.desktop.interface cursor-size "${cursor_size:-32}"
export XCURSOR_SIZE=${cursor_size:-32}
python3 -I "$DEMOSHOT_LIB/backdrop.py" covers "$WORK/covers" >/dev/null 2>&1 &
covers_pid=$!

finish() {
  [[ -f $WORK/state/pids ]] && xargs -r kill <"$WORK/state/pids" 2>/dev/null
  # shellcheck disable=SC2046 # one job id each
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
  grim -s 0.5 "$WORK/peek/failed-$1.png" # what the screen showed, in ~/.cache/demoshot/last
  [[ -n ${REC_PID:-} ]] && _kill_rec
  rm -f "${REC_CLIP:-/nonexistent}".{mkv,meta.part,marks}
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
echo 'done'
finish
