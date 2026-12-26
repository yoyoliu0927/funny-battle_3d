extends "res://levels/forest/do_guide.gd"
## 霧山楓燃的帶路：看場上現在的樣子，告訴玩家「下一步點哪裡」。紙條、箭頭的畫法沿用五個大關共用的 do_guide.gd。
##
## 每一格問戰局一次 guide_move()，拿回現在最該做的一件事（空的＝不用做）：
##   {"id": 名字, "item": 道具 id, "p": 地上的位置, "at": 畫面上要圈起來的點, "r": 圈多大（公尺）, "what": 那個東西叫什麼,
##    "hit": Callable（準心現在指到了沒）, "why": 為什麼, "ok": 做到之後說什麼, "see": 做到之後停幾秒看結果,
##    "also": 鏡頭要一起拍進來的點, "calm": true＝不趕時間、不放慢, "must": true＝不做就卡住，一直提醒,
##    "need": 要帶幾次才算學會（預設 1）}
##   {"id":, "key": 按鍵, "say":, "why":}      準備時按某個鍵
## 做到的那一刻由戰局呼叫 did(id)。
##
## 沒做過的事＝教：鏡頭自己飛到看得到的角度、時間放慢，等玩家出手。
## 做過一次就不再教（輸了重來也一樣）；之後只有停住一陣子沒動作，才把圈圈和紙條叫出來。

const TEACH_SLOW := 0.12         # 教的時候時間剩幾成
const MOVE_SLOW := 0.5           # 玩家按著 WASD 自己飛的時候：不要慢到以為壞了
const TEACH_MAX := 25.0          # 一步最多放慢幾秒（真實時間）
const AGAIN_SLOW := 0.3          # 同一招第二次以後還在教的時候：放慢少一點
const HELP_AFTER := 2.5          # 做過的事：幾秒沒動作才提醒
const HELP_LOST := 1.0           # 已經輸過的話，早一點提醒
const THINK_EVERY := 0.1         # 下一步做什麼，多久重想一次（每一格都想，弱筆電會變慢）
const LOOK_AFTER := 6.0          # 做過的事：停這麼久，鏡頭才自己轉過去

var _move := {}
var _think_t := 0.0
var _think_phase := -1
static var learned := {}         # 這次開遊戲做過的事："小關/名字" → 做過幾次
static var skipped := {}         # 按 X 跳過的小關
static var lost := {}            # 這一小關輸過幾次

var stage := 0
var now := {}                    # 現在帶的這一步
var _id := ""
var _quiet_t := 0.0              # 多久沒有做出有用的事
var _see := 0.0                  # 正在看剛剛那一下的結果
var _was_lost := false
var _was_night := false

func setup(battle: Node, n: int, ids: int) -> void:
	stage = n
	var list: Array = []
	for k in ids:
		list.append({})
	begin(battle, list)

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
	return not now.is_empty() and _is_new(now)

func _is_new(m: Dictionary) -> bool:
	return not skipped.has(stage) and times(String(m.id)) < int(m.get("need", 1))

## 戰局：玩家做到了這件事
func did(id: String) -> void:
	_quiet_t = 0.0
	var mine := not now.is_empty() and String(now.id) == id and _strip.visible
	var fresh := not knows(id)
	learned["%d/%s" % [stage, id]] = times(id) + 1
	_end_slow()
	if mine:
		_see = float(now.get("see", 1.6)) if fresh else 0.7
		_check = _see
		_target = null
		_show("ok", String(now.get("ok", "做到了！")), "", "ok" + id)
	now = {}
	_id = ""

func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode == KEY_X and _strip.visible and _skip.visible and not get_tree().paused \
			and not (k.meta_pressed or k.ctrl_pressed or k.alt_pressed):
		skipped[stage] = true
		_hide()
		get_viewport().set_input_as_handled()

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
		_think_phase = int(bt.phase)
		_move = bt.guide_move()
	var m: Dictionary = _move
	if m.is_empty():
		now = {}
		_id = ""
		_hide()
		return
	if String(m.id) != _id:
		_id = String(m.id)
		_flown = false
		_slow_used = 0.0
		_step_t = 0.0
	elif m.has("p") and now.has("p") and bt.flat_dist(m.p, now.p) > 1.5:
		_flown = false                       # 同一招換了對象（農夫走到另一灘水）：鏡頭再看一次
	now = m
	_step_t += dt
	var fresh := _is_new(m)
	var wait := HELP_LOST if int(lost.get(stage, 0)) > 0 else HELP_AFTER
	if not fresh and not m.get("must", false) and (_quiet_t < wait or skipped.has(stage) or not _running()):
		_hide()
		return
	if _think_t == THINK_EVERY:
		_put_step(m)
	_skip.visible = fresh
	if m.has("key"):
		_target = null
		_phase_now = "start" if m.id == "start" else "key"
		_show(String(m.key), String(m.say), String(m.get("why", "")), "key" + _id)
	else:
		_target = m.at
		# 會了的事：停很久才搬鏡頭；玩家自己按 C 跟著家豪的時候不搶
		if not _flown and (fresh or m.get("must", false) or (_quiet_t > LOOK_AFTER and not hv.following)):
			_flown = bt.guide_look(m)
		_tick_slow(m, fresh, dt)
		_aim_step(m)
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

func _put_step(m: Dictionary) -> void:
	i = 0
	for n in range(steps.size()):
		if n < _count():
			i = mini(n + 1, steps.size() - 1)
	steps[i] = m

func _count() -> int:
	return learned.keys().filter(func(k): return String(k).begins_with("%d/" % stage)).size()

func _tick_slow(m: Dictionary, fresh: bool, dt: float) -> void:
	if not fresh or m.get("calm", false) or int(bt.phase) == 0 or _slow_used >= TEACH_MAX:
		_end_slow()
		return
	_slow_used += dt
	_slowing = bt.begin_slow_motion(MOVE_SLOW if bt.hero_view._wants_fly() else (AGAIN_SLOW if knows(String(m.id)) else TEACH_SLOW), self)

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
	if _target == null or now.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _off_screen(_target):
		if _phase_now != "fly":
			_draw_edge(cam)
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
