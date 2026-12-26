extends "res://scripts/battle/view_toggle.gd"
## 視角（五個大關共用）。操作永遠是同一套：滑鼠轉視角、準心瞄準、左鍵放道具。差別只在「幽靈站在哪裡」：
##   自由飛行　　：原本的樣子（WASD＋空白／Shift）
##   跟在家豪後面：按 C。幽靈黏在家豪背後，他走到哪跟到哪；滑鼠照樣可以繞著他看，放手一下會慢慢轉回他背後
##   看全場　　　：跟著的時候再按 C。飛到看得到所有人的地方，然後就是自由飛行
## 不管在哪一種，一按 WASD／空白／Shift 就從現在的位置接手自由飛，鏡頭不會跳。
## 家豪快跑出畫面（或已經看不到、太遠）時，畫面下方會跳一張小紙條提醒按 C；看得清楚就自己收掉。
##
## 做法：只搬「玩家的鏡頭」（幽靈的身體），滑鼠還是 player.gd 在處理，所以瞄準、靈敏度、鎖游標都跟原本一樣。

const UIStyle := preload("res://scripts/ui/ui_style.gd")
const LOST_RUN := 0.5            # 開打後：家豪快跑出畫面、看不到幾秒就提醒（他自己會跑，要早點講）
const LOST_PREPARE := 1.2        # 準備時：家豪和敵人一個都看不到幾秒才提醒（可能只是在看地形）
const EDGE := 0.04               # 離畫面邊緣這麼近（畫面高度的幾成）也算看不到
const EDGE_WARN := 0.09          # 離邊緣這麼近＝快跑出去了，先提醒
const EDGE_BACK := 0.13         # 回到離邊緣這麼遠以內才算看清楚（在邊緣進進出出時不會一直重數）
const TOO_FAR := 45.0            # 家豪離鏡頭這麼遠就只剩一個小點，也提醒
const TIP_MIN := 1.0             # 紙條至少留這麼久（在邊緣進進出出時才不會一直閃）
const MOVE_KEYS := ["move_left", "move_right", "move_forward", "move_back", "fly_up", "fly_down"]
const ALIGN_WAIT := 1.4          # 滑鼠停多久，鏡頭才開始轉回家豪背後
const ALIGN_SPEED := 1.6         # 轉回去的快慢
const ALIGN_MAX := 1.5           # 每秒最多轉幾弧度（太快會暈）
const ALIGN_DEAD := 0.12         # 差這麼一點就不轉（他走路左右晃，鏡頭不要跟著晃）
const JUMP := 6.0                # 家豪一格移動超過這麼遠＝重來、被送走：鏡頭直接過去；比這近的（鑽進砲管）滑過去
const SPOT_T := 0.75             # 換視角之後，名字的小紙條留幾秒

var pose: Callable               # () -> Transform3D：「看全場」要飛到哪
var foes: Callable               # () -> Array[Vector3]：還站著的敵人
var running: Callable            # () -> bool：開打了沒
var facing: Callable             # () -> float：家豪面向哪（fighter 的 yaw，0＝朝 +Z）
var clear_dist: Callable         # (頭, 鏡頭) -> float：從家豪往鏡頭看，幾公尺之後被擋住（沒擋就回傳整段）；可以不給
var yield_to: Callable           # () -> bool：別的鏡頭要用幽靈了（森林的 Tab 俯看、教學飛過去）：放手
var floor_y: Callable            # (x, z) -> float：地面高度
var borrowed: Callable           # () -> bool：關卡的過場正在搬幽靈（霧山拿星星、走去下一關）：按 WASD 也不接手
var hush: Callable               # () -> bool：不用提醒（過關之後自己逛）

# 跟在後面的構圖（各關可以改）
var back := 5.6                  # 離家豪幾公尺
var up := 1.7                    # 看著家豪腳底往上幾公尺的地方
var tilt := -0.40                # 往下看幾弧度（準心落在他前面的地上）
var lift := 0.55                 # 鏡頭再抬高多少：準心從他頭頂上面過去，不會指在他身上

# 準備時按 C 跟著家豪：可以站遠一點、往下看多一點，他前面要走的路和該放的地方才看得到（0＝跟開打後一樣）
var prep_back := 0.0
var prep_tilt := 0.0
var tip_low := 150.0             # 小紙條離畫面底下多遠（新手引導在的時候會往上站）

