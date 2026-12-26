extends "res://levels/forest/do_guide.gd"
## 人類要塞：卡關的時候才出現的提示。紙條、圈圈、箭頭的畫法沿用五個大關共用的 do_guide.gd。
## 開場的「帶著做」只教一次（fort_battle.gd 的 _start_guide），這裡不重教，只在下面兩種時候出現：
##   準備時：輸過，或是放著很久什麼都沒做
##   開打後：家豪自己走不下去，要靠玩家幫忙
## 提示分三階，一次只多給一點：
##   1 線索：只說看到什麼　2 記號：在那個地方標「？」　3 答案：圈起來，說按什麼、為什麼
## 按 X 自己要下一階；看了一陣子還沒做到，1 會變 2；輸過、或不做就走不下去的，2 才會自己變 3。
## 每多輸一次，一開始就多給一階。

const MARK_AFTER := 9.0          # 線索看多久 → 標「？」
const TELL_AFTER := 10.0         # 「？」看多久 → 講答案
const IDLE_PREP := 25.0          # 沒輸過、準備時放著不動多久才給線索
const AGAIN_PREP := 8.0          # 做過的事：輸了重來，過這麼久還沒放才提醒
const HINT_SLOW := 0.3           # 開打後趕時間的提示：時間剩幾成
const HINT_SLOW_MORE := 0.15     # 輸過兩次以上：再慢一點，讓手比較慢的人來得及
const HINT_SLOW_MAX := 14.0      # 一件事最多放慢幾秒（真實時間）
const OK_SEE := 1.8              # 做到之後那句話停多久
const THINK_EVERY := 0.15        # 多久重想一次下一步（每一格都想，弱筆電會變慢）

static var lost := {}            # 小關 → 這次開遊戲輸了幾次（過關就歸零）
static var solved := {}          # "小關/名字" → 做到過

var stage := 0
var now := {}                    # 現在提示的這一件事
var _id := ""
var _think_t := 0.0
var _quiet := 0.0                # 這件事等了多久
var _prog := {}                  # 每一件事：[第幾階, 這一階看了多久, 已經放慢幾秒]
var _see := 0.0
var _was_lost := false
var _was_phase := -1
var _tell: Control
var _viewed := ""                # 這件事已經幫他轉過鏡頭了

func setup(battle: Node, st: int) -> void:
	stage = st
	begin(battle, [{}])
	_dots.visible = false
	var side := _skip.get_parent()
	_skip.queue_free()
	_skip = UIStyle.key_hint("X", "再提示一點", 17)
	side.add_child(_skip)
	_tell = UIStyle.key_hint("X", "直接告訴我", 17)
	side.add_child(_tell)

func losses() -> int:
	return int(lost.get(stage, 0))

func level() -> int:
	return int(_prog[_id][0]) if _prog.has(_id) and _strip.visible and _see <= 0.0 else 0

func _known(id: String) -> bool:
	return solved.has("%d/%s" % [stage, id])

func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode == KEY_X and level() in [1, 2] and not get_tree().paused \
			and not (k.meta_pressed or k.ctrl_pressed or k.alt_pressed):
		ask()
		get_viewport().set_input_as_handled()

func ask() -> void:
	if level() in [1, 2]:
		_prog[_id][0] += 1
		_prog[_id][1] = 0.0

## 答案的圈圈一樣有吸力：準心在圈圈裡，東西就放在正中間
func snap(p: Vector3) -> Vector3:
	if level() != 3 or not now.has("item") or int(bt.selected) != _item_no(String(now.item)):
		return p
	return now.at if _flat(p, now.at) <= float(now.r) else p

func _process(_dt: float) -> void:
	var ms := Time.get_ticks_msec()
	var dt := minf((ms - _last_ms) / 1000.0, 0.1)
	_last_ms = ms
	tick(dt)

func _hide() -> void:
	if _strip.visible or _slowing:
		_strip.visible = false
		_board.visible = false
		_set_tip_room(false)
	_target = null
	_end_slow()

