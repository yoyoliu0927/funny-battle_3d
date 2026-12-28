extends "res://levels/forest/do_guide.gd"
## 霧山楓燃的帶路：操作直接教，解法讓玩家自己發現。紙條、箭頭的畫法沿用五個大關共用的 do_guide.gd。
##
## 每 0.1 秒問戰局一次 guide_move()，拿回現在最值得做的一件事（空的＝沒有）：
##   {"id": 名字, "item": 道具 id, "p": 地上的位置, "at": 畫面上要圈起來的點, "r": 圈多大（公尺）, "what": 那個東西叫什麼,
##    "hit": Callable（準心現在指到了沒）, "clue": 線索（只說看到什麼，不說怎麼做）, "why": 答案的理由, "ok": 做到之後說什麼,
##    "see": 做到之後停幾秒看結果, "also": 鏡頭要一起拍進來的點, "calm": true＝不趕時間、不放慢, "must": true＝不做就卡住,
##    "again": 做過之後改說的提醒（沒寫就是「記得嗎？」＋發現了什麼）,
##    "op": true＝在教操作（第一次直接講清楚）, "soon": true＝時機只有一下子，會了也馬上提醒}
##   {"id":, "key": 按鍵, "say":, "why":}      準備時按某個鍵
## 做到的那一刻由戰局呼叫 did(id)。
##
## 提示分三階，一次只多給一點：
##   1 線索：家豪說一句他看到什麼，場上每個動得了的東西都閃一下（不說是哪一個）
##   2 記號：在那個東西上面標「？」（不說用哪個神蹟、會怎樣）
##   3 答案：圈起來，告訴他按什麼、為什麼
## 按 X 自己要下一階；卡久了 1 會自己變 2；答案要自己按 X 才有——除非輸過，或是不做就走不下去。
## 每輸一次，一開始就多給一階；一下子就過去的時機（soon）沒接到，下次也多給一階、放慢一點。做到了是「發現！」，收進紙條右邊的格子；發現過的不再教，停太久才提醒一句「記得嗎？」

const CLUE_SLOW := 0.16          # 想的時候時間剩幾成（線索、記號）
const TEACH_SLOW := 0.12         # 講答案的時候時間剩幾成
const MOVE_SLOW := 0.5           # 玩家按著 WASD 自己飛的時候：不要慢到以為壞了
const TEACH_MAX := 25.0          # 一步最多放慢幾秒（真實時間）
const HELP_AFTER := 3.0          # 發現過的事：幾秒沒動作才提醒
const HELP_LOST := 1.5           # 已經輸過的話，早一點提醒
const MARK_AFTER := 8.0          # 線索看了這麼久還沒做到 → 標「？」
const TELL_AFTER := 9.0          # 標了「？」這麼久還沒做到 → 講答案（只有輸過，或不做就走不下去的時候）
const FIND_SEE := 2.4            # 「發現！」停多久
const THINK_EVERY := 0.1         # 下一步做什麼，多久重想一次（每一格都想，弱筆電會變慢）

var _move := {}
var _think_t := 0.0
var _think_phase := -1
static var learned := {}         # 這次開遊戲做過的事："小關/名字" → 做過幾次
static var lost := {}            # 這一小關輸過幾次

var stage := 0
var now := {}                    # 現在帶的這一步
var _id := ""
var _quiet_t := 0.0              # 多久沒有做出有用的事
var _see := 0.0                  # 正在看剛剛那一下的結果
var _was_lost := false
var _was_night := false
var _prog := {}                  # 每一件事：[提示給到第幾階, 這一階看了多久, 已經放慢幾秒]
var finds: Array = []            # 這一關可以發現的事：[[名字, 發現了什麼], ...]
var _missed := {}                # 一下子就過去的時機：看著它過去、沒接到幾次（接到一次就減一）
var _tell: Control               # 「X 直接告訴我」（第 2 階）；_skip 是「X 再提示一點」（第 1 階）

func setup(battle: Node, n: int, list: Array) -> void:
	stage = n
	finds = list
	begin(battle, [{}])
	var side := _skip.get_parent()
	_skip.queue_free()
	_skip = UIStyle.key_hint("X", "再提示一點", 17)
	side.add_child(_skip)
	_tell = UIStyle.key_hint("X", "直接告訴我", 17)
	side.add_child(_tell)
	# 小點換成「發現」的格子
	for c in _dots.draw.get_connections():
		_dots.draw.disconnect(c.callable)
	_dots.custom_minimum_size = Vector2(finds.size() * 27.0, 26.0)
	_dots.draw.connect(_draw_finds)

