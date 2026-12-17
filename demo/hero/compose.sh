# Records the hero GIF prototypes: stage.html with the live clip (from desktop.sh), one scene per
# style. CLIP_DIR: where desktop.sh wrote desktop.webm and desktop.marks.json.
width=800
fps=25
formats=gif

open_stage() {
  local p=$HOME/stage
  mkdir -p "$p"
  cp "$PWD/stage.html" "$p/"
  cp "$CLIP_DIR/desktop-720.webm" "$p/clip.webm"
  { printf 'window.CLIP = "clip.webm"; window.MARKS = '; cat "$CLIP_DIR/desktop.marks.json"; echo ';'; } >"$p/data.js"
  python3 -I "$DEMOSHOT_LIB/backdrop.py" aurora 4 1280 720 "$p/backdrop.png"
  browser "file://$p/stage.html#$1"
  settle 10
}
take() { # take STYLE SECONDS
  offcamera open_stage "$1"
  record "$1"
  sleep 0.3
  key space
  sleep "$2"
  stop
  close browser
  sleep 1
}
scene_hand() { take hand 15; }
scene_lines() { take lines 17; }
scene_dissolve() { take dissolve 17; }
scene_zoom() { take zoom 17; }
scene_wipe() { take wipe 17; }
scene_pullback() { take pullback 16; }