## dt 是真實時間（放慢的時候照樣走）
func tick(dt: float) -> void:
	if not _on:
		return
	_clock += dt
	if bt.defeat_shown and not _was_lost:
		lost[stage] = losses() + 1
	_was_lost = bt.defeat_shown
	if int(bt.phase) == 2 and String(bt.outcome) == "win":
		lost.erase(stage)
	if int(bt.phase) != _was_phase:
		_was_phase = int(bt.phase)
		_think_t = 0.0
		_quiet = 0.0
		_see = 0.0
		if _was_phase == 0:
			_prog.clear()                    # 新的一局：從「輸了幾次」決定的那一階開始
			_id = ""
			_viewed = ""
			now = {}
	if _hidden() or bt.tut_on() or (bt._tut != null and bt._tut.is_open()):
		_hide()
		return
	if _see > 0.0:
		_see -= dt
		_place_strip()
		return
	_think_t -= dt
	if _think_t <= 0.0:
		_think_t = THINK_EVERY
		var m := think()
		if String(m.get("id", "")) != _id:
			var old := now
			var lv := level()
			now = m
			_id = String(m.get("id", ""))
			_quiet = 0.0
			if not old.is_empty() and old.has("done") and bool(old.done.call()):
				solved["%d/%s" % [stage, old.id]] = true
				if lv > 0 and not (old.get("slow", false) and _running()):   # 趕時間的時候不停下來稱讚，直接講下一步
					# 照著提示做到了：說一句，讓他知道是這件事有用
					_end_slow()
					_target = null
					_phase_now = ""
					_see = OK_SEE
					_buttons(0)
					_show("ok", String(old.ok), "你自己想到的！" if lv == 1 else "", "ok" + String(old.id))
					_place_strip()
					return
		else:
			now = m
	if now.is_empty():
		_hide()
		return
	_quiet += dt
	if _quiet < _wait():
		_hide()
		return
	steps[0] = now
	if not _prog.has(_id):
		_prog[_id] = [3 if now.get("op", false) else clampi(losses(), 1, 3), 0.0, 0.0]
	var pr: Array = _prog[_id]
	pr[1] += dt
	if (pr[0] == 1 and pr[1] > MARK_AFTER) or (pr[0] == 2 and pr[1] > TELL_AFTER and (losses() > 0 or now.get("must", false))):
		pr[0] += 1
		pr[1] = 0.0
	if now.get("slow", false) and _running() and pr[2] < HINT_SLOW_MAX:
		pr[2] += dt
		_slowing = bt.begin_slow_motion(HINT_SLOW_MORE if losses() >= 2 else HINT_SLOW, self)
	else:
		_end_slow()
	_draw_level(int(pr[0]), dt)
	_place_strip()
	_board.queue_redraw()

func _wait() -> float:
	if _running():
		return float(now.get("wait", 0.0))
	if losses() == 0:
		return IDLE_PREP
	return AGAIN_PREP if _known(_id) and losses() < 2 else 1.0

func _buttons(lv: int) -> void:
	_skip.visible = lv == 1
	_tell.visible = lv == 2

func _draw_level(lv: int, dt: float) -> void:
	_buttons(0 if now.get("op", false) else lv)
	_target = now.at if lv >= 2 else null
	if lv >= 2 and now.has("view") and _viewed != _id:      # 台頂從家豪後面看不到：鏡頭先飛高一次，之後隨玩家
		_viewed = _id
		_flown = false
		_move_view(now)
	if lv < 3:
		_phase_now = "clue" if lv == 1 else "mark"
		var sub := "" if lv == 1 else "看看「？」那裡"
		_show("clue", String(now.clue), sub, "clue%s%d" % [_id, lv])
		return
	var why := String(now.why)
	if now.has("key"):
		_phase_now = "key"
		_show(String(now.key), String(now.say), why, "key" + _id)
		return
	var k := _item_no(String(now.item))
	if int(bt.selected) != k:
		_phase_now = "pick"
		_show(str(k + 1), "換成%s" % _item_name(String(now.item)), why, "pick" + _id)
	elif _in_ring(now):
		_phase_now = "drop"
		_show("lmb", "放下去！", why, "drop" + _id)
	elif _blocked(now, dt):
		_phase_now = "fly"
		_show("Space", "按住，飛高一點", "圈圈被擋住了，飛高才看得到", "fly" + _id)
	else:
		_phase_now = "aim"
		var off := _off_screen(_target)
		_show("mouse", "跟著箭頭轉過去" if off else "移動滑鼠，對準圈圈", why, "aim%s%s" % [_id, off])

