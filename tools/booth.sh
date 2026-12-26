#!/usr/bin/env bash
# 攤位模式（園遊會、devJam 現場試玩）：一開就進冰羽踏雪第 1 關，鎖住 M 和 Esc，
# 45 秒沒人碰就清存檔、回第 1 關自動示範（規則見 scripts/booth.gd）。
#
# 用法（在專案資料夾裡）：
#   bash tools/booth.sh                         # 用預設的 Godot 位置
#   GODOT=/路徑/Godot bash tools/booth.sh        # 指定 Godot 執行檔
#   bash tools/booth.sh --fullscreen            # 後面的參數會原樣交給 Godot
#
# 存檔放在專案底下的 .booth_home/（不會動到你自己玩的存檔）；換人時只清這個資料夾裡的存檔。

set -euo pipefail
cd "$(dirname "$0")/.."

GODOT="${GODOT:-}"
if [ -z "$GODOT" ]; then
	for g in /Applications/Godot.app/Contents/MacOS/Godot "$(command -v godot 2>/dev/null || true)" "$(command -v Godot 2>/dev/null || true)"; do
		if [ -n "$g" ] && [ -x "$g" ]; then
			GODOT="$g"
			break
		fi
	done
fi
if [ -z "$GODOT" ]; then
	echo "找不到 Godot：請用 GODOT=/路徑/Godot bash tools/booth.sh" >&2
	exit 1
fi

BOOTH_HOME="$PWD/.booth_home"
mkdir -p "$BOOTH_HOME"
# 第一次換 HOME 時，Godot 的編輯器設定也會建在這裡（不影響原本的）
FUNNY_BOOTH_SANDBOX=1 HOME="$BOOTH_HOME" XDG_DATA_HOME="$BOOTH_HOME/.local/share" \
	"$GODOT" --path . "$@" -- --booth
