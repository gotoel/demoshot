# The live part of demoshot's hero GIF: notchd on the hidden desktop, driven by this script, with
# made-up music, weather and temperatures. Needs notchd on the path.
cursor=0
formats=webm
quality=95

ipc() { notchd ipc call notch "$@"; }
# step ARGS...: one ipc call, written down as a mark for the stage to show
step() { mark "ipc $*"; ipc "$@"; sleep "${pause:-1.5}"; }

setup() {
  fake_player spotify
  fake_player mpv paused
  export NOTCH_FONT=Inter NOTCH_UNITS=fahrenheit NOTCH_WEATHER="sh $PWD/notch/weather.sh" \
    NOTCH_STATS="sh $PWD/notch/stats.sh" NOTCH_BARS="python3 $PWD/notch/bars.py"
  cat >"$XDG_CONFIG_HOME/kdeglobals" <<'KDE'
[General]
AccentColor=142,58,167

[Colors:View]
DecorationFocus=183,99,203

[Colors:Window]
BackgroundNormal=30,30,30
ForegroundNormal=232,232,232
ForegroundInactive=150,150,150
KDE
  mkdir -p "$XDG_STATE_HOME/notchd"
  echo '{"style":"graphite","colour":"system","size":"small","show":["weather","cpu"]}' >"$XDG_STATE_HOME/notchd/settings.json"
  launch notchd notchd
  wait_for "the notch" ipc view closed
  ipc openItems "weather,highlow,rain,cpu,gpu,memory"
  sleep 2
}

scene_notch() {
  record notch --top 640 360
  sleep 1
  step size medium
  step colour album
  step style outline
  pause=2.6 step view open
  mark 'player spotify Next'
  player spotify Next
  sleep 2.2
  step view closed
  pause=1.8 step style island
  stop
}