func _draw_finds() -> void:
	var font: Font = _why.label_settings.font if _why.label_settings.font else ThemeDB.fallback_font
	for k in finds.size():
		var c := Vector2(13.5 + k * 27.0, 13.0)
		if knows(String(finds[k][0])):
			_dots.draw_circle(c, 11.0, GOLD)
			var star := PackedVector2Array()
			for j in 10:
				star.append(c + Vector2.UP.rotated(j * PI / 5.0) * (8.5 if j % 2 == 0 else 3.8))
			_dots.draw_colored_polygon(star, Color.WHITE)
		else:
			_dots.draw_circle(c, 11.0, Color(UIStyle.INK, 0.14))
			_dots.draw_string(font, c + Vector2(-11.0, 6.5), "？", HORIZONTAL_ALIGNMENT_CENTER, 22.0, 18, Color(UIStyle.INK, 0.6))

func found() -> int:
	return finds.filter(func(f): return knows(String(f[0]))).size()

func _fact(id: String) -> String:
	for f in finds:
		if f[0] == id:
			return String(f[1])
	return ""

func knows(id: String) -> bool:
	return times(id) > 0

func times(id: String) -> int:
	return int(learned.get("%d/%s" % [stage, id], 0))

## 紙條現在有沒有在畫面上；佔了畫面底下多高
func showing() -> bool:
	return _strip != null and _strip.visible

func room() -> float:
	return _board.get_viewport_rect().size.y - _strip.position.y - 20.0 if showing() else 0.0

func teaching() -> bool:
	return not now.is_empty() and not knows(String(now.id))

## 現在提示給到第幾階（0＝沒有在提示）
func level() -> int:
	return int(_prog[_id][0]) if _prog.has(_id) and showing() else 0

## 現在標著「？」或圈起來的，是不是這個東西
func points_at(p: Vector3) -> bool:
	return _target != null and level() >= 2 and now.has("p") and bt.flat_dist(now.p, p) < 1.0

func _losses() -> int:
	return int(lost.get(stage, 0))

func _first_level(m: Dictionary) -> int:
	if m.has("key") or (m.get("op", false) and not knows(String(m.id))):
		return 3
	var miss: int = _missed.get(String(m.id), 0)
	return clampi(1 + (0 if knows(String(m.id)) else _losses()) + miss, 1, 3)

## 剛才那個時機過去了，他沒接到
func _let_go() -> void:
	if _prog.has(_id) and now.get("soon", false) and _prog[_id][1] > 1.0:
		_missed[_id] = mini(int(_missed.get(_id, 0)) + 1, 2)
		_prog.erase(_id)

## 戰局：玩家做到了這件事
func did(id: String) -> void:
	_quiet_t = 0.0
	_missed[id] = maxi(int(_missed.get(id, 0)) - 1, 0)
	var mine := not now.is_empty() and String(now.id) == id and _strip.visible
	var fresh := not knows(id)
	learned["%d/%s" % [stage, id]] = times(id) + 1
	_end_slow()
	var fact := _fact(id)
	if fresh and fact != "":                 # 沒有提示的時候自己玩出來的也算
		var lv := int(_prog[id][0]) if _prog.has(id) else 1
		_see = FIND_SEE
		_check = _see
		_target = null
		_show("find", "發現！" + fact, "猜對了！" if lv == 2 else "", "find" + id)
		_more(0)
		_place_strip()
	elif mine:
		_see = float(now.get("see", 1.6)) if fresh else 0.7
		_check = _see
		_target = null
		_show("ok", String(now.get("ok", "做到了！")), "", "ok" + id)
		_more(0)
	_prog.erase(id)
	now = {}
	_id = ""

## X＝再給一階提示
func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode == KEY_X and _strip.visible and (_skip.visible or _tell.visible) and not get_tree().paused \
			and not (k.meta_pressed or k.ctrl_pressed or k.alt_pressed):
		ask()
		get_viewport().set_input_as_handled()

func ask() -> void:
	if _prog.has(_id) and int(_prog[_id][0]) < 3:
		_step_up()

