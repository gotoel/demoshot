# A terminal typing a command, filmed around its window.
#   demoshot examples/terminal.sh          (needs foot)
backdrop=ocean
formats=gif,mp4

setup() {
  app term foot -o font=monospace:size=11
  center term 720 400
}

scene_terminal() {
  record terminal --window term 40
  sleep 0.5
  write 'echo "hello from a hidden desktop"'
  key enter
  sleep 1.5
  stop
}
