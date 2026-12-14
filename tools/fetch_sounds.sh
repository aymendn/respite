#!/bin/zsh
# Rebuild Respite's sounds from real field and foley recordings (no music, nothing synthesized).
# Source: BigSoundBank by Joseph Sardin, CC0 (public domain), https://bigsoundbank.com
#
# Usage: tools/fetch_sounds.sh [out dir]   (default: Respite/Resources/Sounds; needs ffmpeg)
set -euo pipefail
out=${1:-Respite/Resources/Sounds}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# name        sound#  start  end    fade-in fade-out  peak dBFS   what
sounds=(
  "break-start  1667  0      2.27   0.02    0.4       -12   robin song"
  "break-end    1669  0      3.19   0.02    0.5       -11   robin song"
  "ready        1668  0      2.65   0.02    0.4       -12   robin song"
  "heads-up     1384  7.18   8.10   0.01    0.35      -9    water drops"
  "blink        1384  1.50   2.25   0.01    0.3       -11   water drops"
  "posture      864   10     11.8   0.4     0.8       -16   small stream"
  "step         1742  0      0.44   0.003   0.08      -8    mouse click"
)

for line in $sounds; do
  read -r name id ss to fin fout peak _ <<< "$line"
  src=$work/$id.mp3
  [[ -f $src ]] || curl -fsSL -A "Mozilla/5.0" "https://bigsoundbank.com/UPLOAD/mp3/$id.mp3" -o "$src"
  dur=$(( to - ss ))
  ffmpeg -hide_banner -loglevel error -y -ss $ss -to $to -i "$src" -ac 1 -ar 44100 \
    -af "highpass=f=120,afade=t=in:d=$fin,afade=t=out:st=$(( dur - fout )):d=$fout" "$work/$name.wav"
  max=$(ffmpeg -hide_banner -i "$work/$name.wav" -af volumedetect -f null - 2>&1 | awk '/max_volume/ {print $5}')
  ffmpeg -hide_banner -loglevel error -y -i "$work/$name.wav" -af "volume=$(( peak - max ))dB" -c:a pcm_s16le "$out/respite-$name.wav"
  echo "respite-$name.wav  ← BigSoundBank #$id"
done
