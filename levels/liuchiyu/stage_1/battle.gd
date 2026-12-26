extends "res://levels/liuchiyu/island_battle.gd"
## 點滾石讓它穿越盆地，點風車讓葉片飛出。勝利後點擊劈開的枯樹搭橋。


const WindItem := preload("res://levels/liuchiyu/items/wind_item.gd")
const ThunderItem := preload("res://levels/liuchiyu/items/thunder_item.gd")

const BASIN_C := Vector2(0.0, 1.0)      # 盆地中心（這一小關的座標）
const SHELF_R := 11.2                   # 滾石停在平台上的半徑
const ROCK_R := 1.7                     # 滾石多大（要跟 island_world.gd 的 ROCK_RADIUS 一樣）
const ROCK_HIT := 2.2                   # 離滾石多近會被撞
const ROCK_DAMAGE := 6.0                # 撞一下扣多少血（農夫有 8）
const ROCK_BIRD_DAMAGE := HIT_HALF      # 滾石撞到家豪扣多少血（半顆心）
const WHEEL_BIRD_DAMAGE := HIT_HALF     # 風車葉片砸到家豪扣多少血（半顆心）
const ROCK_GUST := 5.0                  # 風要吹在離滾石多近才吹得動
const MILL_GUST := 8.0                  # 風要吹在離風車多近才算
const MILL_NEED := 3.0                  # 轉到這個速度，葉片就飛出去
const MILL_RATE := 2.6                  # 點擊後約一秒蓄力
const BOLT_DELAY := 3.0
const BOLT_HINT := "點一下河邊被雷劈開的枯樹搭橋"
const BOLT_HINT_TIME := 6.0
const WHEEL_TIME := 1.1                 # 飛幾秒落地
const WHEEL_CRUSH := 5.0                # 落地時砸到多大一圈（葉片很大）
const WALK_SPEED := 5.0                 # 過關後家豪走去過橋的速度

var _bridge_sounded := false

var _rock: MeshInstance3D
var _rock_pos := Vector2.ZERO           # 滾石現在在哪（x, z）
var _rock_from := Vector2.ZERO
var _rock_to := Vector2.ZERO
var _rock_s := 0.0                      # 這一趟已經滾了多遠
var _rock_rolling := false
var _rock_hit: Array = []
var _rock_spin := 0.0
var _rock_dir := Vector3.RIGHT

var _mill_level := 0.0
var _mill_gone := false                 # 葉片已經飛出去了
var _mill_blown := false                # 風車是否已啟動
var _bolt_t := -1.0                     # 過關之後倒數，到了就打雷劈枯樹（< 0 = 還沒開始數／已經劈過）
var _bolt_done := false
var _wheel_t := -1.0                    # 葉片還有幾秒落地（< 0 = 沒在飛）
var _wheel_land := Vector3.ZERO


func _make_items() -> Array:
	return [
		WindItem.new().uses(0, -1),      # 開打後才有用，不限次數
	]

func _enemy_specs() -> Array:
	return [
		{"name": "農夫1", "hp": FARMER_HP, "kick_damage": FARMER_KICK, "route": [Vector3(-4, 0, 1), Vector3(4, 0, 1)], "loop": false, "pause": 1.5},
		{"name": "農夫2", "hp": FARMER_HP, "kick_damage": FARMER_KICK, "route": [Vector3(3, 0, -6), Vector3(-3, 0, -7), Vector3(0, 0, -3)], "loop": true, "pause": 1.0},
		{"name": "農夫3", "hp": FARMER_HP, "kick_damage": FARMER_KICK, "route": [Vector3(6, 0, 5), Vector3(7, 0, -2)], "loop": false, "pause": 1.2},
	]

