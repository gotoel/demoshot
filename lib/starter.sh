# Demo recordings for this project, made with demoshot on a hidden desktop.
#   demoshot --check THIS_FILE     try it: contact sheets only, in ~/.cache/demoshot/last
#   demoshot --out docs THIS_FILE  record; one line per file written
#   demoshot guide                 how it all works
# This file is a demoscript: bash plus demoshot's helpers. It runs in a fresh, empty home
# folder, from the folder it is in.

# ---- settings (all optional)
screen=1280x720  # the desktop, in logical pixels; recordings are 2x sharper
backdrop=aurora  # aurora ember ocean forest dusk paper, a colour like '#1e1e2e', or a picture
formats=gif      # any of gif,mp4,webm
# width=1280     # scale recordings down to this width (smaller files)
# cursor=1       # show the pointer

# ---- setup: runs once, before the scenes. Start the app and put its window in place.
setup() {
  # Replace foot with your app. `app` waits for its first window and names it.
  # Your app must be on PATH: with Nix, add it to demoshot's extraPackages.
  app main foot -o font=monospace:size=13
  center main 760 400
  settle # wait until the screen stops changing
}

# ---- scenes: one recording each, named after the function (scene_NAME -> NAME.gif).
# A failing command fails only its scene; ~/.cache/demoshot/last/failed-NAME.png shows the screen.
scene_intro() {
  record intro --window main 40 # film the window and 40 pixels around it
  sleep 0.5
  write 'echo "replace me with your app doing its thing"'
  key enter
  sleep 1.5
  stop
}
