#!/bin/zsh
# Renders the README / launch-post hero (tools/promo/hero.html) to .github/assets/shots/hero-{light,dark}.png at 2x.
# Needs Google Chrome. Serves the repository over HTTP for the duration (WebGL can't read file:// images).
# Usage: tools/promo/render.sh
set -e
cd "$(dirname "$0")/../.."
chrome="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
port=8799
python3 -m http.server $port >/dev/null 2>&1 &
server=$!
trap "kill $server" EXIT
sleep 1
for theme in light dark; do
  "$chrome" --headless=new --hide-scrollbars --force-device-scale-factor=2 --enable-unsafe-swiftshader --use-angle=swiftshader \
    --virtual-time-budget=6000 --window-size=1600,1000 \
    --screenshot="$PWD/.github/assets/shots/hero-$theme.png" "http://localhost:$port/tools/promo/hero.html?theme=$theme" >/dev/null 2>&1
  echo ".github/assets/shots/hero-$theme.png"
done
