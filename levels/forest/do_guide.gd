extends CanvasLayer
## 「帶著做」的新手引導（五個大關共用）：不翻字卡，直接在場上標出位置，帶玩家真的放一次。
##   畫面下方一張小紙條只寫「現在要做什麼」，會跟著玩家的動作自己換：
##     拿起道具（道具欄那一格發亮）→ 移動滑鼠對準圈圈（虛線從準心連過去）→ 按左鍵放下 → 打勾，自動下一步
##   從頭到尾都不擋操作、不暫停、不用按鍵才能下一步。玩家隨時可以：
##     X＝整段跳過；直接按 Enter 開打（準備時的步驟就不教了）；照自己的想法亂放（放完次數就算了）
##
## 用法：steps 是一串 Dictionary
##   {"item": 道具 id, "at": 位置, "r": 圈圈半徑, "why": 為什麼}      帶玩家把道具放到圈圈裡
##        "hold": true        按住左鍵的道具（風）　"done": Callable  怎樣算做到（預設＝放進圈圈）
##   {"key": "Tab" 或 "lmb"／"rmb"／"rmb_hold", "say": 做什麼, "why":, "at": 可省略, "done": Callable}   按某個鍵
##   共同："view": "all"／"follow"   這一步開始時，鏡頭先飛到「看全場」／家豪後面
##   {"start": true, "say": "…"}                        指著「開始」，開打就過；放著不管幾秒後自己收掉
##   共同："run": true  開打後才教；"slow": true  教的時候放慢，等玩家出手
## at 可以是 Vector3 或 Callable；開打後的步驟回傳 null＝時機還沒到，先不出現。

signal finished(skipped)

const UIStyle := preload("res://scripts/ui/ui_style.gd")
const FeedItem := preload("res://scripts/items/feed_item.gd")
const BananaItem := preload("res://scripts/items/banana_item.gd")
const RockItem := preload("res://scripts/items/rock_item.gd")
const GOLD := Color(1.0, 0.76, 0.12)
const GREEN := Color(0.36, 0.82, 0.32)
const INK := Color(0.13, 0.10, 0.08)
const CHECK_T := 0.7             # 做到之後打勾停多久
const START_T := 7.0             # 「換你了」最多留幾秒
const SLOW := 0.35               # 開打後教時機：放慢成幾倍
const SLOW_MAX := 9.0            # 一步最多放慢幾秒（真實時間），玩家不理它就恢復正常
const MISS_T := 4.5

var bt: Node
var steps: Array = []
var i := -1
var _on := false
var _ran := false                # 這段引導期間開打過了：重來時不用再教準備的步驟
var _clock := 0.0                # 真實時間（放慢的時候照樣走）
var _last_ms := 0
var _step_t := 0.0
var _check := -1.0               # 打勾倒數；< 0＝沒有
var _miss := -1.0                # 放歪了而且沒次數了：提醒按 R
var _base := 0                   # 這一步開始時已經放了幾個
var _slow_used := 0.0
var _flown := false
var _slowing := false
var _shown := ""                 # 紙條上現在的內容（沒變就不重畫）
var _icons := {}
var _board: Control
var _strip: PanelContainer
var _row: HBoxContainer
var _why: Label
var _dots: Control
var _skip: Control
# 給 _board 畫的東西（每一格算好）
var _target = null               # 圈圈在哪（Vector3），null＝沒有
var _wall := false               # 圈圈被牆、山坡擋住，從這裡瞄不到
var _wall_t := 0.0
var _phase_now := ""             # pick／aim／drop／key／start

func active() -> bool:
	return _on

## 現在紙條上寫的字（冰雪島用來決定哪些名牌要掛）
func say_text() -> String:
	if not _on or i < 0 or i >= steps.size():
		return ""
	return String(steps[i].get("say", "")) + String(steps[i].get("why", ""))

func begin(battle: Node, list: Array) -> void:
	bt = battle
	steps = list
	layer = 6
	_build()
	_on = not steps.is_empty()
	_last_ms = Time.get_ticks_msec()
	if _on:
		_go(0)

