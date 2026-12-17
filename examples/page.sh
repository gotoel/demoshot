# A web page: the pointer glides to a button and clicks it.
#   demoshot examples/page.sh             (needs firefox)
cursor=1
formats=gif,mp4

setup() {
  browser "file://$PWD/page/index.html"
  settle 10
}

scene_page() {
  move 300 200
  record page --center 640 360
  glide 640 360 0.8
  click
  sleep 1.2
  stop
}
