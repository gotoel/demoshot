# A form, with a close-up: a name is typed, the camera moves in on the plans and settings while
# they are picked, then back out for the button.
#   demoshot examples/form.sh             (needs firefox)
cursor=1
formats=gif,mp4
width=1120 # recorded at twice this, so close-ups stay sharp

# Where the form's parts are on the screen (form/index.html lays them out in fixed pixels).
declare -A at=([name]="640 263" [pro]="639 337" [backups]="888 420" [create]="640 549")
declare -A area=([plans]="371 298 538 150")
pick() { mark "pick $1" ${at[$1]}; glide ${at[$1]} && click; }
focus() { mark "focus $1" ${area[$1]}; zoom --rect ${area[$1]}; }

setup() {
  browser "file://$PWD/form/index.html"
  settle 10
}

scene_form() {
  move 420 640
  record form --center 1120 630
  sleep 0.5
  pick name
  mark "write 'aurora-site'" ${at[name]}
  write 'aurora-site' 0.09
  sleep 0.3
  focus plans
  sleep 0.3
  pick pro
  sleep 0.4
  pick backups
  sleep 0.5
  mark 'zoom out'
  zoom out
  pick create
  sleep 1.3
  stop
}