func stop(skipped := false) -> void:
	if not _on:
		return
	_on = false
	_end_slow()
	_strip.visible = false
	_board.visible = false
	_set_tip_room(false)
	finished.emit(skipped)

func _exit_tree() -> void:
	_end_slow()

func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if _on and k and k.pressed and not k.echo and k.physical_keycode == KEY_X and not (k.meta_pressed or k.ctrl_pressed or k.alt_pressed) and not get_tree().paused:
		stop(true)
		get_viewport().set_input_as_handled()

# ------------------------------------------------------------------ 戰局的資料（要塞的寫法跟其他大關不一樣，都從這裡拿）

func _running() -> bool:
	return int(bt.phase) != 0

func _item_no(id: String) -> int:
	for k in bt.items.size():
		if String(bt.items[k].id) == id:
			return k
	return -1

func _item_name(id: String) -> String:
	var k := _item_no(id)
	return String(bt.items[k].name) if k >= 0 else id

func _left(id: String) -> int:
	var k := _item_no(id)
	if k < 0:
		return 0
	return int(bt.charges_left(k)) if bt.has_method("charges_left") else int(bt.charges[k])

func _used(id: String) -> Array:
	return bt.casts.filter(func(c): return String(c.id) == id)

func _icon(id: String) -> Texture2D:
	if _icons.has(id):
		return _icons[id]
	var it = null
	var k := _item_no(id)
	if k >= 0 and bt.items[k] is Object:
		it = bt.items[k]
	elif id == "feed":
		it = FeedItem.new()
	elif id == "banana":
		it = BananaItem.new()
	elif id == "rock":
		it = RockItem.new()
	var tex: Texture2D = null
	if it != null:
		tex = it.icon_tex if it.icon_tex != null else it.icon
	_icons[id] = tex
	return tex

func _at(s: Dictionary):
	var a = s.get("at")
	if a is Callable:
		return a.call()
	return a

# ------------------------------------------------------------------ 一步一步

func _go(n: int) -> void:
	_end_slow()
	i = n
	_step_t = 0.0
	_check = -1.0
	_miss = -1.0
	_slow_used = 0.0
	_flown = false
	_wall = false
	_wall_t = 0.0
	_shown = ""
	if i >= steps.size():
		stop()
		return
	_base = _used(String(steps[i].item)).size() if steps[i].has("item") else 0

func _next() -> void:
	_go(i + 1)

## 開打了：準備時的步驟不用教了，跳到開打後的
func _skip_prep() -> void:
	var n := i
	while n < steps.size() and not steps[n].get("run", false):
		n += 1
	if n != i:
		_go(n)

func _first_run() -> int:
	for n in steps.size():
		if steps[n].get("run", false):
			return n
	return steps.size()

func _process(_dt: float) -> void:
	if not _on:
		return
	var now := Time.get_ticks_msec()
	var dt := minf((now - _last_ms) / 1000.0, 0.1)
	_last_ms = now
	_clock += dt
	if _hidden():
		_strip.visible = false
		_board.visible = false
		_set_tip_room(false)
		_end_slow()
		if int(bt.phase) == 2 and String(bt.get("outcome")) == "win":
			stop()
		return
	if _running() and not _ran:
		_ran = true
		_skip_prep()
	elif not _running() and _ran:          # 輸了重來：開打後的那幾步從頭等
		_ran = false
		_go(_first_run())
	if not _on:
		return
	var s: Dictionary = steps[i]
	_step_t += dt
	if _check >= 0.0:
		_check -= dt
		if _check < 0.0:
			_next()
			if not _on:
				return
			s = steps[i]
	# 準備時按了 R：放好的都收走了，從頭帶
	if not _running() and s.has("item") and _used(String(s.item)).size() < _base:
		_go(0)
		s = steps[0]
	_update(s, dt)
	if _on:
		_place_strip()
		_board.queue_redraw()

