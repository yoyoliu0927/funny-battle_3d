extends CanvasLayer
## 第一次玩的引導（選關畫面 level_select.gd 用）：新玩家常常不知道下一步要幹嘛，這裡帶兩步：
##   1. 島上（還沒看過路線卡）：右上角的地圖按鈕外面一圈光一直脈動，底下掛一張小紙條「按 M 打開世界地圖」。
##   2. 第一次拉遠到世界地圖：右邊滑進一張「推薦路線」卡（大關順序＋北方／南方兩種玩法），
##      地圖上每座島的島牌旁邊依序跳出 1～5 的號碼，接著號碼一個一個輪流亮，眼睛會跟著順序走一遍。
##      按 Enter／空白／Esc 或點一下收起來，家豪直接飛到推薦的下一座島（新存檔就是冰羽踏雪），再按 Enter 就登島。
## 看過一次就記在手帳存檔（user://journal.cfg 的 [guide] route），之後在世界地圖按 H 可以再叫出來。
## 測試時 Journal.persist = false，不會寫進玩家的存檔。截圖：命令列 -- --guideshots=<資料夾>。

const Journal := preload("res://scripts/hub/journal.gd")
const HubUI := preload("res://scripts/hub/hub_ui.gd")
const UIStyle := preload("res://scripts/ui/ui_style.gd")

## 推薦順序（照劇情：冰雪島教學最完整 → 南方三島 → 最終章）。地圖上沒有的大關自動跳過
const ROUTE := ["ice", "forest", "liuchiyu", "fort", "heaven"]
const REGIONS := [
	{"key": "north", "name": "北方諸國", "ids": ["ice", "heaven"],
		"text": "著重觀察地形與機關、安排道具位置和掌握時機，例如利用冰面與冰洞，或探索畫作與神獸帶來的變化。"},
	{"key": "south", "name": "南方島嶼", "ids": ["forest", "liuchiyu", "fort"],
		"text": "運用飼料、香蕉皮等道具引導家豪，觀察敵人的行動，並配合森林、火、水和要塞機關完成任務。"},
]
const SEEN_SECTION := "guide"
const SEEN_KEY := "route"
const CARD_W := 600.0          # 路線卡多寬（以 1600×900 為準）
const LEFT_W := 170.0          # 左欄（推薦順序）多寬
const COL_GAP := 26.0          # 兩欄中間的空隙
const ROW_H := 40.0            # 推薦順序每一站多高
const BODY := 16.0             # 玩法說明的字級
const LINE := 23.0             # 玩法說明的行高
const POP_DELAY := 0.45        # 卡片滑進來之後，第一個號碼多久跳出來
const POP_GAP := 0.26          # 號碼和號碼之間隔幾秒跳出來
const CYCLE := 0.85            # 號碼全部出來之後，輪流亮一個要幾秒

const INK := Color("3b2a20")
const PAPER := Color("fff8e7")
const PAPER_EDGE := Color("d9c9a8")
const SUB := Color("7a6350")

var map                        # 選關畫面（level_select.gd）
var state := ""                # ""：沒事；"hint"：島上提示按 M；"card"：世界地圖上的路線卡
var _t := 0.0
var _card_t := 0.0             # 路線卡開了幾秒
var _ui: HubUI.Canvas
var _btn_rect := Rect2()
var _card_rect := Rect2()
var _layout := {}              # 路線卡排好的版面（畫面大小變了才重排：換行要一個字一個字量）
var _route: Array = []         # [{"e": entries 的索引, "id", "title", "col"}]，照推薦順序

func _ready() -> void:
	layer = 6                  # 在選關介面（1）上面、手帳（12）和選單底下
	visible = false
	_ui = HubUI.Canvas.new()
	_ui.painter = _paint
	_ui.on_click = _click
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_ui)

static func seen() -> bool:
	return Journal.has(SEEN_SECTION, SEEN_KEY)