## 句子長的時候不要蓋到右下角的「開始」：放不下就往上站
func _place_strip() -> void:
	super()
	var btn := bt._start_btn as Control
	if _strip.visible and btn != null and btn.is_visible_in_tree():
		var rc := btn.get_global_rect().grow(14.0)
		if rc.intersects(Rect2(_strip.position, _strip.size)):
			_strip.position.y = rc.position.y - _strip.size.y

func _show(glyph: String, text: String, why: String, key: String) -> void:
	if glyph != "clue":
		super(glyph, text, why, key)
		return
	var same := key == _shown
	super("ok", text, why, key)
	if not same and _row.get_child_count() > 0:
		(_row.get_child(_row.get_child_count() - 1) as Label).label_settings = UIStyle.ls(26, UIStyle.INK)
		_strip.reset_size()

func _draw_board() -> void:
	if _phase_now != "mark":
		super()
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null or _target == null:
		return
	if _off_screen(_target):
		_draw_edge(cam)
		return
	var c := cam.unproject_position(_target) - Vector2(0, 46.0 + 8.0 * sin(_clock * 5.0))
	_board.draw_circle(c, 34.0, INK)
	_board.draw_circle(c, 29.0, GOLD)
	var font: Font = _why.label_settings.font if _why.label_settings.font else ThemeDB.fallback_font
	_board.draw_string(font, c + Vector2(-29.0, 14.0), "？", HORIZONTAL_ALIGNMENT_CENTER, 58.0, 40, INK)

# ------------------------------------------------------------------ 每一關：現在最值得做的一件事

func _g(x: float, z: float) -> Vector3:
	return bt._ground(Vector3(x, 0, z))

func _feed_near(p: Vector3, r: float) -> bool:
	return bt.feeds.any(func(f): return _flat(f.pos, p) < r)

func think() -> Dictionary:
	match stage:
		0: return _think_sneak()
		1: return _think_cannon()
		2: return _think_towers()
		3: return _think_boss()
	return {}

func _think_sneak() -> Dictionary:
	var spot := _g(-12.0, 3.2)
	if _running() or _feed_near(spot, 2.0):
		return {}
	return {"id": "sneak", "item": "feed", "at": spot, "r": 1.3, "clue": "守衛一直盯著前面，旁邊好像都沒在看……",
		"why": "家豪會跑去吃，剛好繞到守衛背後", "ok": "這樣就不會被看到了！", "done": func(): return _feed_near(spot, 2.0)}

func _think_cannon() -> Dictionary:
	var bait: Vector3 = bt.world.cannon_bait_spot()
	if _running():
		if bt.bird.state != "cannon" or losses() == 0:
			return {}
		var to = bt._guide_shot()
		return {} if to == null else {"id": "shoot", "key": "lmb", "op": true, "slow": true, "at": to, "r": 1.6, "clue": "",
			"say": "瞄準守衛，發射！", "why": "準心指哪裡，就射到哪裡", "ok": "砰！", "done": func(): return bt.bird.state == "launch"}
	if _feed_near(bait, 1.5):
		return {}
	return {"id": "cannon", "item": "feed", "at": bait, "r": 1.0, "clue": "用走的會被兩個守衛輪流踢，要是能從天上過去……",
		"why": "撒在砲口前，家豪會鑽進大砲裡", "ok": "家豪會自己鑽進大砲！", "done": func(): return _feed_near(bait, 1.5)}

