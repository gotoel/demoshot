# A real sign-up page (shadcn/ui), with a close-up: name and email are typed, the camera moves in
# on the passwords while they are typed, then back out for the button.
#   demoshot examples/signup.sh           (needs firefox)
cursor=1
formats=gif,mp4
width=1280 # recorded at twice this, so close-ups stay sharp

# Where the page's parts are on the screen.
declare -A at=([name]="640 246" [email]="640 342" [password]="552 437" [confirm]="727 437" [create]="640 534")
declare -A area=([passwords]="473 387 334 100")
pick() { mark "pick $1" ${at[$1]}; glide ${at[$1]} && click; }
fill() { mark "fill $1 '$2'" ${at[$1]}; glide ${at[$1]} && click; write "$2" 0.07; }
focus() { mark "focus $1" ${area[$1]}; zoom --rect ${area[$1]}; }

setup() {
  browser "file://$PWD/signup/index.html"
  settle 10
}

scene_signup() {
  move 900 650
  record signup
  sleep 0.4
  fill name 'Ada Lovelace'
  fill email 'ada@example.com'
  focus passwords
  fill password 'analytical'
  fill confirm 'analytical'
  sleep 0.3
  mark 'zoom out'
  zoom out
  pick create
  sleep 1.4
  stop
}
