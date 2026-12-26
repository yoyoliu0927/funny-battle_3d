extends "res://levels/ice/rescue_battle.gd"
## 【冰雪島 2 守衛】守衛不怕香蕉皮，要把別人撞過去。
## 保底：一片放阿土第一段（撞上守衛、兩人進冰洞甲），一片放阿水第一段（滑進冰洞乙）。
## 進階：只丟一片在阿土第一段靠後的位置，阿土先撞上走到線上的阿水，再帶走守衛。

func _make_items() -> Array:
	return [
		BananaItem.new().uses_shared(2).cooldown_sec(0.0),
	]

func _enemy_specs() -> Array:
	return [
		rusher("阿土", Vector3(-11.0, 0, -6.8), [Vector3(-3.0, 0, -6.8), Vector3(-2.0, 0, -1.0)]),
		guard("守衛", Vector3(2.5, 0, -6.8)),
		rusher("阿水", Vector3(-6.6, 0, -12.4), [Vector3(-0.6, 0, -6.4), Vector3(-0.6, 0, -3.6)]),
	]

func _checklist() -> Array:
	return [
		{"id": "rescue", "text": "救出企鵝"},
		{"id": "pile", "text": "有人倒栽雪堆", "hint": "紅線的另一段通到哪？"},
		{"id": "one_banana", "text": "只丟一片香蕉皮", "hint": "等第二個人走到線上 [Tab]"},
	]

func _how_to() -> String:
	return "守衛：家豪走進紅圈才會撲"

## 按 H 的說明卡「這一關」：規則（右邊）和兩層提示（左邊，輸 1 次、3 次才打開；後面那張比較直白）
func _level_rule() -> String:
	return "守衛站著不動，家豪走進他的紅圈，他才會撲過去。\n\n守衛不怕香蕉皮：把別人撞過去。"

func _level_hints() -> Array:
	return [
		"阿土的紅線經過守衛前面：讓阿土滑過去撞他。",
		"一片丟在阿土的第一段（撞上守衛、一起進冰洞），另一片丟在阿水的第一段。",
	]

func _defeat_tip() -> String:
	return "另一條紅線也能放"

func _defeat_tip_for(who: String) -> String:
	return "守衛會被什麼撞到？" if who == "守衛" else "另一條紅線也能放"

func _level_setup() -> void:
	super()
	preview_full = false   # 第 2 關開始：瞄準只給方向，結果自己想
	# 追人繞洞不開（第 1、2 關維持舊行為）
	show_names_always = true
	# 時機只在第三顆星露面：「差一點」的記號從頭就有；交叉點和剪影拿過第一顆星才開
	aid_last_try = 1
	aid_tab_seconds = true
	aid_cross_mark = true
	aid_ghost = true
	aid_after_first_star = true
	timing_slider = "阿土"
	timing_crosser = "阿水"
	win_line = "唉……一次兩個"
	caught_line = "……他不是不會動嗎"

## 新手教學（圖解）：守衛不會滑 → 走進紅圈他會撲 → 讓工人的白箭頭指到守衛 → 開始
func _tutorial_steps() -> Array:
	return [
		{"item": "banana", "at": ground(Vector3(-6.0, 0, -6.8)), "r": 1.0, "why": "阿土滑出去，會把站著不動的守衛一起撞走"},
		{"start": true, "say": "還有一片換你放，放好就開始", "why": "阿水也會沿著他的紅線跑過來"},
	]