var quiet := false               # 新手引導正在教別的：先不提醒

var following := false
var _settle := 0.0               # 剛開打：幾秒內把俯角收回平常的
var _dur := 0.7
var _live := false               # 正在飛去「跟著」：目的地會動，每一格重算
var _lost := 0.0
var _tip_t := 0.0
var _tip: PanelContainer
var _tip_text: Label
var _name: Label                 # 換視角時跳一下的名字
var _name_t := 0.0
var _key_text: Label             # 角落「C …」後面的字
var _hero := Vector3.ZERO        # 平滑過的家豪位置
var _hero_last := Vector3.ZERO
var _speed := 0.0
var _yaw_set := 0.0              # 上一格擺好的左右角、上下角：跟現在不一樣＝玩家動了滑鼠
var _pitch_set := 0.0
var _idle := 0.0
var _reach := 5.6                # 現在實際離多遠（被樹擋住會拉近）

func _ready() -> void:
	super()
	var layer := CanvasLayer.new()
	layer.layer = 7               # 在教學的聚光燈（6）上面、說明卡（20）和暫停選單（50）底下
	add_child(layer)
	_tip = PanelContainer.new()
	UIStyle.slip(_tip, Vector2(20, 10))
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.add_child(row)
	var t := Label.new()
	t.text = "找不到家豪？"
	t.label_settings = UIStyle.ls(24)
	row.add_child(t)
	_tip_text = t
	row.add_child(UIStyle.key_hint("C", "跟著他", 22))
	layer.add_child(_tip)
	_place_low(_tip)
	_name = Label.new()
	_name.label_settings = UIStyle.ls(24)
	UIStyle.slip(_name, Vector2(20, 8))
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_name)
	_place_low(_name)

