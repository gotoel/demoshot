#!/usr/bin/env bash
# demoshot compare: puts recordings from two runs together, labelled, for pull requests.
#   compare.sh BEFORE AFTER [-o DIR] [--side | --stack] [--labels A,B] [--width PX] [--quality Q]
# BEFORE and AFTER are two folders (same-named recordings are paired) or two files.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: demoshot compare BEFORE AFTER [options]

BEFORE and AFTER: two folders from two runs (same-named recordings are paired), or two files.
Each pair becomes one GIF with both clips playing together, labelled; an MP4 too when both
sides have one; a PNG for stills.

Options:
  -o, --out DIR      where they go (default: ./demoshot-compare)
      --side         side by side (default for clips taller than wide)
      --stack        one above the other (default for wide clips)
      --labels A,B   the two labels (default: Before,After)
      --width PX     scale the result down to this width
      --quality Q    GIF quality, 1-100 (default: 90)
EOF
}

out=$PWD/demoshot-compare layout='' labels='Before,After' width='' quality=90
args=()
while (($#)); do
  case $1 in
    -o | --out) out=$(realpath -m "$2") && shift ;;
    --side) layout=side ;;
    --stack) layout=stack ;;
    --labels) labels=$2 && shift ;;
    --width) width=$2 && shift ;;
    --quality) quality=$2 && shift ;;
    -h | --help) usage && exit ;;
    -*) echo "demoshot compare: unknown option $1" >&2 && exit 2 ;;
    *) args+=("$1") ;;
  esac
  shift