func _think_towers() -> Dictionary:
	var best := -1
	var bd := INF
	var left := 0
	for k in bt.towers.size():
		var t: Dictionary = bt.towers[k]
		if t.ladder == null or t.state != "stand" or t.side != "enemy":
			continue
		var p := _g(t.ladder.x, t.ladder.y)
		if _feed_near(p, bt.LADDER_LURE):
			if _running():
				return {}                    # 已經有飼料在帶他過去了
			continue
		left += 1
		var d := _flat(p, bt.bird.pos)
		if d < bd:
			bd = d
			best = k
	if best < 0 or (_running() and (bt.bird.state in ["cannon", "launch", "climb", "fly"] or not bt.feeds.is_empty())):
		return {}
	var lad: Vector2 = bt.towers[best].ladder
	var foot := _g(lad.x, lad.y)
	var k0 := best
	return {"id": "tower%d" % best, "item": "feed", "at": foot, "r": 1.0, "must": true, "wait": 5.0,
		"clue": "還有炮塔在開砲，可是家豪自己不會去爬……" if _running() else "每座炮塔旁邊都靠著一支梯子……",
		"why": "撒在梯子腳下，家豪會爬上去搶下炮塔", "ok": "這座會去爬了，還有 %d 座！" % (left - 1) if left > 1 else "三座都安排好了！",
		"done": func(): return _feed_near(foot, bt.LADDER_LURE) or bt.towers[k0].side != "enemy" or bt.towers[k0].state != "stand"}

var _peel_at := Vector3.ZERO     # 香蕉皮的圈圈：算一次就固定住，不要跟著人跑
var _peel_boss := Vector3.ZERO
func _think_boss() -> Dictionary:
	if not _running():
		return {}
	var w = bt.world
	var boss = bt.boss
	var b = bt.bird
	if boss == null or not boss.alive() or not w.in_east(b.pos.x, b.pos.z):
		return {}
	if b.state == "cannon":
		return {"id": "shoot", "key": "lmb", "op": true, "slow": true, "at": boss.pos, "r": 1.6, "clue": "",
			"say": "對準高台上的指揮官，發射！", "why": "靠近一點就會自動鎖定", "ok": "砰！", "done": func(): return b.state == "launch"}
	var rage: bool = int(bt._boss_phase) == 2
	var lad: Array = w.platform_ladder()
	if rage and bt.peels.is_empty() and boss.state != "slip" and bt.charges_left(bt.skill_index("banana")) != 0:
		# 家豪在台上的時候不要放：他自己會先踩到。等他下來了，放在指揮官和梯子頂中間，再引他爬上去
		if bt._bird_on_plateau() and b.state != "fly":
			return {}
		if _id != "peel" or _flat(_peel_boss, boss.pos) > 0.8:
			_peel_boss = boss.pos
			var d := Vector3(lad[1].x, 0, lad[1].y) - (boss.pos as Vector3)
			d.y = 0.0
			_peel_at = _g(boss.pos.x + d.normalized().x * 1.6, boss.pos.z + d.normalized().z * 1.6)
		var spot := _peel_at
		return {"id": "peel", "item": "banana", "at": spot, "r": 1.1, "slow": true, "must": true, "view": "all",
			"clue": "他氣到用衝的，看起來煞不住腳……", "why": "他衝過來踩到就會滑倒", "ok": "等他衝過來！",
			"done": func(): return not bt.peels.is_empty()}
	# 發怒之後援兵馬上就到：家豪還在空中就先提示，落地才來得及
	if (bt._bird_on_plateau() and b.state != "fly") or b.state in ["pclimb", "launch", "climb"] or (b.state == "fly" and not rage):
		return {}
	var foot := _g(lad[0].x, lad[0].y)
	var bait: Vector3 = w.cannon_bait_spot_of(1)
	if _feed_near(foot, bt.LADDER_LURE) or _feed_near(bait, bt.CANNON_LURE):
		return {}
	if rage:
		return {"id": "ladder", "item": "feed", "at": foot, "r": 1.0, "slow": true, "must": true,
			"clue": "他只會往家豪的方向衝，得再上去引他一次……", "why": "撒在梯子腳下，家豪會爬上高台", "ok": "家豪爬上去了！",
			"done": func(): return _feed_near(foot, bt.LADDER_LURE) or b.state == "pclimb"}
	return {"id": "up", "item": "feed", "at": bait, "r": 1.0, "must": true, "wait": 3.0 if losses() < 2 else 0.0, "slow": losses() >= 2,   # 拖太久，西邊的守衛會追過來
		"clue": "指揮官站得好高，家豪用走的上不去……", "why": "撒在砲口前，家豪會鑽進大砲，再把他射上高台", "ok": "家豪有辦法上去了！",
		"done": func(): return _feed_near(bait, bt.CANNON_LURE) or _feed_near(foot, bt.LADDER_LURE) or b.state in ["cannon", "pclimb"]}