## 選關介面出現了（標題畫面收掉、從開場劇情或關卡回來）：還沒看過路線卡就先提示按 M
func arrive() -> void:
	if state == "" and not seen():
		state = "hint"

## 打開路線卡（第一次拉遠到世界地圖自動開；之後在世界地圖按 H）
func open_card() -> void:
	_build_route()
	if _route.is_empty():
		return
	state = "card"
	_card_t = 0.0
	_layout = {}
	_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	map._play("pop")

## 收起路線卡：記下看過了，家豪飛到推薦的下一座島
func close() -> void:
	if state != "card":
		return
	state = ""
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Journal.mark(SEEN_SECTION, SEEN_KEY)
	map._play("click")
	var e: int = map._next_isle()
	if e >= 0 and e != map.selected and map._map:
		map._jump_to(e, map._first_open_stage_of(e))

func is_open() -> bool:
	return state == "card"

## level_select 的 _unhandled_input 先問這裡；回傳 true 就是吃掉了
func input(ev: InputEvent) -> bool:
	if not (ev is InputEventKey):
		return false
	if not ev.pressed or ev.echo:
		return state == "card"
	if state == "card":
		match ev.keycode:
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE, KEY_H, KEY_BACKSPACE:
				close()
			KEY_V:
				return false           # 聲音照常可以開關
		return true
	if ev.keycode == KEY_H and map._map and map._zoom > 0.5 and not map._busy() and not map._starting:
		open_card()
		return true
	return false

func _click(_pos: Vector2) -> void:
	if state == "card" and _card_t > 0.25:
		close()                        # 點哪裡都收起來（按鈕、卡片、外面）

## 什麼時候可以露臉：標題畫面收掉了、介面開著、沒有在釣魚／打碟／看手帳／開船
func _can_show() -> bool:
	if map == null or map._title != null or map._layer == null or not map._layer.visible or map._starting:
		return false
	if map._fishing.active or map._dj.active or map._journal.is_open():
		return false
	if not map._sail.is_empty() or not map._yard.is_empty() or map._tod_open:
		return false
	return true

func _process(dt: float) -> void:
	_t += dt
	if state == "":
		visible = false
		return
	if state == "hint" and map._map and map._zoom > 0.92 and _can_show():
		open_card()                    # 第一次拉遠到世界地圖：路線卡自己出來
	if state == "card":
		if not map._map:
			# 不在世界地圖了（照理不會：卡片開著按鍵都被吃掉）：收回提示狀態，下次拉遠再開
			state = "hint" if not seen() else ""
			_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
		else:
			_card_t += dt
	var on: bool = _can_show() and (state == "card" or (state == "hint" and map._zoom < 0.5))
	visible = on
	if on:
		_ui.queue_redraw()

# ================================================================== 畫

func _paint(c: Control) -> void:
	var u := HubUI.scale_of(c.size)
	if state == "hint":
		_paint_hint(c, u)
	elif state == "card":
		_paint_card(c, u)