func _step_up() -> void:
	_prog[_id][0] = int(_prog[_id][0]) + 1
	_prog[_id][1] = 0.0
	_flown = false

## 紙條右邊的「X …」：第 1 階再提示一點、第 2 階直接告訴我、其他收起來
func _more(lv: int) -> void:
	_skip.visible = lv == 1
	_tell.visible = lv == 2

func _process(_dt: float) -> void:
	var ms := Time.get_ticks_msec()
	var dt := minf((ms - _last_ms) / 1000.0, 0.1)
	_last_ms = ms
	tick(dt)

func _hide() -> void:
	_strip.visible = false
	_board.visible = false
	_target = null
	_set_tip_room(false)
	_end_slow()

## dt 是真實時間（放慢的時候照樣走）
func tick(dt: float) -> void:
	if not _on:
		return
	_clock += dt
	if bt.defeat_shown and not _was_lost:
		lost[stage] = int(lost.get(stage, 0)) + 1
	_was_lost = bt.defeat_shown
	if _stopped():
		_hide()
		return
	# 放慢的時候鏡頭照真實時間飛，不要跟著變慢
	var hv = bt.hero_view
	if hv.busy and Engine.time_scale < 1.0:
		hv._t += dt * (1.0 - Engine.time_scale)
	if bt.world.night:                       # 按住右鍵：場上已經標好機關的名字，紙條先讓開（時間照樣放慢）
		_was_night = true
		_strip.visible = false
		_board.visible = false
		return
	if _was_night:
		_was_night = false
		did("peek")
	_quiet_t += dt
	if _see > 0.0:
		_see -= dt
		if _see > 0.0:
			_place_strip()
			_dots.queue_redraw()
			return
		_check = -1.0
		_think_t = 0.0
	_think_t -= dt
	if _think_t <= 0.0 or int(bt.phase) != _think_phase:
		_think_t = THINK_EVERY
		if int(bt.phase) == 0 and _think_phase != 0:
			learned.erase("%d/peek" % stage)    # 每次進入準備階段，都先提示右鍵
		_think_phase = int(bt.phase)
		_move = bt.guide_move()
	var m: Dictionary = _move
	if m.is_empty():
		_let_go()
		now = {}
		_id = ""
		_hide()
		return
	var id := String(m.id)
	var known := knows(id)
	if id != _id:
		_let_go()
		_id = id
		_flown = false
		if not _prog.has(id):
			_prog[id] = [_first_level(m), 0.0, 0.0]
		_prog[id][0] = maxi(int(_prog[id][0]), _first_level(m))      # 又輸了一次：起點往上一階
	elif m.has("p") and now.has("p") and bt.flat_dist(m.p, now.p) > 1.5:
		_flown = false                       # 同一招換了對象（農夫走到另一灘水）：鏡頭再看一次
	now = m
	var wait := HELP_LOST if _losses() > 0 else HELP_AFTER
	if known and not m.get("must", false) and not m.get("soon", false) and (_quiet_t < wait or not _running()):
		_hide()
		return
	steps[0] = m
	var pr: Array = _prog[id]
	pr[1] += dt
	if not hv.busy and ((pr[0] == 1 and pr[1] > MARK_AFTER) \
			or (pr[0] == 2 and pr[1] > TELL_AFTER and (_losses() > 0 or m.get("must", false)))):
		_step_up()
	var lv: int = pr[0]
	_dots.visible = not m.has("key")
	_more(0 if m.has("key") else lv)
	if m.has("key"):
		_target = null
		_phase_now = "start" if id == "start" else "key"
		_show(String(m.key), String(m.say), String(m.get("why", "")), "key" + id)
	else:
		_tick_slow(m, lv, known, pr, dt)
		if lv == 1:
			_target = null
			_phase_now = "clue"
		else:
			_target = m.at
			if not _flown:
				_flown = bt.guide_look(m)
		if lv == 3:
			_aim_step(m)
		else:
			if lv == 2:
				_phase_now = "mark"
			var clue := String(m.get("clue", m.get("why", "")))
			if known and m.has("again"):
				clue = String(m.again)
			elif known and _fact(id) != "":
				clue = "記得嗎？" + _fact(id)
			var sub := "看看「？」那裡" if lv == 2 else ("時間變慢了，慢慢想" if _slowing and not known else ("不急，慢慢試" if m.get("calm", false) else ""))
			_show("clue", clue, sub, "clue%s%d%s%s" % [id, lv, sub, known])
	_place_strip()
	_board.queue_redraw()

