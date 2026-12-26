extends CanvasLayer
## 拍立得特寫（森林、冰雪島、丹穴山用）：撞到、滑倒的時候主畫面不切走，在旁邊彈出一張正在演的小照片。
## 原本整個畫面切過去，路線、光圈都收掉，十秒切四次，玩家不知道家豪走到哪了（2026-12-26 量的：
## 冰雪島第 2 關開打後 60～78% 的時間在特寫，其中約九成看不到家豪）。
## 連續發生的事像漫畫分格：新的一張蓋上來，前一張停格縮小擺在旁邊，一起收掉。
##
## 用法：setup(world, 家豪的節點)；shoot(參考鏡頭, 字, 不能蓋到的點)；每一畫面 track(參考鏡頭, 要不要藏家豪)；finish()。
## 照片用自己的鏡頭（SubViewport），只有演的時候才畫；路線、名牌這些給主畫面看的東西放在 MAIN_ONLY 層，照片裡看不到。

const UIStyle := preload("res://scripts/ui/ui_style.gd")
const WebPerf := preload("res://scripts/web_perf.gd")
const MAIN_ONLY := 1 << 19       # 只給主畫面看的（路線、名牌、跳字）
const HERO := 1 << 18            # 家豪：站在鏡頭前面擋住的時候，照片裡先不畫他
const SHOT := Vector2(496, 279)  # 照片多大（1600×900 的畫面）
const EDGE := 11.0
const FOOT := 46.0               # 下面寫字的白邊
const LINGER := 0.55             # 演完停格多久才收

var live := false                # 正在演
var _cards: Array = []           # 兩張輪流用：{root, vp, cam, label, t, state("off"/"live"/"old"/"out"), from, to}
var _now := 0
var _corner := -1
var _world: Node3D
var _hero: Node3D
var _points: Callable
var _end_t := 0.0
var _flip := false
var _slow := false

func setup(world: Node3D, hero: Node3D, points: Callable) -> void:
	_world = world
	_hero = hero
	_points = points

func _ready() -> void:
	layer = 4                     # 在戰局的介面（5）底下、3D 上面
	for i in 2:
		_cards.append(_make_card(i))

func _make_card(i: int) -> Dictionary:
	var root := Panel.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.size = SHOT + Vector2(EDGE * 2.0, EDGE + FOOT)
	root.pivot_offset = root.size * 0.5
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("fffdf6")
	sb.border_color = Color("d9c9a8")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0, 0, 0, 0.32)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(3, 6)
	root.add_theme_stylebox_override("panel", sb)
	var vp := SubViewport.new()
	vp.size = Vector2i(640, 360)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.positional_shadow_atlas_size = 0
	vp.msaa_3d = get_viewport().msaa_3d
	add_child(vp)
	var cam := Camera3D.new()
	cam.cull_mask = 0xFFFFF & ~MAIN_ONLY
	vp.add_child(cam)
	var pic := TextureRect.new()
	pic.texture = vp.get_texture()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.position = Vector2(EDGE, EDGE)
	pic.size = SHOT
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(pic)
	var l := Label.new()
	l.label_settings = UIStyle.ls(29)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = Vector2(EDGE, EDGE + SHOT.y)
	l.size = Vector2(SHOT.x, FOOT)
	root.add_child(l)
	root.visible = false
	add_child(root)
	return {"root": root, "vp": vp, "cam": cam, "label": l, "t": 0.0, "state": "off",
		"at": Vector2.ZERO, "goal": Vector2.ZERO, "k": 1.0, "tilt": 0.022 if i == 0 else -0.026}

## 開打時呼叫：把只給主畫面看的東西和家豪分到自己的層（重來、換道具之後會有新的節點，所以每一局分一次）
func sort_layers(lines: Array) -> void:
	for n in lines:
		if n != null and is_instance_valid(n):
			(n as VisualInstance3D).layers = MAIN_ONLY
	for n in _world.find_children("*", "Label3D", true, false):
		(n as VisualInstance3D).layers = MAIN_ONLY
	if _hero:
		for n in _hero.find_children("*", "VisualInstance3D", true, false):
			if (n as VisualInstance3D).layers != MAIN_ONLY:
				(n as VisualInstance3D).layers = HERO
	var wp = WebPerf.find(get_tree())
	_slow = wp != null and int(wp.low) >= 2       # 中、低畫質：照片兩格畫一次

## 這個東西（和底下的）先從照片裡拿掉／放回去；主畫面不變。狀態沒變就不做事，可以每一畫面叫
func main_only(n: Node, on: bool) -> void:
	if n.get_meta("main_only", false) == on:
		return
	n.set_meta("main_only", on)
	var all: Array = n.find_children("*", "VisualInstance3D", true, false)
	if n is VisualInstance3D:
		all.append(n)
	for v in all:
		if not (v is Light3D):
			(v as VisualInstance3D).layers = MAIN_ONLY if on else 1

