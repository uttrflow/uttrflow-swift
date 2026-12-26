#!/usr/bin/env bash
# Builds Docs/media/readme-hero.gif from the README screenshots in Docs/media:
# a cross-faded slideshow on a dark canvas, 880 px wide. Frame 0 is the banner,
# so a client that shows only the first frame still shows something meaningful.
# Needs ffmpeg (brew install ffmpeg). Run from anywhere:  Scripts/generate-readme-hero.sh
set -euo pipefail
cd "$(dirname "$0")/.."

slides=(readme-banner readme-dictation readme-suggestions readme-clipboard)
width=880 height=380 fps=10 hold=3 fade=0.6 background=0x0a0b0f
output=Docs/media/readme-hero.gif

inputs=() prepare="" chain="" last="" offset=0
for i in "${!slides[@]}"; do
  inputs+=(-loop 1 -t "$hold" -i "Docs/media/${slides[$i]}.png")
  prepare+="[$i:v]scale=$((width - 24)):$((height - 24)):force_original_aspect_ratio=decrease:flags=lanczos,"
  prepare+="pad=$width:$height:(ow-iw)/2:(oh-ih)/2:color=$background,setsar=1,drawbox=0:0:iw:ih:color=0x30363d:t=1,fps=$fps,format=rgb24[s$i];"
done
last="s0"
for i in $(seq 1 $((${#slides[@]} - 1))); do
  offset=$(awk -v h="$hold" -v f="$fade" -v i="$i" 'BEGIN { printf "%.2f", i * (h - f) }')
  chain+="[$last][s$i]xfade=transition=fade:duration=$fade:offset=$offset[x$i];"
  last="x$i"
done

ffmpeg -v error -y "${inputs[@]}" -filter_complex \
  "${prepare}${chain}[$last]split[a][b];[a]palettegen=max_colors=128:stats_mode=full[p];[b][p]paletteuse=dither=none" \
  -loop 0 "$output"
echo "$output: $(wc -c < "$output") bytes"
