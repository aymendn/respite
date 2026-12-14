#!/bin/zsh
# Screenshot the landing page in headless Chrome, in light and dark, at desktop and phone widths.
# Usage: tools/shoot_site.sh [name-prefix] [seconds-of-animation]
# Writes build/shots/site-<prefix>-{light,dark}-{desktop,full,phone}.png
set -e
cd "$(dirname "$0")/.."
prefix=${1:-now}; wait_ms=$(( ${2:-3} * 1000 ))
chrome="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
mkdir -p build/shots
url="file://$PWD/site/index.html"
# Headless Chrome won't make a window narrower than ~500 px, and its viewport is shorter than the
# window, so phone and desktop shots go through an iframe of the exact size.
frame() { # w h → a page holding the site in a w×h iframe
  local f="$PWD/build/shots/.frame-$1x$2.html"
  print -r -- "<!doctype html><style>html,body{margin:0;background:#000}iframe{display:block;border:0;width:$1px;height:$2px}</style><iframe src=\"$url\"></iframe>" > "$f"
  echo "file://$f"
}
shoot() { # scheme size out [extra flag]
  local scheme=$1 size=$2 out=$3 extra=$4 flag
  [[ $scheme == dark ]] && flag=0 || flag=1
  timeout 90 "$chrome" --headless=new --hide-scrollbars --force-device-scale-factor=2 \
    --blink-settings=preferredColorScheme=$flag --virtual-time-budget=$wait_ms \
    --allow-file-access-from-files --window-size=$size $extra --screenshot="$PWD/$out" "${5:-$url}" >/dev/null 2>&1
  echo "$out"
}
for scheme in light dark; do
  shoot $scheme 1440,900 build/shots/site-$prefix-$scheme-desktop.png "" "$(frame 1440 900)"
  # Full page with reduced motion, so every section is shown settled rather than mid-fade.
  shoot $scheme 1440,6400 build/shots/site-$prefix-$scheme-full.png --force-prefers-reduced-motion
  shoot $scheme 600,844 build/shots/site-$prefix-$scheme-phone.png "" "$(frame 390 844)"
done