func _hidden() -> bool:
	if get_tree().paused or int(bt.phase) == 2 or bt.get("defeat_shown") == true or bt.get("_demo_playing") == true:
		return true
	if bt.has_method("guide_wait") and bt.guide_wait():       # 進場鏡頭、過場、介紹卡
		return true
	var hp = bt.get("help_popup")
	return hp != null and hp.has_method("is_open") and hp.is_open()

func _update(s: Dictionary, dt: float) -> void:
	_target = null
	_phase_now = ""
	if s.get("run", false) and not _running():       # 等玩家按開始
		_show("", "", "", "")
		return
	if _check >= 0.0:
		_strip.modulate.a = 1.0
		return
	if s.has("start"):
		_phase_now = "start"
		_show("Enter", String(s.say), String(s.get("why", "")), "start")
		if _step_t > START_T:
			_next()
		return
	if s.has("done") and _done(s):           # 先看做到了沒：做到的那一刻，目標常常也跟著不見了
		_ok()
		return
	# 開打後要跟著家豪看的步驟：一開打就先跟上，等時機到了鏡頭早就在位置上（不要那時候才飛）
	if s.get("run", false) and s.get("view", "") == "follow":
		_move_view(s)
	_target = _at(s)
	if s.has("at") and _target == null:
		if s.get("run", false) and _slow_used > 0.0 and s.get("once", false):
			_next()                              # 時機過去了
			return
		_end_slow()
		_show("", "", "", "")
		return
	if s.has("item") and not s.has("done") and _done(s):
		_ok()
		return
	if s.get("slow", false) and _running():
		_slow_used += dt
		if _slow_used < SLOW_MAX and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_begin_slow()
		else:
			_end_slow()
	_move_view(s)
	if s.has("key"):
		_phase_now = "key"
		_show(String(s.key), String(s.say), String(s.get("why", "")), "key%d" % i)
		return
	var id := String(s.item)
	var why := String(s.get("why", ""))
	if _miss >= 0.0:
		_miss -= dt
		if _left(id) == 0:
			_target = null
		_show("R", "沒放到圈圈裡，按 R 重放", "", "miss")
		if _miss < 0.0 and _left(id) == 0:
			_next()
		return
	if _used(id).size() > _base and not s.has("done"):
		if _left(id) == 0:
			if _running():
				_next()
			else:
				_miss = MISS_T
			return
		if not _running():                       # 還有得放：提醒一下，圈圈留著，再放一次也行
			_base = _used(id).size()
			_miss = MISS_T
			return
	var k := _item_no(id)
	if int(bt.selected) != k:
		_phase_now = "pick"
		_show(str(k + 1), "拿起%s" % _item_name(id), why, "pick%d" % i)
	elif _in_ring(s):
		_phase_now = "drop"
		var hold: bool = s.get("hold", false)
		_show("lmb_hold" if hold else "lmb", String(s.get("act", "按住不放" if hold else "放下去！")), why, "drop%d" % i)
	elif _blocked(s, dt):
		_phase_now = "fly"
		_show("Space", "按住，飛高一點", "圈圈被擋住了，飛高才看得到", "fly%d" % i)
	else:
		_phase_now = "aim"
		_show("mouse", "跟著箭頭轉過去" if _off_screen(_target) else "移動滑鼠，對準圈圈", why, "aim%d%s" % [i, _off_screen(_target)])

## 這一步要換個角度才看得到：鏡頭先飛過去一次（之後隨便玩家，按 WASD 一樣可以接手）
func _move_view(s: Dictionary) -> void:
	var hv = bt.get("hero_view")
	if _flown or hv == null or hv.busy or not s.has("view"):
		return
	_flown = true
	if s.view == "all":
		hv.look_all()
	elif not hv.following:
		hv.follow()

## 從鏡頭直直看向圈圈，會不會先打到牆或山坡（不用每一格都算）
func _blocked(s: Dictionary, dt: float) -> bool:
	if _off_screen(_target) or not bt.world.has_method("ray_ground"):
		_wall = false
		return false
	_wall_t -= dt
	if _wall_t > 0.0:
		return _wall
	_wall_t = 0.15
	var eye := get_viewport().get_camera_3d().global_position
	var hit = bt.world.ray_ground(eye, ((_target as Vector3) - eye).normalized(), 90.0)
	_wall = hit == null or _flat(hit, _target) > float(s.get("r", 1.2))
	return _wall