## 農夫錯開加入（做法見 island_battle.gd 的 _join_at）：離家豪最近的農夫3 照常，
## 另外兩個開打後幾秒才注意到家豪，新手才有時間先熟悉風車與滾石。
## 什麼都不做的話那兩個人還是會一起圍上來、把家豪踢倒（levels/liuchiyu/tests/play.gd 量的：
## 家豪第一次挨踢從開打 6.5 秒延到 10.9 秒、倒下從 11.5 秒延到 16.5 秒）
const JOIN_AT := {"農夫1": 9.0, "農夫2": 9.0}

func _join_at() -> Dictionary:
	return JOIN_AT

## 開場只有一句（每個道具的說明在切換道具時會出現在技能欄上面）
func _tutorial_texts() -> Array:
	return ["風不能直接吹人，要吹場上的東西。按住右鍵看看有哪些。"]

## 帶路（格式見 island_guide.gd）：先吹沙地，再吹風車，最後滾石；之後看誰打得到人就提哪一個
func _guide_finds() -> Array:
	return [
		["sand", "沙子飛進眼睛，農夫就看不見了"],
		["mill", "風車的葉片吹得掉，會飛出去砸人"],
		["rock", "滾石吹得動，會輾過整個盆地"],
		["bridge", "樹倒下來，就是一座橋"],
	]

func _start_points() -> Array:
	return [world.windmill_pos() + Vector3.UP * 4.0, _rock_spot()]

func guide_spots() -> Array:
	var out := super()
	if not _won():
		if not _rock_rolling:
			out.append(_rock_spot())
	elif _bolt_done:
		out.append(world.dead_tree_pos() + Vector3.UP * 3.5)
	if not _mill_gone:
		out.append(world.windmill_pos() + Vector3.UP * 5.0)
	return out

func _rock_spot() -> Vector3:
	return Vector3(_rock_pos.x, world.height_at(_rock_pos.x, _rock_pos.y) + ROCK_R * 0.85, _rock_pos.y)

func guide_move() -> Dictionary:
	if phase == Phase.PREPARE:
		if not _knows("peek"):
			return {"id": "peek", "key": "右鍵", "say": "按住看看", "why": "會標出哪些東西可以用風去動"}
		return {"id": "start", "key": "Enter", "say": "開始", "why": "幫家豪打倒 3 個農夫。風不能直接吹人，那可以吹什麼？"}
	if _won():
		if not _star_done and not _mill_gone:
			return _mill_move("star_mill", "星星在風車頂上，吹掉葉片就會掉下來", true)
		if _bolt_done and world.tree_in_reach(world.dead_tree_pos()):
			var c: Vector3 = world.dead_tree_pos()
			return {"id": "bridge", "item": "wind", "p": c, "at": c + Vector3.UP * 3.5, "r": 2.4, "what": "枯樹", "must": true, "alone": true,
				"hit": func() -> bool: return _held_id() == "wind" and world.tree_in_reach(_aim_p()),
				"calm": true, "clue": "河過不去。岸邊那棵枯樹剛被雷劈過，好像快撐不住了……", "why": "吹倒它當橋，家豪就能過河去下一關", "ok": "橋搭好了！"}
		return {}
	if time < 0.6 or _foe_points(1).is_empty():
		return {}
	var k := _best_sand()
	var rock := not _rock_rolling and _rock_can_hit()
	var tries: Array = []
	if k >= 0:
		tries.append(["sand", func(): return _sand_move("sand", k, "吹吹看沙地，會發生什麼事？", "農夫看不見了！").merged({"op": true})])
	if not _mill_blown:
		tries.append(["mill", func(): return _mill_move("mill", "葉片會飛出去，砸倒最近的農夫", false)])
	if rock:
		tries.append(["rock", func(): return {"id": "rock", "item": "wind", "p": Vector3(_rock_pos.x, 0.0, _rock_pos.y), "at": _rock_spot(), "r": ROCK_R + 0.4,
			"what": "滾石", "hit": func() -> bool: return _held_id() == "wind" and Vector2(_aim_p().x, _aim_p().z).distance_to(_rock_pos) <= ROCK_GUST and _sand_at(_aim_p()) < 0,
			"clue": "那顆大石頭圓滾滾的，正好對著他們……", "why": "它會滾過整個盆地，撞倒路上的農夫", "ok": "滾過去了！", "see": 2.4, "also": _foe_points(2)}])
	for t in tries:
		if not _knows(t[0]):
			return t[1].call()
	tries.reverse()          # 都會了：先提打得最痛的
	return tries[0][1].call() if not tries.is_empty() else {}

