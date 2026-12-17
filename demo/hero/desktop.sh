# The live part of demoshot's hero GIF: real apps on the hidden desktop, driven by this script.
# Needs rnote, loupe, gnome-text-editor and notchd on the path.
cursor=1
formats=webm
quality=95

ipc() { notchd ipc call notch "$@"; }
# at NAME DX DY: a point inside window NAME
at() { local x y w h; read -r x y w h < <(window_rect "$1"); echo "$((x + $2)) $((y + $3))"; }

setup() {
  # The notch, with made-up music and weather.
  fake_player spotify
  export NOTCH_FONT=Inter NOTCH_UNITS=fahrenheit NOTCH_WEATHER="sh $PWD/notch/weather.sh" \
    NOTCH_STATS="sh $PWD/notch/stats.sh" NOTCH_BARS="python3 $PWD/notch/bars.py"
  mkdir -p "$XDG_STATE_HOME/notchd" "$HOME/Pictures"
  echo '{"style":"graphite","colour":"album","size":"small","show":["weather"]}' >"$XDG_STATE_HOME/notchd/settings.json"
  launch notchd notchd
  wait_for "the notch" ipc view closed
  ipc openItems "weather,highlow,cpu,gpu"
  cp "$WORK/covers/cover2.png" "$HOME/Pictures/a.png"
  cp "$WORK/covers/cover1.png" "$HOME/Pictures/b.png"
  move 1260 710
  sleep 2
}

# Rnote draws its strokes with OpenGL (on the CPU here); without it they show as boxes.
open_sketch() { GSK_RENDERER=gl app sketch rnote && place sketch 40 150 600 480 && settle 5 --window sketch; }
open_photos() { app photos loupe "$HOME/Pictures/a.png" && place photos 690 110 420 300 && settle 5 --window photos; }
open_notes() { app notes gnome-text-editor --standalone && place notes 730 420 500 270 && settle 5 --window notes; }

scene_desktop() {
  record desktop
  sleep 0.7
  offcamera open_sketch
  mark 'app sketch rnote' sketch
  sleep 0.5
  mark 'glide 77 526 && click' sketch
  glide $(at sketch 37 376) 0.5 && click
  mark 'glide 361 228 && click' sketch
  glide $(at sketch 321 78) 0.45 && click
  mark 'drag 230 420 330 330 430 440 530 340 590 400' sketch
  glide 180 470 0.4
  drag 230 420 330 330 430 440 530 340 590 400 0.26
  mark 'glide 481 228 && click' sketch
  glide $(at sketch 441 78) 0.45 && click
  glide 200 520 0.4
  drag 300 470 400 540 500 470 590 520 0.26
  sleep 0.4
  offcamera open_photos
  mark 'app photos loupe ~/Pictures/a.png' photos
  sleep 0.6
  mark 'glide 770 398 && click' photos
  glide $(at photos 80 288) 0.6 && click
  sleep 0.9
  offcamera open_notes
  mark 'app notes gnome-text-editor' notes
  glide $(at notes 140 110) 0.5 && click
  mark "write 'Made on a desktop nobody sees.'" notes
  write 'Made on a desktop nobody sees.' 0.04
  sleep 0.5
  mark 'ipc view open'
  ipc view open
  sleep 2.6
  ipc view closed
  sleep 1.2
  stop
}