## 圈圈的吸力：準備時準心在圈圈裡，東西就放在正中間。
## 圈圈畫得比「真的有用的範圍」大（才好瞄），以前放在邊邊也算做到了，開打卻會輸
func snap(p: Vector3) -> Vector3:
	if not _on or _running() or _check >= 0.0 or i >= steps.size():
		return p
	var s: Dictionary = steps[i]
	if not s.has("item") or s.has("done") or s.get("run", false) or int(bt.selected) != _item_no(String(s.item)):
		return p
	var t = _at(s)
	return t if t != null and _flat(p, t) <= float(s.get("r", 1.2)) else p

func _in_ring(s: Dictionary) -> bool:
	return bt.aim_point != null and _flat(bt.aim_point, _target) <= float(s.get("r", 1.2))

func _done(s: Dictionary) -> bool:
	if s.has("done"):
		return bool(s.done.call())
	var list := _used(String(s.item))
	for k in range(_base, list.size()):
		# 開打後的圈圈會跟著人動、時機也只有一下子：放了就算
		if s.get("run", false) or _flat(list[k].pos, _target) <= float(s.get("r", 1.2)):
			return true
	return false

func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _ok() -> void:
	_end_slow()
	_target = null
	_check = CHECK_T
	_show("ok", "做到了！", "", "ok%d" % i)

func _begin_slow() -> void:
	if not _slowing and bt.has_method("begin_slow_motion"):
		_slowing = bt.begin_slow_motion(SLOW, self)

func _end_slow() -> void:
	if _slowing and is_instance_valid(bt):
		bt.end_slow_motion(self)
	_slowing = false

# ------------------------------------------------------------------ 小紙條

func _build() -> void:
	_board = Control.new()
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.draw.connect(_draw_board)
	_board.visible = false
	add_child(_board)
	_strip = PanelContainer.new()
	UIStyle.slip(_strip, Vector2(24, 12))
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.visible = false
	add_child(_strip)
	var all := HBoxContainer.new()
	all.add_theme_constant_override("separation", 26)
	all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_child(all)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	all.add_child(col)
	_row = HBoxContainer.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_row)
	_why = Label.new()
	_why.label_settings = UIStyle.ls(21, Color(UIStyle.INK, 0.82))
	col.add_child(_why)
	var side := VBoxContainer.new()
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_theme_constant_override("separation", 8)
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	all.add_child(side)
	_dots = Control.new()
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots.custom_minimum_size = Vector2(steps.size() * 18.0, 12.0)
	_dots.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_dots.draw.connect(func() -> void:
		for k in steps.size():
			var c := Vector2(9.0 + k * 18.0, 6.0)
			_dots.draw_circle(c, 5.0, GREEN if k < i or (k == i and _check >= 0.0) else (GOLD if k == i else Color(UIStyle.INK, 0.2))))
	side.add_child(_dots)
	_skip = UIStyle.key_hint("X", "跳過教學", 17)
	side.add_child(_skip)

## 換紙條上的字。key 一樣就不動（不會每一格重建）；空字串＝先收起來
func _show(glyph: String, text: String, why: String, key: String) -> void:
	_strip.visible = text != ""
	_board.visible = text != ""
	_set_tip_room(text != "")
	if text == "" or key == _shown:
		return
	_shown = key
	for c in _row.get_children():
		_row.remove_child(c)
		c.queue_free()
	match glyph:
		"lmb": _row.add_child(UIStyle.mouse_hint("left", text, 29))
		"lmb_hold": _row.add_child(UIStyle.mouse_hint("left", text, 29))
		"rmb", "rmb_hold": _row.add_child(UIStyle.mouse_hint("right", text, 29))
		"mouse": _row.add_child(UIStyle.mouse_hint("none", text, 29))
		"ok":
			var l := Label.new()
			l.text = text
			l.label_settings = UIStyle.ls(29, GREEN.darkened(0.35))
			_row.add_child(l)
		_: _row.add_child(UIStyle.key_hint(glyph, text, 29))
	_why.text = why
	_why.visible = why != ""
	_dots.queue_redraw()
	_strip.reset_size()