func _mill_move(id: String, why: String, calm: bool) -> Dictionary:
	var c: Vector3 = world.windmill_pos()
	return {"id": id, "item": "wind", "p": c, "at": c + Vector3.UP * 5.0, "r": 3.4, "what": "風車", "must": calm, "calm": calm, "clue": "星星卡在風車頂上……怎麼讓它掉下來？" if calm else "風車搖搖晃晃的，葉片好像快掉了……",
		"hit": func() -> bool: return _held_id() == "wind" and flat_dist(_aim_p(), world.windmill_pos()) <= MILL_GUST and _sand_at(_aim_p()) < 0,
		"why": why, "ok": "葉片飛出去了！", "see": 2.8, "also": _foe_points(1)}

## 滾石的路上（盆地正中間那一條）現在有沒有人
func _rock_can_hit() -> bool:
	var to := 2.0 * BASIN_C - _rock_pos
	return enemies.any(func(f):
		var q := Vector2(f.pos.x, f.pos.z)
		return f.alive() and Geometry2D.get_closest_point_to_segment(q, _rock_pos, to).distance_to(q) < ROCK_HIT + 0.8)

func _prepare_hint() -> String:
	return "準備中：按住右鍵，看看場上有什麼吹得動　按 Enter 開始"

func _win_line() -> String:
	return "把河邊的枯樹吹倒當橋。"

## 輸了的時候的提示：這一關只有風
func _defeat_tip() -> String:
	return _lost_tip("風不能直接吹人。場上還有什麼東西吹得動？", "點沙地讓附近的農夫看不見，或點滾石、風車攻擊農夫。")

func _next_stage() -> int:
	return 2

## 過關之後家豪要走的路：樹根旁邊 → 踩著倒下來的樹幹過河 → 對岸
func _exit_path() -> Array[Vector3]:
	return world.bridge_path() if world.has_method("bridge_path") else []

## 橋搭好了才能走上去
func _exit_open() -> bool:
	return world.bridge_ready()

func _next_hint() -> String:
	if world.has_method("bridge_ready") and world.bridge_ready():
		return "橋搭好了，家豪正在過河"
	if _bolt_done:
		if not _star_done and not _mill_gone:
			return "枯樹被雷劈開了：點一下它搭橋。風車頂上還有一顆星星"
		return "枯樹被雷劈開了：點一下枯樹搭橋"
	return "……"


# ---------------------------------------------------------------- 機關

func _level_setup() -> void:
	super()
	world.forget_zones()        # 從第一小關重新開始：之前記的各關樣子都不算了
	_rock = MeshInstance3D.new()
	_rock.name = "RollingRock"
	var sm := SphereMesh.new()
	sm.radius = ROCK_R
	sm.height = ROCK_R * 2.0
	sm.radial_segments = 7
	sm.rings = 4
	_rock.mesh = sm
	_rock.material_override = world._cliff_material()
	world.add_child(_rock)
	_reset_gadgets()

func _level_reset() -> void:
	super()
	_reset_gadgets()

func _reset_gadgets() -> void:
	_bridge_sounded = false
	_rock_pos = world.ROCK_HOME        # 一開始在東南邊的平台上（離第二、第三小關最遠的那一側）
	_rock_rolling = false
	_rock_hit.clear()
	_rock_spin = 0.0
	_mill_level = 0.0
	_mill_gone = false
	_mill_blown = false
	_bolt_t = -1.0
	_bolt_done = false
	_wheel_t = -1.0
	if world.has_method("windmill_reset"):
		world.windmill_reset()