## 島上：地圖按鈕外面一圈脈動的光＋底下一張小紙條
func _paint_hint(c: Control, u: float) -> void:
	var r: Rect2 = map._map_rect
	if r.size == Vector2.ZERO:
		return
	var ctr := r.get_center() + Vector2(0, -2) * u
	var k := fmod(_t, 1.3) / 1.3
	c.draw_arc(ctr, (40.0 + 26.0 * k) * u, 0, TAU, 48, Color(1.0, 0.86, 0.3, 0.85 * (1.0 - k)), 6.0 * u * (1.0 - k) + 1.5, true)
	c.draw_arc(ctr, 41.0 * u, 0, TAU, 48, Color(1.0, 0.78, 0.2, 0.8 + 0.2 * sin(_t * 5.0)), 5.5 * u, true)
	# 紙條：尖角往上指著按鈕，整張上下輕輕跳
	var bob := sin(_t * 3.2) * 4.0 * u
	var l1 := "第一次來？"
	var l2 := "打開世界地圖，看看先去哪"
	var ts := 21.0 * u
	var ks := 18.0 * u
	var cap := UIStyle.keycap_size("M", ks)
	var w := maxf(HubUI.text_w(l1, ts), cap.x + 8 * u + HubUI.text_w(l2, ts)) + 44 * u
	var h := 92.0 * u
	var vs := c.size
	var top := r.end.y + 34 * u + bob
	var x := clampf(ctr.x - w * 0.5, 16 * u, vs.x - w - 16 * u)
	var box := Rect2(Vector2(x, top), Vector2(w, h))
	c.draw_style_box(map._box(PAPER, PAPER_EDGE, 20 * u, 3.0), box)
	var tip := Vector2(ctr.x, r.end.y + 12 * u + bob)
	c.draw_colored_polygon(PackedVector2Array([Vector2(ctr.x - 14 * u, top + 4.0), Vector2(ctr.x + 14 * u, top + 4.0), tip]), PAPER)
	c.draw_polyline(PackedVector2Array([Vector2(ctr.x - 14 * u, top + 1.0), tip, Vector2(ctr.x + 14 * u, top + 1.0)]), PAPER_EDGE, 3.0, true)
	HubUI.text(c, Vector2(x + 22 * u, top + 36 * u), l1, ts, SUB)
	var ky := top + 50 * u
	var kx := x + 22 * u
	kx += UIStyle.draw_keycap(c, Vector2(kx, ky), "M", ks).x + 8 * u
	HubUI.text(c, Vector2(kx, ky + cap.y * 0.5 + ts * 0.36), l2, ts, INK)

## 推薦順序：照 ROUTE 找出地圖上有的大關
func _build_route() -> void:
	_route = []
	for id in ROUTE:
		for e in range(1, map.entries.size()):
			var ch: Dictionary = map.entries[e].ch
			if String(ch.get("id", "")) == id and map._playable(ch):
				_route.append({"e": e, "id": id, "title": String(ch.title), "col": map._feather_col(ch)})
				break

func _title_of(id: String) -> String:
	for r in _route:
		if String(r.id) == id:
			return String(r.title)
	return ""

## 路線卡排版（左欄：推薦順序；右欄：北方／南方兩種玩法）：畫面大小變了才重排（換行要一個字一個字量）
func _lay(u: float, vs: Vector2) -> Dictionary:
	var key := Vector2(vs.x, vs.y)
	if _layout.get("key", Vector2.ZERO) == key:
		return _layout
	var L := {"key": key}
	var w := CARD_W * u
	var pad := 24.0 * u
	var lw := LEFT_W * u
	var rw := w - pad * 2.0 - lw - COL_GAP * u
	var regs: Array = []
	var rh := 30.0 * u                          # 右欄小標
	for rg in REGIONS:
		var names: Array = []
		for id in rg.ids:
			var t := _title_of(String(id))
			if t != "":
				names.append(t)
		var lines := _wrap(String(rg.text), BODY * u, rw - 6 * u)
		regs.append({"rg": rg, "names": "、".join(names), "lines": lines})
		rh += 38 * u + lines.size() * LINE * u + 10 * u
	var lh := 30.0 * u + _route.size() * ROW_H * u   # 左欄小標＋每一站
	L.regs = regs
	L.w = w
	L.pad = pad
	L.lw = lw
	L.rw = rw
	L.body = maxf(lh, rh)
	L.h = pad + 44 * u + L.body + 12 * u + 52 * u + pad
	_layout = L
	return L

