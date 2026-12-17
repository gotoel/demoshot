# Records the hero GIF prototypes: stage.html with the live clip (from desktop.sh), one scene per
# style. CLIP_DIR: where notch.sh wrote notch.webm and notch.marks.json.
width=800
fps=25
formats=gif

open_stage() {
  local p=$HOME/stage
  mkdir -p "$p"
  cp "$PWD/stage.html" "$p/"
  cp "$CLIP_DIR/notch.webm" "$p/clip.webm"
  # The notch's place in the clip, for the lines that fly to it.
  { echo 'window.CLIP = "clip.webm"; window.SCENE = "notch"; window.RECORD = "record notch --top 640 360";'
    printf 'window.MARKS = '
    jq -c 'map(.rect = (if .text == "ipc view open" then [217, 0, 833, 650] else [150, 0, 980, 96] end))' "$CLIP_DIR/notch.marks.json"
    echo ';'; } >"$p/data.js"
  python3 -I "$DEMOSHOT_LIB/backdrop.py" aurora 4 1280 720 "$p/backdrop.png"
  browser "file://$p/stage.html#$1"
  settle 10
}
take() { # take STYLE SECONDS
  offcamera open_stage "$1"
  record "$1"
  sleep 0.1
  offcamera key space # the key takes about a second to arrive
  sleep "$2"
  stop
  close browser
  sleep 1
}
scene_hand() { take hand 13; }
scene_lines() { take lines 15; }
scene_dissolve() { take dissolve 15; }
scene_zoom() { take zoom 15; }
scene_wipe() { take wipe 15; }
scene_pullback() { take pullback 15; }
scene_final() { take final 13; }
