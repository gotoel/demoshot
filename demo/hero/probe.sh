cursor=1
at() { local x y w h; read -r x y w h < <(window_rect "$1"); echo "$((x + $2)) $((y + $3))"; }
setup() { GSK_RENDERER=${R:-ngl} app sketch rnote && place sketch 40 150 600 480 && settle 5 --window sketch; window_rect sketch >&2; }
scene_p() {
  peek a0 --window sketch
  glide $(at sketch 37 376) 0.3 && click; sleep 0.5; peek a1 --window sketch
  glide $(at sketch 321 78) 0.3 && click; sleep 0.5; peek a2 --window sketch
  glide 180 470 0.3; drag 230 420 330 330 430 440 0.2; sleep 1.5; peek a3 --window sketch
}