## 星星：一開始在風車頂上。葉片被吹掉的時候跟著飛出來，落在盆地的正中間，這時候才拿得到
func _star_ready() -> bool:
	return _mill_gone and _wheel_t < 0.0

## 不管葉片往哪邊飛，星星都掉在盆地的正中間
func _star_pos() -> Vector3:
	var c: Vector2 = world.STAR1_LAND
	return Vector3(c.x, world.height_at(c.x, c.y), c.y)

## 換關的時候記下來：滾石停在哪、風車的葉片還在不在（掉在哪）
func _save_state() -> void:
	world.remember_zone(1, {"rock": _rock_pos, "mill_gone": _mill_gone, "wheel": Vector2(_wheel_land.x, _wheel_land.z)})

func on_wind(p: Vector3) -> void:
	if world.tree_in_reach(p):
		world.wind_gust(p)
		guide_did("bridge")
		return
	if not _rock_rolling and Vector2(p.x, p.z).distance_to(_rock_pos) <= ROCK_GUST:
		var d := (BASIN_C - _rock_pos).normalized()
		_rock_from = _rock_pos
		_rock_to = 2.0 * BASIN_C - _rock_pos
		_rock_s = 0.0
		_rock_rolling = true
		_rock_hit.clear()
		_rock_dir = Vector3(d.x, 0.0, d.y)
		play_sfx("stone")
		log_event("滾石被風吹動了")
		guide_did("rock")
	elif not _mill_gone and flat_dist(p, world.windmill_pos()) <= MILL_GUST:
		if not _mill_blown:
			guide_did("star_mill" if _won() else "mill")
		_mill_blown = true

func _level_step(dt: float) -> void:
	super(dt)
	_step_gadgets(dt)

func _level_step_ended(dt: float) -> void:
	super(dt)
	_step_gadgets(dt)
	if _won():
		# 農夫都倒下了：過一下子，天上打下一道雷，把河邊的枯樹劈開（劈開之後風才吹得倒）
		if not _bolt_done:
			if _bolt_t < 0.0:
				_bolt_t = BOLT_DELAY
			_bolt_t -= dt
			if _bolt_t <= 0.0:
				_bolt_done = true
				var tp: Vector3 = world.dead_tree_pos()
				ThunderItem.new()._bolt(self, tp)
				world.lightning_strike(tp)
				log_event("一道雷劈在枯樹上")
				pop_word("劈啪！", tp, 7.0)
				_show_bolt_hint()

