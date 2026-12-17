# demoshot's own demo, made with demoshot: `nix run .#demo` writes docs/hero.gif.
# A terminal shows a scenes file, runs demoshot on it, and opens the GIF it made.
width=1280 # the screen at 1x: a smaller GIF

setup() {
  cp hello.sh "$HOME/"
  mkdir -p "$XDG_CONFIG_HOME/imv"
  printf '[options]\nbackground=14121c\n' >"$XDG_CONFIG_HOME/imv/config"
  app term foot --working-directory="$HOME" -o font="JetBrains Mono:size=12" -o pad=20x16 \
    -o colors-dark.alpha=0.94 -o colors-dark.background=16141f
  place term 40 70 700 470
}

scene_hero() {
  record hero
  sleep 0.8
  write 'cat hello.sh' 0.05 && key enter
  sleep 2.8
  write 'demoshot hello.sh' 0.05 && key enter
  # The real run takes a few seconds: left out of the GIF.
  offcamera wait_for -t 60 "the run" bash -c '! pgrep -f "[d]emoshot hello.sh" && test -f ~/demoshot-out/hello.gif'
  sleep 1.6
  write 'imv demoshot-out/hello.gif' 0.05 && key enter
  wait_window imv
  place imv 610 420 620 141
  sleep 3.5
  for b in ember ocean dusk aurora; do backdrop $b && sleep 0.9; done
  sleep 0.6
  stop
}
