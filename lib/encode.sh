#!/usr/bin/env bash
# Turns one raw clip into its formats, and a contact sheet for checking it.
#   encode.sh CLIP.meta OUT_DIR SHEET_DIR      (CHECK=1: only the contact sheet)
set -euo pipefail
meta=$1 out=$2 sheets=$3
name='' formats=gif fps=30 quality=90 width='' geometry='' start=0 end=0 skips=() zooms=()
# shellcheck disable=SC1090
source "$meta"
clip=${meta%.meta}.mkv
[[ -s $clip ]] || { echo "failed $name: no frames were recorded" >&2; exit 1; }

# The recorder only gets a frame when the screen changes, so the clip can end before `stop`
# was called: hold the last frame for the rest.
want=$(awk -v a="$start" -v b="$end" 'BEGIN { printf "%.3f", (b - a) / 1e9 }')
have=$(ffprobe -v error -select_streams v -show_entries packet=pts_time -of csv=p=0 "$clip" | sort -g | tail -1)
pad=$(awk -v w="$want" -v h="${have:-0}" -v f="$fps" 'BEGIN { p = w - h - 1 / f; printf "%.3f", (p > 0 ? p : 0) }')
vf="fps=$fps,tpad=stop_mode=clone:stop_duration=$pad"
read -r w h < <(ffprobe -v error -select_streams v -show_entries stream=width,height -of csv=p=0:s=x "$clip" | tr x ' ')
# Camera moves from zoom: each eases from where the camera was to where it was asked to go.
if ((${#zooms[@]})); then
  read -r zz zx zy < <(printf '%s\n' "${zooms[@]}" | awk '
    { v[n++] = $1 } END {
      k = n / 5; pz = 1; px = .5; py = .5
      for (i = 0; i < k; i++) { t[i] = v[5*i]; d[i] = v[5*i+1]; z[i] = v[5*i+2]; x[i] = v[5*i+3]; y[i] = v[5*i+4]
        z0[i] = pz; x0[i] = px; y0[i] = py; pz = z[i]; px = x[i]; py = y[i] }
      ez = pz; ex = px; ey = py
      for (i = k - 1; i >= 0; i--) {
        u = sprintf("((it-%.3f)/%.3f)", t[i], d[i])
        S = sprintf("((1-(1+6*%s)*exp(-6*%s))/0.982649)", u, u) # a spring with no bounce
        r = z[i] / z0[i]
        # the centre moves with the zoom, so the camera closes in on its target in a straight line
        W = (r > .999 && r < 1.001) ? S : sprintf("((1-pow(%.5f,-%s))/%.5f)", r, S, 1 - 1 / r)
        ez = sprintf("if(lt(it,%.3f),%.4f,if(lt(it,%.3f),%.4f*pow(%.5f,%s),%s))", t[i], z0[i], t[i] + d[i], z0[i], r, S, ez)
        ex = sprintf("if(lt(it,%.3f),%.4f,if(lt(it,%.3f),%.4f+%.4f*%s,%s))", t[i], x0[i], t[i] + d[i], x0[i], x[i] - x0[i], W, ex)
        ey = sprintf("if(lt(it,%.3f),%.4f,if(lt(it,%.3f),%.4f+%.4f*%s,%s))", t[i], y0[i], t[i] + d[i], y0[i], y[i] - y0[i], W, ey)
      }
      print ez, ex, ey }')
  vf+=",zoompan=z='$zz':x='max(0,min(iw-iw/zoom,($zx)*iw-iw/zoom/2))':y='max(0,min(ih-ih/zoom,($zy)*ih-ih/zoom/2))':d=1:s=${w}x$h:fps=$fps"
fi
# Parts left out with offcamera.
if ((${#skips[@]})); then
  sel='' i=0
  for ((i = 0; i < ${#skips[@]}; i += 2)); do
    sel+="${sel:++}between(t,$(awk -v a="${skips[i]}" -v b="${skips[i + 1]}" 'BEGIN { printf "%.3f,%.3f", a / 1e9, b / 1e9 }'))"
    want=$(awk -v w="$want" -v a="${skips[i]}" -v b="${skips[i + 1]}" 'BEGIN { printf "%.3f", w - (b - a) / 1e9 }')
  done
  vf+=",select='not($sel)',setpts=N/($fps*TB)"
fi
if [[ -n $width ]] && ((width < w)); then
  h=$((h * width / w / 2 * 2)) w=$width
  vf+=",scale=$w:$h:flags=lanczos"
fi

size() { du -h "$1" | cut -f1; }
pretty() { # a path as short as it reads: relative to where demoshot ran, or from ~
  local p=$1 here=${DEMOSHOT_PWD:-$PWD}
  # shellcheck disable=SC2088 # a path to show, not to use
  if [[ $p == "$here"/* ]]; then p=${p#"$here"/}; elif [[ $p == "${DEMOSHOT_HOME:-$HOME}"/* ]]; then p="~/${p#"${DEMOSHOT_HOME:-$HOME}"/}"; fi
  echo "$p"
}
report() { printf '%-22s %5s  %sx%s  %.1fs\n' "$(pretty "$1")" "$(size "$1")" "$w" "$h" "$want"; }

if [[ ${CHECK:-0} != 1 ]]; then
  # Marks, on the clip's own clock (offcamera cuts moved them earlier).
  if [[ -f ${meta%.meta}.marks ]]; then
    # A mark's place, from the screen to where it shows in the picture (after the camera).
    gxy=${geometry%% *} gwh=${geometry#* }
    placed=$(jq -r '[.t, (.rect // [-1, -1, 0, 0])[]] | @tsv' "${meta%.meta}.marks" | awk -v zs="${zooms[*]}" \
      -v gx="${gxy%,*}" -v gy="${gxy#*,}" -v gw="${gwh%x*}" -v gh="${gwh#*x}" '
      function cam(T,   i, u, S, r, W) { cz = 1; cx = .5; cy = .5
        for (i = 0; i < k; i++) { if (T < t[i]) break
          u = (T - t[i]) / d[i]; if (u > 1) u = 1; S = (1 - (1 + 6 * u) * exp(-6 * u)) / 0.982649; r = z[i] / cz
          W = (r > .999 && r < 1.001) ? S : (1 - r ^ -S) / (1 - 1 / r)
          nx = cx + (x[i] - cx) * W; ny = cy + (y[i] - cy) * W; cz = cz * r ^ S; cx = nx; cy = ny } }
      BEGIN { k = split(zs, v, " ") / 5
        for (i = 0; i < k; i++) { t[i] = v[5*i+1]; d[i] = v[5*i+2]; z[i] = v[5*i+3]; x[i] = v[5*i+4]; y[i] = v[5*i+5] } }
      { if ($2 < 0) { print "null"; next }
        cam($1); vw = 1 / cz; vx = cx - vw / 2; vy = cy - vw / 2
        if (vx < 0) vx = 0; if (vx > 1 - vw) vx = 1 - vw; if (vy < 0) vy = 0; if (vy > 1 - vw) vy = 1 - vw
        printf "[%d,%d,%d,%d]\n", (($2 - gx) / gw - vx) / vw * gw, (($3 - gy) / gh - vy) / vw * gh, $4 * cz, $5 * cz }')
    jq -s --argjson sk "$(printf '%s\n' "${skips[@]}" | jq -sc '[range(0; length; 2) as $i | [.[$i] / 1e9, .[$i + 1] / 1e9]]')" \
      --argjson pl "$(jq -sc . <<<"$placed")" \
      'to_entries | map(.value + {rect: $pl[.key]}) | map(.t as $t | .t = ($t - ([$sk[] | select(.[1] <= $t) | .[1] - .[0]] | add // 0)))' \
      "${meta%.meta}.marks" >"$out/$name.marks.json"
  fi
  for f in ${formats//,/ }; do
    o=$out/$name.$f
    case $f in
      gif)
        # Full motion quality, or faint changes (a fade) leave stale pixels behind.
        ffmpeg -v error -i "$clip" -vf "$vf" -pix_fmt yuv444p -color_range pc -f yuv4mpegpipe - |
          gifski --quiet --fps "$fps" --quality "$quality" --motion-quality 100 --width "$w" -o "$o" - ;;
      mp4)
        ffmpeg -v error -y -i "$clip" -vf "$vf,pad=ceil(iw/2)*2:ceil(ih/2)*2" -c:v libx264 -preset slow \
          -crf "$((51 - quality * 33 / 100))" -pix_fmt yuv420p -movflags +faststart -an "$o" ;;
      webm)
        ffmpeg -v error -y -i "$clip" -vf "$vf" -c:v libvpx-vp9 -b:v 0 -crf "$((63 - quality * 40 / 100))" \
          -row-mt 1 -cpu-used 4 -pix_fmt yuv420p -an "$o" ;;
      *) echo "failed $name: unknown format $f" >&2; exit 1 ;;
    esac
    report "$o"
  done
fi

# Contact sheet: 8 frames spread over the clip, small, in a 4x2 grid, for a quick look.
n=8
ffmpeg -v error -y -i "$clip" -vf "$vf,fps=$n/$(awk -v d="$want" 'BEGIN { print (d > 0.1 ? d : 0.1) }'),scale=480:-2,tile=4x2:padding=6:color=0x202020" \
  -frames:v 1 -q:v 4 "$sheets/$name.sheet.jpg"
[[ ${CHECK:-0} == 1 ]] && report "$sheets/$name.sheet.jpg"
exit 0