func _step_gadgets(dt: float) -> void:
	if not _bridge_sounded and world.bridge_ready():
		_bridge_sounded = true
		play_sfx("wood")
	# 滾石：下坡越滾越快，上坡慢下來，到對面的平台就停住
	if _rock_rolling:
		var top: float = world.height_at(_rock_from.x, _rock_from.y)
		var here: float = world.height_at(_rock_pos.x, _rock_pos.y)
		var speed := sqrt(maxf(9.0 + 2.0 * 9.8 * (top - here), 6.0)) * 0.8
		_rock_s += speed * dt
		_rock_spin += speed * dt / ROCK_R
		var total := _rock_from.distance_to(_rock_to)
		_rock_pos = _rock_from.lerp(_rock_to, clampf(_rock_s / total, 0.0, 1.0))
		var cur := Vector3(_rock_pos.x, 0.0, _rock_pos.y)
		for f in enemies:
			if f.alive() and not _rock_hit.has(f) and f.air < 0.5 and flat_dist(f.pos, cur) < ROCK_HIT:
				_rock_hit.append(f)
				play_sfx("stone")
				f.hp = maxf(f.hp - ROCK_DAMAGE, 0.0)
				f.data.erase("blind_t")
				noise_at(cur)
				aggro(f)
				f.heavy = false
				f.kb_vel = _rock_dir * 3.0
				anim(f, "Death")
				f.set_state("dead" if f.hp <= 0.0 else "down")
				log_event("滾石撞倒%s（剩 %d）" % [f.name, ceili(f.hp)])
				pop_word("碰！", f)
		# 家豪站在路上也一樣會被撞
		if bird.alive() and not _rock_hit.has(bird) and bird.air < 0.5 and flat_dist(bird.pos, cur) < ROCK_HIT:
			_rock_hit.append(bird)
			log_event("滾石撞到家豪")
			hit_bird(minf(ROCK_BIRD_DAMAGE, maxf(bird.hp - 1.0, 0.0)), true, cur - _rock_dir)        # 最多撞到剩 1 滴血
			say_as(bird, "咕啊——！")
		if _rock_s >= total:
			_rock_rolling = false
			if _rock_hit.is_empty():
				log_event("滾石滾到對面，沒撞到人")
	if _mill_blown and not _mill_gone:
		_mill_level += MILL_RATE * dt
		if _mill_level >= MILL_NEED:
			_mill_gone = true
			play_sfx("wood")
			_wheel_t = WHEEL_TIME
			var foe := _nearest_foe(world.windmill_pos())
			_wheel_land = ground(foe.pos) if foe else ground(Vector3(0, 0, 1))
			world.windmill_launch(_wheel_land, WHEEL_TIME)
			log_event("風車的葉片飛出去了")
	if world.has_method("windmill_set_level") and not _mill_gone:
		world.windmill_set_level(_mill_level)
	if _wheel_t >= 0.0:
		_wheel_t -= dt
		if _wheel_t < 0.0:
			var n := 0
			for f in enemies:
				if f.alive() and flat_dist(f.pos, _wheel_land) <= WHEEL_CRUSH:
					f.hp = 0.0
					f.data.erase("blind_t")
					f.set_state("dead")
					anim(f, "Death")
					log_event("風車的葉片砸倒%s" % f.name)
					pop_word("碰！", f)
					n += 1
			if bird.alive() and bird.air < 0.5 and flat_dist(bird.pos, _wheel_land) <= WHEEL_CRUSH:
				log_event("風車的葉片砸到家豪")
				hit_bird(minf(WHEEL_BIRD_DAMAGE, maxf(bird.hp - 1.0, 0.0)), true, _wheel_land)
			play_sfx("wood")
			noise_at(_wheel_land)        # 落地的巨響，還站著的人會聽到
			if n == 0:
				log_event("風車的葉片掉在地上，沒砸到人")

## 滾石的模型跟著位置走、順著滾的方向轉
func _level_visuals() -> void:
	super()
	_update_highlights_aim()
	# 星星：還在風車上 → 葉片飛出去的時候跟著飛出來 → 落在盆地正中間（拿到的動畫由 island_battle 接手）
	var sn: Node3D = world.star_node(1)
	if sn and is_instance_valid(sn) and not _star_done and _star_fx < 0.0:
		var home: Vector3 = world.star_home(1)
		var land := _star_pos() + Vector3(0.0, 1.3, 0.0)
		if not _mill_gone:
			sn.global_position = home
		elif _wheel_t >= 0.0:
			var k := 1.0 - clampf(_wheel_t / WHEEL_TIME, 0.0, 1.0)
			var p := home.lerp(land, k)
			p.y = lerpf(home.y, land.y, k * k) + sin(k * PI) * 3.0        # 拋物線：先往上甩一下，再越掉越快
			sn.global_position = p
		else:
			sn.global_position = land
	if _rock:
		var y: float = world.height_at(_rock_pos.x, _rock_pos.y) + ROCK_R * 0.85
		_rock.global_position = Vector3(_rock_pos.x, y, _rock_pos.y)
		var axis := Vector3.UP.cross(_rock_dir).normalized()
		_rock.global_basis = Basis(axis, _rock_spin) if axis.length() > 0.5 else Basis.IDENTITY