func _place_low(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN
	c.offset_bottom = -150
	c.visible = false

## 角落的按鍵提示：「C 跟著家豪」／「C 看全場」。各關自己決定放哪裡
func key_hint(size: int) -> Control:
	var h := UIStyle.key_hint("C", "跟著家豪", size)
	UIStyle.outline_hint_labels(h)
	_key_text = h.get_child(h.get_child_count() - 1) as Label
	return h

func _can() -> bool:
	return enabled and player_cam != null and not (blocked.is_valid() and blocked.call())

func tip_on() -> bool:
	return _tip != null and _tip.visible

func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode == KEY_C and not (k.meta_pressed or k.ctrl_pressed or k.alt_pressed):
		cycle()
		get_viewport().set_input_as_handled()

## 按 C：跟著家豪 ↔ 看全場
func cycle() -> void:
	if busy or not _can():
		return
	if following:
		look_all()
	else:
		follow()

func follow() -> void:
	if busy or not _can():
		return
	following = true
	_track_hero(0.0, true)
	_reach = _back_now()
	_yaw_set = _behind()
	_pitch_set = _tilt_now()
	_settle = 1.5
	_idle = ALIGN_WAIT
	_live = true
	_go(_follow_pose())
	_say("跟著家豪")

func look_all() -> void:
	if busy or not _can():
		return
	following = false
	_live = false
	_go(pose.call())
	_say("看全場")

## 玩家按了 WASD：從現在的位置接手，什麼都不搬
func _take_over() -> void:
	following = false
	_live = false
	if busy:
		busy = false
		_place_player(_cam.global_transform)
		player_cam.make_current()
	_freeze_player(false)
	_say("自由飛行")

func _go(to: Transform3D) -> void:
	_lost = 0.0
	_tip.visible = false
	var from := player_cam.global_transform
	var turn := (-from.basis.z).angle_to(-to.basis.z)
	_dur = clampf(from.origin.distance_to(to.origin) / 22.0 + turn / 3.2, 0.5, 1.2)
	_cam.fov = player_cam.fov
	_cam.near = player_cam.near
	_cam.far = player_cam.far
	_fly(from, to, false)

func _process(dt: float) -> void:
	if not is_inside_tree() or player_cam == null:
		return
	_tick_name(dt)
	if following and yield_to.is_valid() and yield_to.call():
		following = false
		_live = false
		busy = false
	var lent: bool = borrowed.is_valid() and borrowed.call()
	if busy and lent:                 # 飛到一半開始過場：不飛了，鏡頭讓給它；原本要跟著的，過場完再跟
		busy = false
		_live = false
	# 沒在飛、畫面卻還停在飛行用的鏡頭（過場記住的是它，播完還回來）：換回玩家的鏡頭
	if not busy and get_viewport().get_camera_3d() == _cam:
		player_cam.make_current()
	if (busy or following) and not lent and _wants_fly():
		_take_over()
	if busy:
		_tick_fly(minf(dt, 0.05))
	elif following:
		_tick_follow(minf(dt, 0.05))
	_tick_tip(minf(dt, 0.1))
	if _key_text:
		_key_text.text = "看全場" if following else "跟著家豪"

func _wants_fly() -> bool:
	for a in MOVE_KEYS:
		if InputMap.has_action(a) and Input.is_action_pressed(a):
			return true
	return false

# ------------------------------------------------------------------ 飛過去

func _tick_fly(dt: float) -> void:
	_t += dt
	if _live:
		_track_hero(dt)
		_to = _follow_pose()
	# 飛到一半切了全螢幕特寫、按住 Tab 看正上方：鏡頭讓給它，幽靈直接到目的地
	var taken := get_viewport().get_camera_3d() != _cam
	if _t >= _dur or taken:
		busy = false
		_live = false
		_place_player(_to)
		_freeze_player(false)
		if following:
			player.set_physics_process(false)
		if not taken:
			player_cam.make_current()
		return
	var k := _t / _dur
	var e := k * k * k * (k * (k * 6.0 - 15.0) + 10.0)       # 頭尾都慢慢的，不會頓一下
	# 分開轉左右和上下：直接內插整個旋轉的話，中途畫面會歪斜
	var a := _angles(_from)
	var b := _angles(_to)
	_cam.global_transform = Transform3D(Basis.from_euler(Vector3(lerpf(a.y, b.y, e), lerp_angle(a.x, b.x, e), 0.0)), _from.origin.lerp(_to.origin, e))

## 鏡頭的（左右角, 上下角）
func _angles(xf: Transform3D) -> Vector2:
	var f := -xf.basis.z
	return Vector2(atan2(-f.x, -f.z), asin(clampf(f.y, -1.0, 1.0)))

# ------------------------------------------------------------------ 跟在家豪後面

## 家豪背後的左右角（player 的 rotation.y：0＝往 -Z 看）
func _behind() -> float:
	return wrapf(float(facing.call()) + PI, -PI, PI)

func _track_hero(dt: float, snap := false) -> void:
	var h: Vector3 = hero_pos.call()
	if snap or h.distance_to(_hero_last) > JUMP:       # 重來、被吹走：直接過去，不要拖一條尾巴
		_hero = h
		_speed = 0.0
	else:
		if dt > 0.0001:
			_speed = lerpf(_speed, h.distance_to(_hero_last) / dt, 1.0 - exp(-6.0 * dt))
		var k := 1.0 - exp(-10.0 * dt)
		var to := Vector3(lerpf(_hero.x, h.x, k), lerpf(_hero.y, h.y, 1.0 - exp(-5.0 * dt)), lerpf(_hero.z, h.z, k))
		_hero = _hero.move_toward(to, 22.0 * dt)         # 鑽進砲管這種一下子移過去的：最快就這麼快
	_hero_last = h

func _tick_follow(dt: float) -> void:
	if not _can():
		return                       # 特寫、結局：先停著，切回來再繼續
	if player.is_physics_processing():
		player.set_physics_process(false)
	var h: Vector3 = hero_pos.call()
	var jumped := h.distance_to(_hero_last) > JUMP
	_track_hero(dt)
	var head := player.get_node_or_null("Head") as Node3D
	var yaw := player.rotation.y
	var pitch := head.rotation.x if head else tilt
	if jumped:
		yaw = _behind()
		pitch = _tilt_now()
		_idle = ALIGN_WAIT
		_settle = 1.5
	elif absf(angle_difference(yaw, _yaw_set)) > 0.0005 or absf(pitch - _pitch_set) > 0.0005:
		_idle = 0.0                  # 玩家自己在轉
		if running.call():
			_settle = 0.0
	else:
		_idle += dt
	if prep_tilt != 0.0 and running.call() and _settle > 0.0:
		_settle -= dt
		pitch = lerpf(pitch, tilt, 1.0 - exp(-3.0 * dt))
	pitch = clampf(pitch, -1.25, 0.35)
	if running.call() and _idle >= ALIGN_WAIT and _speed > 0.5:
		var off := angle_difference(yaw, _behind())
		if absf(off) > ALIGN_DEAD:
			yaw += clampf(off * ALIGN_SPEED, -ALIGN_MAX, ALIGN_MAX) * dt * clampf((_idle - ALIGN_WAIT) / 0.5, 0.0, 1.0)
	_yaw_set = wrapf(yaw, -PI, PI)
	_pitch_set = pitch
	var want := _free_reach()
	_reach = lerpf(_reach, want, 1.0 - exp(-(9.0 if want < _reach else 1.6) * dt))    # 被擋住快快拉近，之後慢慢退回去
	_place_player(_follow_pose())
	_yaw_set = player.rotation.y

func _back_now() -> float:
	return back if prep_back <= 0.0 or running.call() else prep_back

func _tilt_now() -> float:
	return tilt if prep_tilt == 0.0 or running.call() else prep_tilt

func _free_reach() -> float:
	var far := _back_now()
	if not clear_dist.is_valid():
		return far
	var at := _hero + Vector3(0, up, 0)
	var dir := Basis.from_euler(Vector3(_pitch_set, _yaw_set, 0.0)) * Vector3.BACK
	return clampf(float(clear_dist.call(at, at + dir * far)), 2.6, far)

func _follow_pose() -> Transform3D:
	var b := Basis.from_euler(Vector3(_pitch_set, _yaw_set, 0.0))
	var eye := _hero + Vector3(0, up, 0) + b * Vector3(0, 0, _reach)
	# 抬高一點點：家豪在畫面中間偏下，準心落在他頭頂前方的地上，不會被他擋住
	eye += Vector3(0, lift, 0)
	if floor_y.is_valid():
		eye.y = maxf(eye.y, float(floor_y.call(eye.x, eye.z)) + 0.7)
	return Transform3D(b, eye)

# ------------------------------------------------------------------ 小紙條

func _say(text: String) -> void:
	_name.text = text
	_name.reset_size()
	_name_t = SPOT_T + 0.25
	_name.visible = true
	_name.modulate.a = 1.0

func _tick_name(dt: float) -> void:
	if not _name.visible:
		return
	_name_t -= dt
	_name.modulate.a = clampf(_name_t / 0.25, 0.0, 1.0)
	if _name_t <= 0.0:
		_name.visible = false

func _tick_tip(dt: float) -> void:
	if busy or following or quiet or not _can() or (hush.is_valid() and hush.call()):
		_lost = 0.0
		_tip.visible = false
		return
	var run: bool = running.call()
	var ok := _sees(run)
	if ok:
		_lost = maxf(_lost - dt, 0.0)
		if _tip.visible and _tip_t >= TIP_MIN:
			_lost = 0.0
			_tip.visible = false
	else:
		_lost += dt
		if not _tip.visible and _lost > (LOST_RUN if run else LOST_PREPARE):
			_tip.visible = true
			_tip_t = 0.0
	if not _tip.visible:
		return
	if not ok:
		var h: Vector3 = hero_pos.call()
		var word := "找不到家豪？"
		if on_screen(h, 0.0):
			word = "家豪離好遠！" if _far(h) else "家豪要跑掉了！"
		if _tip_text.text != word:
			_tip_text.text = word
			_tip.reset_size()
	_name.visible = false
	_tip.offset_top = -tip_low - _tip.size.y
	_tip.offset_bottom = -tip_low
	_tip_t += dt
	_tip.modulate.a = clampf(_tip_t / 0.15, 0.0, 1.0)
	_tip.pivot_offset = _tip.size * 0.5
	_tip.scale = Vector2.ONE * (1.0 + 0.025 * sin(_tip_t * 4.0))

## 看得到重點嗎。開打後看家豪（快到邊緣、太遠也算看不清楚）；準備時家豪或任何一個敵人都算
func _sees(run: bool) -> bool:
	var h: Vector3 = hero_pos.call()
	if run:
		return on_screen(h, EDGE_BACK if _lost > 0.0 else EDGE_WARN) and not _far(h)
	if on_screen(h):
		return true
	for p in foes.call():
		if on_screen(p):
			return true
	return false

func _far(p: Vector3) -> bool:
	return player_cam.global_position.distance_to(p) > TOO_FAR

func on_screen(p: Vector3, edge := EDGE) -> bool:
	var q := p + Vector3(0, 0.6, 0)
	if player_cam.is_position_behind(q):
		return false
	var vs := get_viewport().get_visible_rect().size
	return Rect2(Vector2.ZERO, vs).grow(-vs.y * edge).has_point(player_cam.unproject_position(q))

## 「看全場」的構圖（沒有自己算的關卡用）：從斜上方看家豪和附近幾個敵人。
## yaw＝鏡頭在他的哪一邊（跟 player 的 rotation.y 一樣）；high＝俯角（弧度）
func crowd_pose(yaw: float, near_r: float, dist_min: float, dist_max: float, high := 0.72) -> Transform3D:
	var h: Vector3 = hero_pos.call()
	var near: Array = foes.call().filter(func(p): return p.distance_to(h) < near_r)
	near.sort_custom(func(a, b): return a.distance_to(h) < b.distance_to(h))
	near = near.slice(0, 3)
	var box := AABB(h, Vector3.ZERO)
	for p in near:
		box = box.expand(p)
	var c := h.lerp(box.get_center(), 0.75) + Vector3(0, 0.6, 0)
	var spread := h.distance_to(c)
	for p in near:
		spread = maxf(spread, p.distance_to(c))
	var b := Basis.from_euler(Vector3(-high, yaw, 0.0))
	var eye := c + b * Vector3(0, 0, clampf(5.5 + spread * 1.25, dist_min, dist_max))
	if floor_y.is_valid():
		eye.y = maxf(eye.y, float(floor_y.call(eye.x, eye.z)) + 1.5)
	return Transform3D(Basis.looking_at(c - eye, Vector3.UP), eye)

## 從家豪往鏡頭看，地面（坡、石階）從哪裡開始擋住：回傳幾公尺；沒擋就是整段
func ground_clear(from: Vector3, to: Vector3) -> float:
	var full := from.distance_to(to)
	if not floor_y.is_valid():
		return full
	for i in range(2, 9):
		var p := from.lerp(to, i / 8.0)
		if float(floor_y.call(p.x, p.z)) + 0.25 > p.y + lift * i / 8.0:
			return full * (i - 1) / 8.0
	return full

## 從 yaw 這一邊、往下看 pitch 弧度，退到剛好把 pts 全部裝進畫面。
## room＝四邊各留多少給介面（左、右、上、下，畫面的幾成）
func fit_pose(pts: Array, yaw: float, pitch: float, room := [0.05, 0.05, 0.12, 0.16]) -> Transform3D:
	var b := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var inv := b.inverse()
	var vs := get_viewport().get_visible_rect().size
	var ty := tan(deg_to_rad(player_cam.fov) * 0.5)
	var tx := ty * vs.x / maxf(vs.y, 1.0)
	var side := [tx * (1.0 - 2.0 * room[0]), tx * (1.0 - 2.0 * room[1]), ty * (1.0 - 2.0 * room[2]), ty * (1.0 - 2.0 * room[3])]
	# 每個點都要在四個斜面裡面：x − ex ≦ 右·(ez − z)……四個方向各找最外面的那一點，一次算出來
	var most := [-1e9, -1e9, -1e9, -1e9]
	for p in pts:
		var q: Vector3 = inv * (p as Vector3)
		most[0] = maxf(most[0], -q.x + side[0] * q.z)
		most[1] = maxf(most[1], q.x + side[1] * q.z)
		most[2] = maxf(most[2], q.y + side[2] * q.z)
		most[3] = maxf(most[3], -q.y + side[3] * q.z)
	var z: float = maxf((most[0] + most[1]) / (side[0] + side[1]), (most[2] + most[3]) / (side[2] + side[3]))
	# 多出來的空位左右（上下）平分
	var x: float = ((most[1] - side[1] * z) + (side[0] * z - most[0])) * 0.5
	var y: float = ((most[2] - side[2] * z) + (side[3] * z - most[3])) * 0.5
	return Transform3D(b, b * Vector3(x, y, z))