func _paint_card(c: Control, u: float) -> void:
	var vs := c.size
	var L := _lay(u, vs)
	var k := clampf(_card_t / 0.32, 0.0, 1.0)
	var ek := 1.0 - pow(1.0 - k, 3.0)
	# 地圖稍微暗一點：看得出現在在看卡片，但島和號碼都還看得清楚
	c.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.03, 0.08, 0.15, 0.22 * ek))
	_paint_badges(c, u)
	# 卡片放右上角（右上角按鈕底下）：世界地圖右上是一片海，不會蓋到推薦順序裡的島
	var w: float = L.w
	var h: float = L.h
	var pos := Vector2(vs.x - w - 28 * u + (1.0 - ek) * 80 * u, 132 * u)
	_card_rect = Rect2(pos, Vector2(w, h))
	var a := ek
	c.draw_style_box(map._box(Color(PAPER, a), Color(PAPER_EDGE, a), 22 * u, 3.0), _card_rect)
	var pad: float = L.pad
	var x0 := pos.x + pad
	var y := pos.y + pad
	# 標題：紅色緞帶的小書籤＋大字
	c.draw_rect(Rect2(Vector2(pos.x + w - 70 * u, pos.y - 6 * u), Vector2(24 * u, 48 * u)), Color(UIStyle.RIBBON, a))
	c.draw_colored_polygon(PackedVector2Array([Vector2(pos.x + w - 70 * u, pos.y + 42 * u), Vector2(pos.x + w - 46 * u, pos.y + 42 * u), Vector2(pos.x + w - 58 * u, pos.y + 33 * u)]), Color(PAPER, a))
	HubUI.text(c, Vector2(x0, y + 30 * u), "第一次出航？", 30.0 * u, Color(INK, a))
	y += 44 * u
	var body_top := y
	# ---- 左欄：推薦順序。號碼圓圈（跟地圖上的號碼同色）用虛線串起來，輪到的那一站亮起來
	HubUI.text(c, Vector2(x0, y + 18 * u), "推薦順序", 18.0 * u, Color(SUB, a))
	var hot := _hot_index()
	var cs := 20.0 * u
	var lw: float = L.lw
	for i in _route.size():
		var cy := body_top + 30 * u + (i + 0.5) * ROW_H * u
		var cc := Vector2(x0 + 16 * u, cy)
		if i > 0:
			_dash(c, cc + Vector2(0, -ROW_H * u + 16 * u), cc + Vector2(0, -16 * u), Color(SUB, 0.6 * a), u, 4.0, 7.0)
		if i == hot:
			c.draw_style_box(map._box(Color(1.0, 0.92, 0.6, a), Color(0.85, 0.7, 0.25, a), 17 * u, 2.0, false), Rect2(Vector2(x0 - 2 * u, cy - 17 * u), Vector2(lw - 4 * u, 34 * u)))
		_num(c, cc, 13.0 * u, i + 1, _route[i].col, a)
		HubUI.text(c, Vector2(x0 + 38 * u, cy + cs * 0.36), String(_route[i].title), cs, Color(INK, a))
	# 中間一條直的虛線分開兩欄
	var mx := x0 + lw + COL_GAP * u * 0.5
	_dash(c, Vector2(mx, body_top + 4 * u), Vector2(mx, body_top + float(L.body) - 4 * u), Color(PAPER_EDGE, a), u, 8.0, 14.0)
	# ---- 右欄：也可以照區域分開玩，兩區玩法不一樣
	var rx := x0 + lw + COL_GAP * u
	var rw: float = L.rw
	HubUI.text(c, Vector2(rx, y + 18 * u), "也可以照區域分開玩（兩區玩法不同）", HubUI.fit("也可以照區域分開玩（兩區玩法不同）", 18.0 * u, rw), Color(SUB, a))
	y += 30 * u
	for rr in L.regs:
		var rg: Dictionary = rr.rg
		var info: Dictionary = map.REGION_INFO.get(String(rg.key), {})
		var capc: Color = info.get("cap", INK)
		var name := String(rg.name)
		var nw := HubUI.text_w(name, 18.0 * u) + 24 * u
		var pill := Rect2(Vector2(rx, y + 3 * u), Vector2(nw, 29 * u))
		c.draw_style_box(map._box(Color(capc, a), Color(capc.darkened(0.35), a), 14 * u, 2.0, false), pill)
		HubUI.text(c, Vector2(pill.position.x + 12 * u, pill.get_center().y + 18.0 * u * 0.36), name, 18.0 * u, Color(1, 1, 1, a))
		var names := String(rr.names)
		HubUI.text(c, Vector2(pill.end.x + 8 * u, pill.get_center().y + 17.0 * u * 0.36), names, HubUI.fit(names, 17.0 * u, rw - nw - 8 * u), Color(INK, a))
		y += 38 * u
		for line in rr.lines:
			HubUI.text(c, Vector2(rx + 4 * u, y + 17 * u), String(line), BODY * u, Color(INK, a))
			y += LINE * u
		y += 10 * u
	# ---- 按鈕：綠色「出發去 xx」（家豪飛過去，再按 Enter 登島）＋右邊小字提示 H
	y = body_top + float(L.body) + 12 * u
	var nxt: int = map._next_isle()
	var label := "知道了"
	if nxt >= 0 and nxt != map.selected:
		label = "出發去%s" % String(map.entries[nxt].ch.get("title", ""))
	var ks := 17.0 * u
	var ts := 22.0 * u
	var cap := UIStyle.keycap_size("Enter", ks)
	var bw := cap.x + 10 * u + HubUI.text_w(label, ts) + 40 * u
	var pulse := 1.0 + 0.03 * sin(_t * 4.0)
	var bsz := Vector2(bw, 50 * u) * pulse
	_btn_rect = Rect2(Vector2(x0, y) - (bsz - Vector2(bw, 50 * u)) * 0.5, bsz)
	c.draw_style_box(map._box(Color(UIStyle.GO, a), Color(UIStyle.GO_EDGE, a), 25 * u, 3.0), _btn_rect)
	var bx := _btn_rect.position.x + 20 * u
	var bcy := _btn_rect.get_center().y
	UIStyle.draw_keycap(c, Vector2(bx, bcy - cap.y * 0.5), "Enter", ks)
	HubUI.text(c, Vector2(bx + cap.x + 10 * u, bcy + ts * 0.36), label, ts, Color(1, 1, 1, a))
	var hs := 17.0 * u
	var hcap := UIStyle.keycap_size("H", hs)
	var hl := "世界地圖上隨時再看"
	var hx := pos.x + w - pad - HubUI.text_w(hl, hs) - hcap.x - 6 * u
	UIStyle.draw_keycap(c, Vector2(hx, bcy - hcap.y * 0.5), "H", hs)
	HubUI.text(c, Vector2(hx + hcap.x + 6 * u, bcy + hs * 0.36), hl, hs, Color(SUB, a))