## 拿著風、準心指到吹得動的東西（滾石、風車、枯樹）的時候，那個東西變白，讓玩家知道現在吹下去會有反應
func _update_highlights_aim() -> void:
	if not world.has_method("set_highlight"):
		return
	var p := _aim_p()
	# 準備階段（還沒按 Enter）也會變白，先看得出哪些東西可以互動
	var can: bool = not _leaving and selected >= 0 and selected < items.size() and items[selected].id == "wind"
	world.set_highlight(_rock, can and not _rock_rolling and Vector2(p.x, p.z).distance_to(_rock_pos) <= ROCK_GUST)
	world.set_highlight(world.windmill_node(), can and not _mill_gone and flat_dist(p, world.windmill_pos()) <= MILL_GUST)
	world.set_highlight(world.dead_tree_node(), can and world.tree_in_reach(p))

## 晚上會閃藍綠色的光的東西：還能互動的才閃
func _night_targets() -> String:
	if world.tree_struck() and not world.bridge_ready():
		_mark_night(world.dead_tree_pos(), "枯樹")
		return "點一下枯樹搭橋"
	if not _rock_rolling:
		_mark_night(_rock.global_position, "滾石")
	if not _mill_gone:
		_mark_night(world.windmill_pos() + Vector3.UP * 4.0, "風車")
	return "風　點一下標記處就能起風"

func _glow_nodes() -> Array:
	return [
		[_rock, not _rock_rolling],
		[world.windmill_node(), not _mill_gone],
		[world.dead_tree_node(), world.tree_struck() and not world.bridge_ready()],      # 被雷劈過之後才亮
	]

## 準心指著吹得動的東西（會變白的那幾樣）的時候，就算視線上有人也照樣可以吹
func _aim_on_interactive() -> bool:
	if super():
		return true
	if _held_id() != "wind":
		return false
	var p := _aim_p()
	return (not _rock_rolling and Vector2(p.x, p.z).distance_to(_rock_pos) <= ROCK_GUST) \
		or (not _mill_gone and flat_dist(p, world.windmill_pos()) <= MILL_GUST) \
		or (world.tree_in_reach(p))

## 可以用風吹的三樣東西（準心指在它們身上就算指到）
func _aim_targets() -> Array:
	var out: Array = []
	if not _rock_rolling:
		out.append({"pos": Vector3(_rock_pos.x, world.height_at(_rock_pos.x, _rock_pos.y), _rock_pos.y), "h": ROCK_R * 2.0, "r": ROCK_R + 0.6})
	if not _mill_gone:
		out.append({"pos": world.windmill_pos(), "h": 7.2 * world.MILL_SCALE, "r": 3.0})
	if world.tree_struck() and not world.bridge_ready():
		out.append({"pos": world.dead_tree_pos(), "h": 11.0, "r": 2.6})
	return out

## 樹被雷劈開、還沒倒：告訴玩家下一步，樹上面掛一個箭頭，做到之前一直都在
func _todo_after_win() -> String:
	var on: bool = _bolt_done and _won() and world.tree_in_reach(world.dead_tree_pos())
	if on and _tree_mark == null:
		_tree_mark = MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.75
		cone.bottom_radius = 0.0
		cone.height = 1.3
		_tree_mark.mesh = cone
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.76, 0.12)
		m.no_depth_test = true
		m.disable_fog = true
		m.render_priority = 20
		_tree_mark.material_override = m
		_tree_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(_tree_mark)
	if _tree_mark:
		_tree_mark.visible = on
		if on:
			_tree_mark.global_position = world.dead_tree_pos() + Vector3(0.0, 5.0 + 0.4 * sin(Time.get_ticks_msec() * 0.005), 0.0)
	return BOLT_HINT if on else ""

var _tree_mark: MeshInstance3D

func _show_bolt_hint() -> void:
	if _hint_label == null:
		return
	_hint_label.text = BOLT_HINT
	_hint_t = BOLT_HINT_TIME