## 開始演一張
func shoot(src: Camera3D, word: String) -> void:
	if not live and String(_cards[_now].state) in ["off", "out"]:
		_corner = -1
	_corner = _pick_corner()
	if live or _cards[_now].state == "live":
		var old: Dictionary = _cards[_now]
		old.vp.render_target_update_mode = SubViewport.UPDATE_DISABLED      # 停在最後那一格
		old.state = "old"
		old.t = 0.0
		old.goal = _side_spot(_corner)
	_now = 1 - _now
	var c: Dictionary = _cards[_now]
	c.state = "live"
	c.t = 0.0
	c.k = 1.0
	c.goal = _spot(_corner)
	c.at = c.goal
	c.label.text = word
	c.root.visible = true
	c.root.modulate.a = 1.0
	move_child(c.root, -1)
	live = true
	_end_t = 0.0
	track(src, false)
	c.vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS

## 跟著參考鏡頭走（位置、角度、視野都照抄）
func track(src: Camera3D, hide_hero: bool) -> void:
	if not live:
		return
	var c: Dictionary = _cards[_now]
	var cam: Camera3D = c.cam
	cam.global_transform = src.global_transform
	cam.fov = src.fov
	cam.near = src.near
	cam.far = src.far
	cam.cull_mask = (0xFFFFF & ~MAIN_ONLY & ~HERO) if hide_hero else (0xFFFFF & ~MAIN_ONLY)

## 演完：停格一下再收
func finish() -> void:
	if not live:
		return
	live = false
	_end_t = LINGER
	_cards[_now].vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

## 馬上收掉（重來、結局要用全螢幕）
func clear() -> void:
	live = false
	_end_t = 0.0
	for c in _cards:
		c.state = "off"
		c.root.visible = false
		c.vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

func showing() -> bool:
	return _cards.any(func(c): return c.root.visible)

func _process(dt: float) -> void:
	if not showing():
		return
	var real := dt / maxf(Engine.time_scale, 0.03)        # 慢動作時照片的進出場照樣俐落
	real = minf(real, 0.05)
	if live and _slow:
		_flip = not _flip
		_cards[_now].vp.render_target_update_mode = SubViewport.UPDATE_ONCE if _flip else SubViewport.UPDATE_DISABLED
	if not live and _end_t > 0.0:
		_end_t -= real
		if _end_t <= 0.0:
			for c in _cards:
				if c.root.visible:
					c.state = "out"
					c.t = 0.0
	for c in _cards:
		if not c.root.visible:
			continue
		c.t += real
		var a := 1.0
		var k := 1.0
		match String(c.state):
			"live":
				var u := clampf(c.t / 0.16, 0.0, 1.0)       # 啪一聲貼上來：從大一點縮到剛好
				k = lerpf(1.28, 1.0, 1.0 - pow(1.0 - u, 3.0))
				a = clampf(c.t / 0.07, 0.0, 1.0)
				c.k = 1.0
			"old":
				var v := 1.0 - exp(-13.0 * real)
				c.k = lerpf(c.k, 0.5, v)
				c.at = (c.at as Vector2).lerp(c.goal, v)
				k = c.k
				a = 0.94
			"out":
				var w := clampf(c.t / 0.18, 0.0, 1.0)
				k = c.k * (1.0 - 0.12 * w)
				a = 1.0 - w
				if w >= 1.0:
					c.state = "off"
					c.root.visible = false
					continue
		c.root.modulate.a = a
		c.root.scale = Vector2.ONE * k
		c.root.rotation = c.tilt
		c.root.position = (c.at as Vector2) - c.root.size * 0.5

# ------------------------------------------------------------------ 擺在哪：不要蓋到家豪、他接下來的路、正在撞的人

func _full() -> Vector2:
	return SHOT + Vector2(EDGE * 2.0, EDGE + FOOT)

## 四個可以擺的地方（中心點）：右上、右下、左下、左上。避開角落的按鈕和左上的目標
func _spot(i: int) -> Vector2:
	var vs := get_viewport().get_visible_rect().size
	var h := _full() * 0.5
	match i:
		0: return Vector2(vs.x - h.x - 26.0, h.y + 104.0)
		1: return Vector2(vs.x - h.x - 26.0, vs.y - h.y - 64.0)
		2: return Vector2(h.x + 26.0, vs.y - h.y - 128.0)
	return Vector2(h.x + 26.0, h.y + 262.0)

## 前一張縮小之後擺哪：貼著新的那張，往畫面空的那一邊
func _side_spot(i: int) -> Vector2:
	var s := _spot(i)
	var h := _full()
	var dir := 1.0 if i == 0 or i == 3 else -1.0
	var x := h.x * 0.2 if i <= 1 else -h.x * 0.2
	return s + Vector2(x, dir * (h.y * 0.5 + h.y * 0.25 + 4.0))

func _pick_corner() -> int:
	var pts: Array = _points.call() if _points.is_valid() else []
	var best := 0
	var least := INF
	for i in 4:
		var r := Rect2(_spot(i) - _full() * 0.5, _full()).grow(34.0)
		var bad: float = [1.0, 0.0, 1.5, 3.0][i]          # 平常擺右下：那裡通常只有空地
		if i == _corner:
			bad -= 4.0                                    # 連續的照片盡量擺同一個地方，不要跳來跳去
		for p in pts:
			if r.has_point(p[0]):
				bad += float(p[1])
		if bad < least:
			least = bad
			best = i
	return best
