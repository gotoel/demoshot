# A web page: the pointer clicks into a field, an email is typed, and the button is pressed.
#   demoshot examples/page.sh             (needs firefox)
cursor=1
formats=gif,mp4

setup() {
  browser "file://$PWD/page/index.html"
  settle 10
}

scene_page() {
  move 420 560
  record page --center 640 360
  sleep 0.3
  glide 600 377 0.6 && click
  write 'sam@example.com' 0.07
  sleep 0.2
  glide 660 432 0.45 && click
  sleep 1.4
  stop
}