## 號碼輪到哪一個亮（全部跳出來之前是 -1）
func _hot_index() -> int:
	var n := _route.size()
	var t0 := POP_DELAY + POP_GAP * n + 0.2
	if n == 0 or _card_t < t0:
		return -1
	return int((_card_t - t0) / CYCLE) % n

## 地圖上每座島牌左上角的號碼：依序跳出來，接著輪流亮
func _paint_badges(c: Control, u: float) -> void:
	var hot := _hot_index()
	var rects: Array = map._tag_rects
	for i in _route.size():
		var e := int(_route[i].e)
		var t := _card_t - POP_DELAY - POP_GAP * i
		if t <= 0.0:
			continue
		var at := Vector2.ZERO
		if e < rects.size() and (rects[e] as Rect2).size != Vector2.ZERO:
			var r: Rect2 = rects[e]
			at = r.position + Vector2(2, 4) * u
		else:
			var wc: Vector3 = map.worlds[e].center
			if map._cam.is_position_behind(wc):
				continue
			at = map._cam.unproject_position(wc)
		# 跳出來：先放大超過一點再縮回來
		var pk := clampf(t / 0.35, 0.0, 1.0)
		var s := sin(pk * PI * 0.5) * (1.0 + 0.35 * sin(pk * PI))
		var big := 1.0
		if i == hot:
			var hk := fmod(_card_t, CYCLE) / CYCLE
			big = 1.0 + 0.28 * sin(minf(hk * 2.0, 1.0) * PI)
			c.draw_arc(at, (30.0 + 22.0 * hk) * u, 0, TAU, 40, Color(1.0, 0.9, 0.4, 0.9 * (1.0 - hk)), 4.0 * u, true)
		_num(c, at, 21.0 * u * s * big, i + 1, _route[i].col, 1.0)