## 過場、介紹字幕、說明卡、輸了的畫面：都不帶
func _stopped() -> bool:
	if get_tree().paused or bt.defeat_shown or bt.get("_demo_playing") == true or bt._leaving or bt._camera_borrowed():
		return true
	if bt._gift_playing() or not bt._gift_queue.is_empty():
		return true
	if int(bt.phase) == 2 and not bt._won():
		return true
	var hp = bt.get("help_popup")
	return hp != null and hp.has_method("is_open") and hp.is_open()

## 想的時候放慢一點，講答案、等他瞄準的時候放得更慢。發現過的事不放慢（連輸兩次才會）；一件事加起來最多 TEACH_MAX 秒
func _tick_slow(m: Dictionary, lv: int, known: bool, pr: Array, dt: float) -> void:
	# 連輸兩次、或是時機沒接到過：會的招也慢一點，讓手比較慢的人來得及
	var help: bool = known and showing() and (_losses() >= 2 or int(_missed.get(String(m.id), 0)) > 0)
	if (known and not help) or m.get("calm", false) or int(bt.phase) == 0 or pr[2] >= TEACH_MAX:
		_end_slow()
		return
	pr[2] += dt
	_slowing = bt.begin_slow_motion(MOVE_SLOW if (help and not m.get("soon", false)) or bt.hero_view._wants_fly() else (TEACH_SLOW if lv == 3 or m.get("soon", false) else CLUE_SLOW), self)

## 線索（家豪的頭像＋一句話）、發現（金色的字）；其他的照共用的畫
func _show(glyph: String, text: String, why: String, key: String) -> void:
	if glyph != "clue" and glyph != "find":
		super(glyph, text, why, key)
		return
	var same := key == _shown and _strip.visible
	super("ok", text, why, key)
	if same or _row.get_child_count() == 0:
		return
	var l := _row.get_child(_row.get_child_count() - 1) as Label
	if l == null:
		return
	l.label_settings = UIStyle.ls(29 if glyph == "find" else 26, Color(0.72, 0.42, 0.05) if glyph == "find" else UIStyle.INK)
	var face: Texture2D = (bt._bird_portrait if bt._bird_portrait else bt._dialog.portrait) if glyph == "clue" and bt._dialog else null
	if face and _row.get_child_count() == 1:
		var t := TextureRect.new()
		t.texture = face
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.custom_minimum_size = Vector2(44, 44)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_row.add_child(t)
		_row.move_child(t, 0)
	_strip.reset_size()

func _aim_step(m: Dictionary) -> void:
	var why := String(m.get("why", ""))
	var what := String(m.what)
	var k := _item_no(String(m.item))
	if int(bt.selected) != k:
		_phase_now = "pick"
		_show(str(k + 1), "換成「%s」" % _item_name(String(m.item)), why, "pick" + _id)
	elif bt.hero_view.busy:
		_phase_now = "fly"
		_show("mouse", "看這裡：%s" % what, why, "look" + _id)
	elif m.hit.call():
		_phase_now = "drop"
		_show("lmb", "按左鍵！", why, "drop" + _id)
	else:
		_phase_now = "aim"
		var off := _off_screen(_target)
		_show("mouse", "跟著箭頭轉過去" if off else "移動滑鼠，對準%s" % what, why, "aim%s%s" % [_id, off])

# ------------------------------------------------------------------ 畫面

