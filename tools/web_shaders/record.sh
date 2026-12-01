#!/bin/bash
# 重錄網頁版的著色器清單 → assets/web/shader_pack.tres（為什麼要錄、怎麼用，見同一層的 README.md）
#   bash tools/web_shaders/record.sh
# 要：Godot 4.7（環境變數 GODOT 指到執行檔，預設 godot）、Web 匯出範本、Node 18 以上、Google Chrome、python3。
# 大約 15 分鐘；不開視窗、靜音，不會動到自己的 Chrome 和遊戲存檔。
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
GODOT=${GODOT:-godot}
PORT=${PORT:-8765}
WORK=$(mktemp -d "${TMPDIR:-/tmp}/fb-shaders.XXXXXX")
trap 'kill $SERVER 2>/dev/null || true; rm -rf "$WORK"' EXIT

echo "1/4 複製專案（掛上錄音用的 rec_nav.gd，拿掉舊的清單）"
rsync -a --exclude .git --exclude build --exclude exports "$ROOT"/ "$WORK/src"/
mkdir -p "$WORK/src/_rec"
cp "$HERE/rec_nav.gd" "$WORK/src/_rec/"
rm -f "$WORK/src/assets/web/shader_pack.tres"
printf '\n[autoload]\n\nRecNav="*res://_rec/rec_nav.gd"\n' >> "$WORK/src/project.godot"
# 複本的載入外殼：網址加 ?garg=... 可以傳參數給遊戲（第二輪用它指定畫質「中」）
python3 - "$WORK/src/assets/web/loading_shell.html" <<'PYEOF2'
import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
old = "return engine.start({ 'args': ['--main-pack', pack].concat(GODOT_CONFIG['args'] || []) });"
assert old in s, '載入外殼的 engine.start 改過了，record.sh 要跟著改'
s = s.replace(old, "var ga = new URLSearchParams(location.search).get('garg'); return engine.start({ 'args': ['--main-pack', pack].concat(GODOT_CONFIG['args'] || [], ga ? ['--'].concat(ga.split(' ')) : []) });")
# 舊的清單也從外殼拿掉（不然背景先編、遊戲直接拿編好的，錄不到）
import re
s = re.sub(r"/\*FB_PACK\*/'[^']*';/\*FB_PACK_END\*/", "/*FB_PACK*/'';/*FB_PACK_END*/", s)
open(p, 'w', encoding='utf-8').write(s)
PYEOF2

echo "2/4 匯出網頁版"
mkdir -p "$WORK/web"
"$GODOT" --headless --path "$WORK/src" --export-release "Web" "$WORK/web/index.html" > "$WORK/export.log" 2>&1 \
	|| { tail -20 "$WORK/export.log"; exit 1; }

echo "3/4 用無頭 Chrome 走一遍整個遊戲（約 15 分鐘），再用畫質「中」走一小段（約 2 分鐘）"
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$WORK/web" > /dev/null 2>&1 &
SERVER=$!
sleep 1
node "$HERE/record.mjs" "http://127.0.0.1:$PORT/index.html" "$WORK/rec.json" "$ROOT"
# 選關地圖在畫質中、低把擺設合成調色盤（scripts/static_batch.gd），那幾個著色器只有中、低才用到；無頭 Chrome 自動是「高」
node "$HERE/record.mjs" "http://127.0.0.1:$PORT/index.html?garg=--perf-low=2" "$WORK/rec_mid.json" "$ROOT" --short

echo "4/4 打包"
node "$HERE/pack.mjs" "$ROOT/assets/web/shader_pack.tres" "$WORK/rec.json" "$WORK/rec_mid.json"
