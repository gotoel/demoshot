setup() {
  app term foot -o font=monospace:size=15
  center term 640 130
}

scene_hello() {
  record hello --window term 16
  write 'echo hello from demoshot'
  key enter
  sleep 1 && stop
}