func _hotbar_rect() -> Rect2:
	var hb = bt.get("_hotbar")
	if hb == null or not (hb as Control).is_visible_in_tree():
		return Rect2()
	return Rect2((hb as Control).global_position, hb.bar_size())

func _place_strip() -> void:
	if not _strip.visible:
		return
	var vs := _board.get_viewport_rect().size
	var sz := _strip.size
	var x := (vs.x - sz.x) * 0.5
	var y := vs.y - 30.0 - sz.y
	# 道具欄在畫面中間的大關：放在它上面；在左邊的：同一排
	var hb := _hotbar_rect()
	if hb.size.x > 0.0 and hb.end.x > x - 20.0:
		y = hb.position.y - 26.0 - sz.y
	elif hb.size.x > 0.0:
		x = maxf(x, 590.0)                 # 道具欄和愛心在左下角：長的句子往右讓
	_strip.position = Vector2(x, y)

## 視角的小紙條（家豪要跑掉了！）也在畫面下方：引導在的時候讓它往上站
func _set_tip_room(on: bool) -> void:
	var hv = bt.get("hero_view")
	if hv != null and "tip_low" in hv:
		hv.tip_low = _board.get_viewport_rect().size.y - _strip.position.y + 16.0 if on else 150.0
		hv.quiet = on and _running()        # 開打後正在教時機：先不提醒「找不到家豪」，一次只講一件事

# ------------------------------------------------------------------ 場上的標記（全部畫在 2D 上，不會被樹和房子擋住）

func _off_screen(p) -> bool:
	var cam := get_viewport().get_camera_3d()
	if p == null or cam == null:
		return false
	if cam.is_position_behind(p):
		return true
	var vs := _board.get_viewport_rect().size
	return not Rect2(Vector2.ZERO, vs).grow(-40.0).has_point(cam.unproject_position(p))

func _pointer() -> Vector2:
	var v = bt.get("view")
	if v != null and v.get("overview") == true:
		return _board.get_local_mouse_position()
	return _board.get_viewport_rect().size * 0.5

func _draw_board() -> void:
	var beat := 0.5 + 0.5 * sin(_clock * 5.0)
	if _phase_now == "pick":
		_draw_slot(beat)
	elif _phase_now == "start":
		_draw_start(beat)
	if _target == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _off_screen(_target):
		_draw_edge(cam)
		return
	var s: Dictionary = steps[i]
	var hit := _phase_now == "drop"
	var col := GREEN if hit else GOLD
	var r := float(s.get("r", 1.2)) * (1.0 + 0.06 * beat)
	var pts := PackedVector2Array()
	for k in 41:
		var a := TAU * k / 40.0
		var p: Vector3 = _target + Vector3(cos(a) * r, 0.0, sin(a) * r)
		if bt.world.has_method("height_at") and s.has("item"):
			p.y = clampf(bt.world.height_at(p.x, p.z) + 0.05, _target.y - 0.7, _target.y + 0.7)
		if cam.is_position_behind(p):
			return
		pts.append(cam.unproject_position(p))
	var disc := pts.slice(0, 40)
	if not Geometry2D.triangulate_polygon(disc).is_empty():      # 幾乎從側面看、壓成一條線的時候填不了色：只畫框
		_board.draw_colored_polygon(disc, Color(col, 0.16 + 0.12 * beat))
	_board.draw_polyline(pts, INK, 11.0, true)
	_board.draw_polyline(pts, col, 6.0, true)
	var c := cam.unproject_position(_target)
	if _phase_now in ["aim", "key"]:
		_draw_link(_pointer(), c)
	_draw_pin(c, s, beat)