## 左下角是道具、右鍵和愛心，右下角是開始按鈕：紙條放中間，放不下就往上站
func _place_strip() -> void:
	if not _strip.visible:
		return
	var vs := _board.get_viewport_rect().size
	var sz := _strip.size
	var left := 24.0
	var top := vs.y - 110.0
	for c in [bt._hotbar, bt._night_slot, bt._hero_card]:
		if c != null and (c as Control).is_visible_in_tree():
			left = maxf(left, (c as Control).get_global_rect().end.x + 24.0)
			top = minf(top, (c as Control).global_position.y)
	var right := vs.x - 24.0
	for n in ["_start_box", "_start_btn"]:
		var b = bt.get(n)
		if b != null and (b as Control).is_visible_in_tree():
			right = minf(right, (b as Control).get_global_rect().position.x - 34.0)
	if bt._summary_panel and bt._summary_panel.visible:      # 最後一關的過關卡在右邊：不要壓到「完成」
		right = minf(right, bt._summary_panel.get_global_rect().position.x - 24.0)
	var y := vs.y - 30.0 - sz.y
	var x := (vs.x - sz.x) * 0.5
	if right - left >= sz.x:
		x = clampf(x, left, right - sz.x)
	else:
		y = top - 30.0 - sz.y
		x = minf(x, right - sz.x)
	var dlg = bt._dialog               # 有人在說話、對話框還在下面：站到它上面
	if dlg != null and dlg.visible and dlg.modulate.a > 0.05:
		var box: Rect2 = dlg.get_global_rect()
		if box.position.y > vs.y * 0.5 and box.intersects(Rect2(Vector2(x, y), sz)):
			y = box.position.y - 14.0 - sz.y
	_strip.position = Vector2(x, y)

func _pointer() -> Vector2:
	return bt._aim_screen()

func _draw_board() -> void:
	var beat := 0.5 + 0.5 * sin(_clock * 5.0)
	if _phase_now == "pick":
		_draw_slot(beat)
	elif _phase_now == "start":
		_draw_start(beat)
	var cam := get_viewport().get_camera_3d()
	if cam == null or now.is_empty():
		return
	if _phase_now == "clue":
		_draw_glints(cam)
		return
	if _target == null:
		return
	if _off_screen(_target):
		if _phase_now != "fly":
			_draw_edge(cam)
		return
	if _phase_now == "mark":
		_draw_ask(cam.unproject_position(_target), beat)
		return
	# 圈畫在畫面上（不是貼在地上）：樹、火山、風車都是直立的，貼地的圈會被壓扁看不出來
	var c := cam.unproject_position(_target)
	var side: Vector3 = _target + cam.global_basis.x * float(now.get("r", 2.0))
	var rad := clampf(c.distance_to(cam.unproject_position(side)), 34.0, 150.0) * (1.0 + 0.06 * beat)
	var col := GREEN if _phase_now == "drop" else GOLD
	_board.draw_circle(c, rad, Color(col, 0.10 + 0.08 * beat))
	_board.draw_arc(c, rad, 0.0, TAU, 56, INK, 11.0, true)
	_board.draw_arc(c, rad, 0.0, TAU, 56, col, 6.0, true)
	if _phase_now == "aim":
		var from := _pointer()
		var d := c - from
		if d.length() > rad + 40.0:
			_draw_link(from, c - d.normalized() * rad)
	_draw_pin(Vector2(c.x, maxf(c.y - rad, 120.0)), now, beat)

## 第 1 階：每個動得了的東西輪流閃一下。全部都閃，不說是哪一個
func _draw_glints(cam: Camera3D) -> void:
	var list: Array = bt.guide_spots()
	for k in list.size():
		var p: Vector3 = list[k]
		if cam.is_position_behind(p):
			continue
		var w := fposmod(_clock * 0.55 - float(k) / maxf(list.size(), 1.0), 1.0)
		var a := sin(clampf(w / 0.45, 0.0, 1.0) * PI)
		if a <= 0.02:
			continue
		var c := cam.unproject_position(p)
		var big := 24.0 * a
		var pts := PackedVector2Array()
		for j in 8:
			pts.append(c + Vector2.UP.rotated(j * PI / 4.0) * (big if j % 2 == 0 else big * 0.24))
		_board.draw_circle(c, big * 0.7, Color(1.0, 0.93, 0.6, 0.22 * a))
		_board.draw_colored_polygon(pts, Color(1.0, 0.98, 0.85, 0.95))

## 第 2 階：在那個東西上面標一個「？」
func _draw_ask(c: Vector2, beat: float) -> void:
	var m := c - Vector2(0.0, 6.0 * beat)
	var font: Font = _why.label_settings.font if _why.label_settings.font else ThemeDB.fallback_font
	_board.draw_circle(m, 35.0, INK)
	_board.draw_circle(m, 31.0, Color(1.0, 0.973, 0.906))
	_board.draw_string(font, m + Vector2(-30.0, 15.0), "？", HORIZONTAL_ALIGNMENT_CENTER, 60.0, 42, Color(0.72, 0.42, 0.05))