done
((${#args[@]} == 2)) || { usage >&2; exit 2; }
before=${args[0]} after=${args[1]}
lab_a=${labels%%,*} lab_b=${labels#*,}
sheets=${XDG_CACHE_HOME:-$HOME/.cache}/demoshot/compare
mkdir -p "$out" && rm -rf "$sheets" && mkdir -p "$sheets"
tmp=$(mktemp -d -t demoshot-compare.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
printf '%s' "$lab_a" >"$tmp/a.txt"
printf '%s' "$lab_b" >"$tmp/b.txt"

# A font for the labels: the bundled Inter, else DejaVu Sans, else whatever fontconfig gives.
font=''
for d in ${DEMOSHOT_FONTS:-}; do
  font=$(find "$d" -name 'InterVariable.ttf' -o -name 'DejaVuSans.ttf' 2>/dev/null | sort -r | head -1)
  [[ -n $font ]] && break
done
[[ -n $font ]] || font=$(fc-match -f '%{file}' sans 2>/dev/null || true)
[[ -f $font ]] || { echo "demoshot compare: no font found for the labels" >&2; exit 1; }

pretty() {
  local p=$1
  # shellcheck disable=SC2088 # a path to show, not to use
  if [[ $p == "$PWD"/* ]]; then p=${p#"$PWD"/}; elif [[ $p == "$HOME"/* ]]; then p="~/${p#"$HOME"/}"; fi
  echo "$p"
}
probe() { ffprobe -v error -select_streams v:0 -show_entries "$1" -of csv=p=0:s=x "$2" | head -1; }
dur() { # seconds; GIFs often have no duration on the stream
  local d
  d=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$1")
  [[ $d =~ ^[0-9.]+$ ]] && echo "$d" || echo 0
}
rate() { # frames a second, at most 50
  local r
  r=$(probe stream=avg_frame_rate "$1")
  awk -v r="$r" 'BEGIN { split(r, a, "/"); f = (a[2] > 0 ? a[1] / a[2] : 30); f = int(f + 0.5); print (f < 1 ? 30 : (f > 50 ? 50 : f)) }'
}

# make A B OUT: the pair as one picture or clip.
make() {
  local a=$1 b=$2 o=$3 ext=${3##*.} wa ha wb hb W H fs bar lay fps da db d vf
  read -r wa ha < <(probe stream=width,height "$a" | tr x ' ')
  read -r wb hb < <(probe stream=width,height "$b" | tr x ' ')
  W=$((wa > wb ? wa : wb)) H=$((ha > hb ? ha : hb))
  lay=${layout:-$( ((W >= H)) && echo stack || echo side)}
  # Labels in a bar above each clip, sized to the picture.
  fs=$(((W > H ? W : H) / 40)) && ((fs < 14)) && fs=14
  ((fs > 40)) && fs=40
  bar=$((fs * 2))
  local pre='' post
  if [[ $ext != png ]]; then
    fps=$(rate "$b") da=$(dur "$a") db=$(dur "$b")
    d=$(awk -v x="$da" -v y="$db" 'BEGIN { print (x > y ? x : y) }')
    pre="fps=$fps,"
  fi
  panel() { # INPUT LABELFILE COLOUR DURATION
    local p="[$1:v]$pre"
    [[ $ext != png ]] && p+="tpad=stop_mode=clone:stop_duration=$(awk -v d="$d" -v x="$4" 'BEGIN { print d - x + 0.1 }'),"
    p+="format=yuv444p,pad=$W:$H:(ow-iw)/2:(oh-ih)/2:color=0x16141f,pad=$W:$((H + bar)):0:$bar:color=0x16141f,"
    p+="drawtext=fontfile='$font':textfile='$2':fontsize=$fs:fontcolor=$3:x=$((fs * 3 / 4)):y=($bar-th)/2"
    echo "$p"
  }
  vf="$(panel 0 "$tmp/a.txt" 0xa6a1b8 "${da:-0}")[a];$(panel 1 "$tmp/b.txt" 0xf2f0f7 "${db:-0}")[b];"
  local ow=$W
  if [[ $lay == stack ]]; then vf+="[a][b]vstack"; else vf+="[a]pad=iw+$fs:ih[a2];[a2][b]hstack" && ow=$((2 * W + fs)); fi
  local full=$ow
  [[ -n $width ]] && ((width < ow)) && ow=$width
  [[ $ext != png ]] && vf+=",trim=duration=$d"
  ((ow < full)) && vf+=",scale=$ow:-2:flags=lanczos"
  post="[v]"
  [[ $ext == mp4 ]] && vf+=",pad=ceil(iw/2)*2:ceil(ih/2)*2"
  vf+="$post"
  case $ext in
    png) ffmpeg -v error -y -i "$a" -i "$b" -filter_complex "${vf//format=yuv444p,/}" -map "$post" -frames:v 1 "$o" ;;
    gif)
      ffmpeg -v error -i "$a" -i "$b" -filter_complex "$vf" -map "$post" -pix_fmt yuv444p -color_range pc -f yuv4mpegpipe - |
        gifski --quiet --fps "$fps" --quality "$quality" --motion-quality 100 --width "$ow" -o "$o" - ;;
    mp4)
      ffmpeg -v error -y -i "$a" -i "$b" -filter_complex "$vf" -map "$post" \
        -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -movflags +faststart -an "$o" ;;
  esac
  local wh
  wh=$(probe stream=width,height "$o")
  if [[ $ext == png ]]; then
    printf '%-22s %5s  %s  still\n' "$(pretty "$o")" "$(du -h "$o" | cut -f1)" "$wh"
  else
    printf '%-22s %5s  %s  %.1fs\n' "$(pretty "$o")" "$(du -h "$o" | cut -f1)" "$wh" "$d"
  fi
  # A contact sheet of the GIF, for checking it without watching it.
  if [[ $ext == gif ]]; then
    ffmpeg -v error -y -i "$o" -vf "fps=8/$(awk -v d="$d" 'BEGIN { print (d > 0.1 ? d : 0.1) }'),scale=480:-2,tile=4x2:padding=6:color=0x202020" \
      -frames:v 1 -q:v 4 "$sheets/$(basename "$o" .gif).sheet.jpg"
  fi
}

# Pairs: name -> the best source on each side (MP4 keeps colours better than GIF).
declare -A A B
add() { # SIDE FILE
  local f=$2 n=${2##*/} e
  e=${n##*.} n=${n%.*}
  case $e in gif | mp4 | webm | png) ;; *) return ;; esac
  [[ $n == *.sheet ]] && return
  local -n side=$1
  if [[ -z ${side[$n]:-} || $e == mp4 || ($e == webm && ${side[$n]##*.} == gif) ]]; then side[$n]=$f; fi
  [[ $e == mp4 ]] && side[$n.mp4]=$f
  return 0
}
if [[ -f $before && -f $after ]]; then
  # Two files: the result takes the after file's name.
  n=${after##*/} && n=${n%.*}
  A[$n]=$before B[$n]=$after
  [[ $before == *.mp4 && $after == *.mp4 ]] && A[$n.mp4]=$before B[$n.mp4]=$after
elif [[ -d $before && -d $after ]]; then
  for f in "$before"/*; do add A "$f"; done
  for f in "$after"/*; do add B "$f"; done
else
  echo "demoshot compare: give two folders or two files" >&2 && exit 2
fi

made=0
for n in $(printf '%s\n' "${!B[@]}" | grep -v '\.mp4$' | sort); do
  if [[ -z ${A[$n]:-} ]]; then echo "only in $(pretty "$(realpath "$after")"): $n (new: use it as it is)" >&2 && continue; fi
  a=${A[$n]} b=${B[$n]}
  if cmp -s "$a" "$b"; then echo "unchanged: $n" >&2 && continue; fi
  if [[ ${b##*.} == png ]]; then
    [[ ${a##*.} == png ]] && make "$a" "$b" "$out/$n.png" && made=$((made + 1))
    continue
  fi
  make "$a" "$b" "$out/$n.gif"
  [[ -n ${A[$n.mp4]:-} && -n ${B[$n.mp4]:-} ]] && make "${A[$n.mp4]}" "${B[$n.mp4]}" "$out/$n.mp4"
  made=$((made + 1))
done
for n in $(printf '%s\n' "${!A[@]}" | grep -v '\.mp4$' | sort); do
  [[ -n ${B[$n]:-} ]] || echo "only in $(pretty "$(realpath "$before")"): $n" >&2
done
((made)) && echo "contact sheets: $(pretty "$sheets")"
exit 0