## 一顆號碼圓圈：白邊＋島的顏色＋白色數字
func _num(c: Control, ctr: Vector2, r: float, n: int, col: Color, a: float) -> void:
	if r <= 0.5:
		return
	c.draw_circle(ctr + Vector2(0, r * 0.12), r * 1.18, Color(0, 0, 0, 0.25 * a))
	c.draw_circle(ctr, r * 1.16, Color(1, 1, 1, a))
	c.draw_circle(ctr, r, Color(col.darkened(0.12), a))
	var fs := r * 1.35
	if fs < 4.0:
		return
	var t := str(n)
	var tw := HubUI.text_w(t, fs)
	var p := Vector2(ctr.x - tw * 0.5, ctr.y + fs * 0.36)
	c.draw_string_outline(HubUI.font(), p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs), maxi(3, int(fs * 0.22)), Color(INK, 0.8 * a))
	c.draw_string(HubUI.font(), p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs), Color(1, 1, 1, a))

## 自動換行，標點符號不放在行首（放不下就跟著上一行稍微超出一點）
const NO_HEAD := "，。、；：！？）」』"
func _wrap(t: String, size: float, w: float) -> PackedStringArray:
	var lines := PackedStringArray()
	var cur := ""
	for i in t.length():
		var ch := t.substr(i, 1)
		if cur != "" and HubUI.text_w(cur + ch, size) > w and not NO_HEAD.contains(ch):
			lines.append(cur)
			cur = ch
		else:
			cur += ch
	if cur != "":
		lines.append(cur)
	return lines

func _dash(c: Control, a: Vector2, b: Vector2, col: Color, u: float, on := 8.0, step := 14.0) -> void:
	var total := a.distance_to(b)
	if total <= 0.0:
		return
	var d := (b - a).normalized()
	var x := 0.0
	while x < total:
		c.draw_line(a + d * x, a + d * minf(x + on * u, total), col, 2.0 * u)
		x += step * u

# ================================================================== 截圖（-- --guideshots=<資料夾>）

func shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	Journal.reset_memory()               # 當成沒看過（persist 已經關掉，不碰玩家存檔）
	await get_tree().create_timer(1.0).timeout
	arrive()
	await get_tree().create_timer(1.2).timeout
	await _shot(dir.path_join("1_hint.png"))

	map.set_map(true)
	await get_tree().create_timer(map.ZOOM_TIME + 0.2).timeout
	await get_tree().create_timer(0.5).timeout
	await _shot(dir.path_join("2_card_pop.png"))
	await get_tree().create_timer(2.2).timeout
	await _shot(dir.path_join("3_card.png"))
	await get_tree().create_timer(CYCLE * 2).timeout
	await _shot(dir.path_join("4_card_cycle.png"))
	print("GUIDE state=%s seen=%s" % [state, seen()])
	close()
	await get_tree().create_timer(1.6).timeout
	await _shot(dir.path_join("5_after.png"))
	print("GUIDE after state=%s seen=%s selected=%s" % [state, seen(), String(map.entries[map.selected].ch.get("id", "hub"))])
	# 再按 H 叫出來
	var ev := InputEventKey.new()
	ev.keycode = KEY_H
	ev.pressed = true
	print("GUIDE H eaten=%s state=%s" % [input(ev), state])
	await get_tree().create_timer(1.5).timeout
	await _shot(dir.path_join("6_reopen.png"))
	get_tree().quit()

## 視窗在背景被蓋住時 macOS 不畫畫面（等 frame_post_draw 會卡住），所以自己叫它畫一格再存
func _shot(path: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw(false)
	get_viewport().get_texture().get_image().save_png(path)