## 圈圈上方飄著要放的道具，底下一個往下指的箭頭
func _draw_pin(c: Vector2, s: Dictionary, beat: float) -> void:
	var tip := c - Vector2(0, 14.0 + 12.0 * beat)
	var tri := PackedVector2Array([tip, tip + Vector2(-17, -24), tip + Vector2(17, -24)])
	_board.draw_colored_polygon(tri, INK)
	_board.draw_colored_polygon(PackedVector2Array([tip - Vector2(0, 5), tip + Vector2(-10, -20), tip + Vector2(10, -20)]), GOLD)
	var tex: Texture2D = _icon(String(s.item)) if s.has("item") else null
	if tex == null:
		return
	var m := tip - Vector2(0, 58)
	_board.draw_circle(m, 38.0, INK)
	_board.draw_circle(m, 35.0, Color(1.0, 0.973, 0.906))
	_board.draw_circle(m, 31.0, Color(0.36, 0.27, 0.2))       # 跟道具欄一樣的咖啡色圓貼紙
	_board.draw_texture_rect(tex, Rect2(m - Vector2(25, 25), Vector2(50, 50)), false)

## 準心 → 圈圈：一串往前跑的點，最後一個箭頭
func _draw_link(a: Vector2, b: Vector2) -> void:
	var d := b - a
	var n := d.length()
	if n < 70.0:
		return
	d /= n
	var step := 26.0
	var x := 26.0 + fmod(_clock * 60.0, step)
	while x < n - 34.0:
		_board.draw_circle(a + d * x, 6.5, INK)
		_board.draw_circle(a + d * x, 4.5, GOLD)
		x += step

func _draw_edge(cam: Camera3D) -> void:
	var vs := _board.get_viewport_rect().size
	var mid := vs * 0.5
	var v := cam.global_transform.affine_inverse() * (_target as Vector3)
	var d := Vector2(v.x, -v.y)
	if v.z > 0.0:                                  # 在背後：只看左右
		d = Vector2(signf(v.x) if absf(v.x) > 0.01 else 1.0, 0.0)
	d = d.normalized()
	var half := mid - Vector2(110, 230)
	var t := minf(half.x / maxf(absf(d.x), 0.001), half.y / maxf(absf(d.y), 0.001))
	var p := mid + d * (t + 12.0 * sin(_clock * 6.0))
	var n := Vector2(-d.y, d.x)
	_board.draw_colored_polygon(PackedVector2Array([p + d * 40.0, p - d * 26.0 + n * 38.0, p - d * 26.0 - n * 38.0]), INK)
	_board.draw_colored_polygon(PackedVector2Array([p + d * 29.0, p - d * 19.0 + n * 26.0, p - d * 19.0 - n * 26.0]), GOLD)

func _draw_slot(beat: float) -> void:
	var hb := _hotbar_rect()
	if hb.size.x <= 0.0:
		return
	var k := _item_no(String(steps[i].item))
	var w := (hb.size.x - 4.0) / maxf(bt.items.size(), 1.0)
	_draw_frame(Rect2(hb.position + Vector2(2.0 + k * w, 2.0), Vector2(w, w)).grow(2.0 + 5.0 * beat))
	_arrow_down(hb.position + Vector2(2.0 + (k + 0.5) * w, -16.0 - 10.0 * beat))

func _draw_start(beat: float) -> void:
	for n in ["_start_box", "_start_btn"]:
		var b = bt.get(n)
		if b != null and (b as Control).is_visible_in_tree():
			var rc: Rect2 = (b as Control).get_global_rect()
			_draw_frame(rc.grow(4.0 + 6.0 * beat))
			_arrow_down(Vector2(rc.get_center().x, rc.position.y - 18.0 - 10.0 * beat))
			return

func _draw_frame(rc: Rect2) -> void:
	_board.draw_rect(rc, INK, false, 10.0)
	_board.draw_rect(rc, GOLD, false, 5.0)

func _arrow_down(tip: Vector2) -> void:
	_board.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-22, -30), tip + Vector2(22, -30)]), INK)
	_board.draw_colored_polygon(PackedVector2Array([tip - Vector2(0, 6), tip + Vector2(-14, -25), tip + Vector2(14, -25)]), GOLD)
