# The camera: zooms in on the field while the email is typed, and back out for the click.
#   demoshot examples/zoom.sh             (needs firefox)
cursor=1
formats=gif,mp4
width=960 # recorded at twice this, so a 2x close-up stays sharp

setup() {
  browser "file://$PWD/page/index.html"
  settle 10
}

scene_zoom() {
  move 440 560
  record zoom --center 960 540
  sleep 0.3
  glide 600 377 && click
  zoom 640 377 2.2
  write 'sam@example.com' 0.07
  sleep 0.2
  zoom out
  glide 660 432 && click
  sleep 1.4
  stop
}
