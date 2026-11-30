extends "res://scripts/world/arena_world.gd"
## 森林場地的共用外觀：地面（小路畫在地形上）、可砍的樹、木屋、小紅帽、林子裡的花草石頭。
## 每一小關覆寫 _layout_level()（範圍、出生點、小路）和 _dress()（要種什麼）。
## 看得到的東西都是本組用 Blender 做的模型（assets/blender/，腳本在 src/build_forest_props.py），
## 營地道具、柵欄、路標沿用 Kenney 的 CC0 模型（assets/kenney_*）。

var trees: Array = []          # {pos, node, rest, block, radius, alive, fall}
var has_house := false
var house_center := Vector2.ZERO
var house_half_x := 3.0
var house_half_z := 2.55
var door_half := 1.2
var house_clear := 6.5         # 木屋周圍這段不種樹
var escape_point := Vector3(0, 0, 4.4)

func _configure() -> void:
	hill_amount = 0.12
	forest_band = 3.5
	grass_count = 560
	ground_a = Color(0.34, 0.52, 0.22)
	ground_b = Color(0.26, 0.42, 0.16)
	dirt_color = Color(0.42, 0.30, 0.16)
	tree_green = Color(0.16, 0.30, 0.13)
	_layout_level()

## 小關覆寫：遊玩範圍、鏡頭、牆、小路（trail）
func _layout_level() -> void:
	pass

## 灰色混凝土牆不畫，木屋自己畫。擋路仍靠 wall_segments。
func _build_fence_visuals() -> void:
	pass

func _build_extra() -> void:
	_dress()
	forest_wall()
	ferns(int((play_max.x - play_min.x) * (play_max.y - play_min.y) * 0.05))
	mossy_rocks()
	trail_pebbles()
	ground_detail()
	ambient_motes()
	_setup_look()

## 共用場地外圈那一圈（有圓傘樹冠、淡色團塊）不要：換成下面自己的樹牆，畫法統一
func _build_arena_forest() -> void:
	pass

# ---------------------------------------------------------------- 本組做的模型（Blender）
# 顏色畫在頂點色上，一律用 shaders/forest_prop.gdshader（卡通光影，跟共用的 toon_color 同一套明暗）。
# 一大堆一樣的小東西用 MultiMesh：一種模型一次繪製。
const FM := "res://levels/forest/assets/blender/"
const PROP_SHADER := preload("res://levels/forest/shaders/forest_prop.gdshader")
static var _mesh_cache := {}

## glb 裡的網格（同一個檔案整個遊戲只載入一次）
func fmesh(model: String) -> Mesh:
	if _mesh_cache.has(model):
		return _mesh_cache[model]
	var m: Mesh = null
	var ps := load(FM + model + ".glb") as PackedScene
	if ps:
		var n := ps.instantiate()
		var mis := n.find_children("*", "MeshInstance3D", true, false)
		if not mis.is_empty():
			m = (mis[0] as MeshInstance3D).mesh
		n.free()
	if m == null:
		push_warning("找不到模型：" + model)
	_mesh_cache[model] = m
	return m

var _pmats := {}
## 模型材質（同一個 key 共用一份）。opts 是著色器參數（sway、fade_near、fade_far、base_h、base_shade…）
func pmat(key: String, tint := Color.WHITE, opts := {}) -> ShaderMaterial:
	if _pmats.has(key):
		return _pmats[key]
	var m := ShaderMaterial.new()
	m.shader = PROP_SHADER
	m.set_shader_parameter("tint", tint)
	for k in opts:
		m.set_shader_parameter(k, opts[k])
	_pmats[key] = m
	return m

## 窗子、燈籠：會發光（天越暗越亮，見 set_look）
var glow_mat: ShaderMaterial
func _glow() -> ShaderMaterial:
	if glow_mat == null:
		glow_mat = pmat("glow", Color.WHITE, {"emission_c": Color(1.0, 0.85, 0.6), "emission_k": 0.3, "base_shade": 0.0})
	return glow_mat

## 擺一個模型（一個 MeshInstance3D）。mat 給 null 就用一般材質；glow 的面自動換成發光材質
func fmodel(parent: Node3D, model: String, pos: Vector3, yaw := 0.0, scale := 1.0, mat: Material = null) -> MeshInstance3D:
	var mesh := fmesh(model)
	if mesh == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation.y = yaw
	mi.scale = Vector3.ONE * scale
	var base: Material = mat if mat else pmat("solid")
	for i in mesh.get_surface_count():
		var src := mesh.surface_get_material(i)
		if src and String(src.resource_name).begins_with("glow"):
			mi.set_surface_override_material(i, _glow())
		else:
			mi.set_surface_override_material(i, base)
	parent.add_child(mi)
	return mi

## 同一種模型擺很多個：一個 MultiMesh（每一個可以有自己的顏色，會乘上模型的頂點色）
func fscatter(model: String, xfs: Array, cols: Array, mat: Material, shadow := false, nm := "") -> MultiMeshInstance3D:
	var mesh := fmesh(model)
	if mesh == null or xfs.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_color(i, cols[i] if i < cols.size() else Color.WHITE)
	var mi := MultiMeshInstance3D.new()
	mi.name = nm if nm != "" else model
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

## 站在地上的一個擺法（位置、朝向、大小）
func _on_ground(x: float, z: float, yaw: float, sc: float, sink := 0.03) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(x, height_at(x, z) - sink, z))

# ---------------------------------------------------------------- 地面：小路、踩禿的空地、林子邊的落葉地
# 直接畫在地形的頂點色上（共用的 terrain.gdshader：r = 砂土、g = 深色土），不另外擺東西，邊緣是軟的、不是一塊一塊。
var trail: Array = []                    # 小路：一串點（世界座標 x, z），小關在 _layout_level() 設
var trail_half := 0.85                   # 小路半寬
var worn: Array = []                     # 踩禿的空地：[[Vector2 中心, 半徑], ...]
var path_color := Color(0.58, 0.48, 0.35)
var floor_color := Color(0.20, 0.28, 0.12)   # 樹下的落葉地、苔蘚
var _trail_box := Rect2()

func _tweak_terrain_material(mat: ShaderMaterial) -> void:
	super(mat)
	mat.set_shader_parameter("sand_c", path_color)
	mat.set_shader_parameter("dirt_c", floor_color)

## 地形顏色權重（x, z 是佈局座標，乘 LAYOUT_SCALE 才是世界座標）：r = 小路／空地、g = 林下、b = 陡坡
func _terrain_weights(x: float, z: float, nrm: Vector3) -> Color:
	var p := Vector2(x, z) * LAYOUT_SCALE
	var steep := sstep(0.35, 0.7, 1.0 - nrm.y)
	# 遊玩範圍的邊上往外越來越像林下（暗、偏褐），裡面零星幾塊深色的草
	var edge := minf(minf(p.x - play_min.x, play_max.x - p.x), minf(p.y - play_min.y, play_max.y - p.y))
	if edge < -8.0:
		return Color(0.0, 0.9, steep, 1.0)
	var wob := _detail.get_noise_2d(x * 1.7, z * 1.7)
	var under := 1.0 - sstep(-0.5, 3.0, edge + wob * 0.8)
	var patch := sstep(0.28, 0.6, _noise.get_noise_2d(x * 1.9 + 11.0, z * 1.9)) * 0.6
	var path := 0.0
	if _trail_box.size == Vector2.ZERO:
		_trail_box = _make_trail_box()
	if _trail_box.has_point(p):
		for i in trail.size() - 1:
			var d := _seg_dist(p, trail[i], trail[i + 1])
			path = maxf(path, 1.0 - sstep(trail_half * 0.7, trail_half * 1.25, d + wob * 0.28))
		for w in worn:
			var r: float = w[1]
			var d2 := p.distance_to(w[0])
			path = maxf(path, (1.0 - sstep(r * 0.55, r * 1.1, d2 + wob * 0.7)) * 0.8)
	return Color(path, maxf(under * 0.9, patch) * (1.0 - path), steep, 1.0)

func _make_trail_box() -> Rect2:
	var pts: Array[Vector2] = []
	for q in trail:
		pts.append(q)
	for w in worn:
		var c: Vector2 = w[0]
		var r: float = w[1]
		pts.append(c - Vector2(r, r))
		pts.append(c + Vector2(r, r))
	if pts.is_empty():
		return Rect2(Vector2(1e5, 1e5), Vector2(0.01, 0.01))
	var box := Rect2(pts[0], Vector2.ZERO)
	for v in pts:
		box = box.expand(v)
	return box.grow(trail_half * 2.0 + 1.0)

## 在不在小路或空地上（草、花、石頭不要長在上面）
func on_trail(x: float, z: float, pad := 0.0) -> bool:
	var p := Vector2(x, z)
	for i in trail.size() - 1:
		if _seg_dist(p, trail[i], trail[i + 1]) < trail_half + pad:
			return true
	for w in worn:
		if p.distance_to(w[0]) < float(w[1]) * 0.8 + pad:
			return true
	return false

## 小路兩邊零星的小石子
func trail_pebbles() -> void:
	if trail.size() < 2:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed + 5
	var xfs: Array = []
	var cols: Array = []
	for i in trail.size() - 1:
		var a: Vector2 = trail[i]
		var b: Vector2 = trail[i + 1]
		var side := (b - a).normalized().orthogonal()
		for k in int(a.distance_to(b) * 1.1):
			var q := a.lerp(b, rng.randf()) + side * (trail_half + rng.randf_range(0.0, 0.45)) * (1.0 if rng.randf() < 0.5 else -1.0)
			if play_dist(q.x, q.y) > 3.0:
				continue
			xfs.append(_on_ground(q.x, q.y, rng.randf() * TAU, rng.randf_range(0.8, 1.5), 0.02))
			cols.append(Color.WHITE * rng.randf_range(0.85, 1.05))
	fscatter("pebbles", xfs, cols, pmat("solid"), false, "Pebbles")

## 共用的草（arena_world.gd 的 _build_arena_grass）照抄，只多一條：小路、空地、屋子裡不長草
func _build_arena_grass() -> void:
	var spots: Array[Vector3] = []
	for o in obstacles:
		var c: Vector2 = o[0]
		var r: float = o[1]
		for k in int(r * 14):
			var ang := _rng.randf() * TAU
			var p := c + Vector2(cos(ang), sin(ang)) * r * _rng.randf_range(0.85, 1.25)
			spots.append(Vector3(p.x, p.y, _rng.randf_range(0.9, 1.4)))
	for k in grass_count:
		var p := Vector2(_rng.randf_range(play_min.x - 6.0, play_max.x + 6.0), _rng.randf_range(play_min.y - 6.0, play_max.y + 6.0))
		if play_dist(p.x, p.y) > 0.5 or in_water(p.x, p.y):
			continue
		spots.append(Vector3(p.x, p.y, _rng.randf_range(0.7, 1.15)))
	var xfs: Array[Transform3D] = []
	var cols: Array[Color] = []
	for k in spots.size():
		var sp := spots[k]
		var s := sp.z * 0.8
		var bb := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.8, 1.2), s))
		var v := _rng.randf_range(0.85, 1.05)
		var col := Color(0.62 * v, 0.95 * v, 0.5 * v) if _rng.randf() < 0.55 else Color(v, v, v * 0.95)
		if on_trail(sp.x, sp.y, -0.15) or in_house(sp.x, sp.y):
			continue
		xfs.append(Transform3D(bb, Vector3(sp.x, height_at(sp.x, sp.y) - 0.04, sp.y)))
		cols.append(col)
	if xfs.is_empty():
		return
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/grass.gdshader")
	_spawn_grass_chunks(xfs, cols, gm)

# ---------------------------------------------------------------- 樹牆、花草、石頭

## 遊玩範圍外面緊貼著的幾排樹（只是外觀，不擋路、不能砍）：讓場地看起來是林子裡的一塊空地，不是一片草原。
## 針葉樹三種（大、矮、細高）為主，夾幾棵闊葉樹。同一種樹用一個 MultiMesh 畫完；靠場地的兩排會投影，後面幾排不投影。
func forest_wall() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed + 500
	var pool := ["pine_a", "pine_a", "pine_c", "pine_b", "pine_a", "round_a", "pine_c", "pine_b", "round_b", "pine_a"]
	var x0 := play_min.x - 0.2
	var x1 := play_max.x + 0.2
	var z0 := play_min.y - 0.2
	var z1 := play_max.y + 0.2
	var groups := {}         # "模型|投影" → [xfs, cols]
	for row in 5:
		var off := 1.2 + 2.2 * float(row)
		var step := 2.3 + 0.2 * float(row)
		var pts: Array[Vector2] = []
		var x := x0 - off
		while x <= x1 + off:
			pts.append(Vector2(x, z0 - off))
			pts.append(Vector2(x, z1 + off + 4.5))       # 南邊（鏡頭那一側）退到鏡頭後面，不要擋住視線
			x += step
		var z := z0 - off
		while z <= z1 + off:
			pts.append(Vector2(x0 - off, z))
			pts.append(Vector2(x1 + off, z))
			z += step
		for p in pts:
			var q := p + Vector2(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.7, 0.7))
			var model: String = pool[rng.randi() % pool.size()]
			var sc := rng.randf_range(2.0, 2.9) * (0.9 if model.begins_with("round") else 1.0)
			var key := "%s|%d" % [model, 1 if row < 2 else 0]
			if not groups.has(key):
				groups[key] = [[], []]
			groups[key][0].append(_on_ground(q.x, q.y, rng.randf() * TAU, sc, 0.1))
			var v := rng.randf_range(0.86, 1.06)
			groups[key][1].append(Color(v, v * rng.randf_range(0.97, 1.03), v))
	var mat := pmat("wall_tree", tree_tint * 0.92, {"sway": 0.008, "fade_near": 0.9, "fade_far": 3.2, "base_h": 0.6})
	var keys := groups.keys()
	keys.sort()
	for key in keys:
		var parts := String(key).split("|")
		fscatter(parts[0], groups[key][0], groups[key][1], mat, parts[1] == "1", "Wall_%s_%s" % [parts[0], parts[1]])

## 蕨類：大多種在樹腳附近，零星幾叢在空地上
func ferns(n: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed + 610
	var xfs: Array = []
	var cols: Array = []
	var guard := 0
	while xfs.size() < n and guard < n * 8:
		guard += 1
		var x := rng.randf_range(play_min.x + 0.5, play_max.x - 0.5)
		var z := rng.randf_range(play_min.y + 0.5, play_max.y - 0.5)
		if has_house and Vector2(x, z).distance_to(house_center) < house_half_x + 0.8:
			continue
		if on_trail(x, z, 0.2) or _wet(x, z, 0.3):
			continue
		if not _near_tree(x, z, 1.8) and rng.randf() > 0.25:
			continue
		xfs.append(_on_ground(x, z, rng.randf() * TAU, rng.randf_range(1.0, 1.6), 0.02))
		var v := rng.randf_range(0.85, 1.08)
		cols.append(Color(v * rng.randf_range(0.9, 1.05), v, v * 0.95))
	fscatter("fern", xfs, cols, pmat("fern", Color.WHITE, {"sway": 0.12, "base_h": 0.25, "base_shade": 0.3}), false, "Ferns")

## 長苔蘚的石頭（不擋路）
func mossy_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed + 720
	var want := int((play_max.x - play_min.x) * (play_max.y - play_min.y) / 55.0)
	var sets := {"rock_moss_a": [[], []], "rock_moss_b": [[], []]}
	var placed := 0
	var guard := 0
	while placed < want and guard < 300:
		guard += 1
		var x := rng.randf_range(play_min.x + 1.0, play_max.x - 1.0)
		var z := rng.randf_range(play_min.y + 1.0, play_max.y - 1.0)
		if has_house and Vector2(x, z).distance_to(house_center) < house_clear:
			continue
		if _near_tree(x, z, 1.4) or _spawn_clear(x, z) or Vector2(x, z).distance_to(Vector2(hero_start.x, hero_start.z)) < 3.2:
			continue
		if on_trail(x, z, 0.3) or _wet(x, z, 0.8):
			continue
		var model := "rock_moss_a" if rng.randf() < 0.55 else "rock_moss_b"
		sets[model][0].append(_on_ground(x, z, rng.randf() * TAU, rng.randf_range(0.8, 1.4), 0.05))
		sets[model][1].append(Color.WHITE * rng.randf_range(0.9, 1.05))
		placed += 1
	for model in sets:
		fscatter(model, sets[model][0], sets[model][1], pmat("solid"), true)

## 出生點、敵人站的地方附近不放（小關設 spawn_keep）
var spawn_keep: Array = []
func _spawn_clear(x: float, z: float) -> bool:
	for p in spawn_keep:
		if Vector2(x, z).distance_to(Vector2(p.x, p.z)) < 2.2:
			return true
	return false

## 地上的小東西：野花（三種，小關用 flower_kinds 挑）、落葉。都是 MultiMesh，幾百個也不花什麼。
var flower_kinds: Array = ["flowers_white", "flowers_yellow", "flowers_purple"]
var detail_leaves: Array = [Color(0.8, 0.5, 0.15), Color(0.6, 0.3, 0.12)]
var detail_count := 1.0

func ground_detail() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed + 301
	var area := (play_max.x - play_min.x) * (play_max.y - play_min.y)
	_scatter_mm(rng, BoxMesh.new(), int(area * 0.1 * detail_count), detail_leaves, Vector3(0.15, 0.015, 0.11), 0.0)
	var sets := {}
	for k in flower_kinds:
		sets[k] = [[], []]
	var n := int(area * 0.045 * detail_count)
	var guard := 0
	var placed := 0
	while placed < n and guard < n * 6 and not flower_kinds.is_empty():
		guard += 1
		var x := rng.randf_range(play_min.x + 0.6, play_max.x - 0.6)
		var z := rng.randf_range(play_min.y + 0.6, play_max.y - 0.6)
		if (has_house and Vector2(x, z).distance_to(house_center) < house_half_x + 0.8) or _near_tree(x, z, 0.6):
			continue
		if on_trail(x, z, 0.1) or _wet(x, z, 0.2):
			continue
		var kind: String = flower_kinds[rng.randi() % flower_kinds.size()]
		sets[kind][0].append(_on_ground(x, z, rng.randf() * TAU, rng.randf_range(1.0, 1.6), 0.0))
		sets[kind][1].append(Color.WHITE * rng.randf_range(0.92, 1.05))
		placed += 1
	var fm := pmat("flower", Color.WHITE, {"sway": 0.6, "base_h": 0.15, "base_shade": 0.3})
	for k in sets:
		fscatter(k, sets[k][0], sets[k][1], fm, false)

## 落葉（很小的扁片，用 MultiMesh）
func _scatter_mm(rng: RandomNumberGenerator, mesh: Mesh, n: int, cols: Array, size: Vector3, lift: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	var xfs: Array[Transform3D] = []
	var cs: Array[Color] = []
	var guard := 0
	while xfs.size() < n and guard < n * 6:
		guard += 1
		var x := rng.randf_range(play_min.x + 0.6, play_max.x - 0.6)
		var z := rng.randf_range(play_min.y + 0.6, play_max.y - 0.6)
		if has_house and Vector2(x, z).distance_to(house_center) < house_half_x + 0.8:
			continue
		if _near_tree(x, z, 0.5):
			continue
		var sc := rng.randf_range(0.7, 1.4)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(size * sc * Vector3(rng.randf_range(0.65, 1.35), 1.0, rng.randf_range(0.65, 1.35)))
		xfs.append(Transform3D(b, Vector3(x, height_at(x, z) + size.y * 0.5 + lift, z)))
		cs.append((cols[rng.randi() % cols.size()] as Color).lightened(rng.randf_range(-0.05, 0.1)))
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_color(i, cs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## 空氣裡慢慢飄的小光點（早晨花粉、午後塵埃、黃昏螢火蟲）。顏色與亮度由小關設。
var mote_color := Color(1.0, 0.95, 0.7)
var mote_glow := 1.2
var mote_count := 70

func ambient_motes() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var pt := CPUParticles3D.new()
	pt.name = "Motes"
	pt.amount = mote_count
	pt.lifetime = 7.0
	pt.preprocess = 7.0
	pt.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	var ext := Vector3((play_max.x - play_min.x) * 0.5, 1.6, (play_max.y - play_min.y) * 0.5)
	pt.emission_box_extents = ext
	pt.position = Vector3((play_min.x + play_max.x) * 0.5, 2.2, (play_min.y + play_max.y) * 0.5)
	pt.direction = Vector3(0.3, 0.4, 0.1)
	pt.spread = 180.0
	pt.initial_velocity_min = 0.15
	pt.initial_velocity_max = 0.5
	pt.gravity = Vector3(0, 0.02, 0)
	pt.scale_amount_min = 0.1
	pt.scale_amount_max = 0.2
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 6
	sm.rings = 3
	pt.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = mote_color
	m.emission_enabled = true
	m.emission = mote_color
	m.emission_energy_multiplier = mote_glow
	pt.material_override = m
	pt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pt)

## 池塘邊的蘆葦、水面上的睡蓮
func pond_life(center: Vector2, r: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed + 77
	var xfs: Array = []
	var cols: Array = []
	for k in 26:
		var a := rng.randf() * TAU
		var d := r + rng.randf_range(-0.5, 0.6)
		var x := center.x + cos(a) * d
		var z := center.y + sin(a) * d
		xfs.append(_on_ground(x, z, rng.randf() * TAU, rng.randf_range(1.0, 1.6), 0.05))
		cols.append(Color.WHITE * rng.randf_range(0.9, 1.05))
	fscatter("reeds", xfs, cols, pmat("reeds", Color.WHITE, {"sway": 0.05, "base_h": 0.4}), false, "Reeds")
	var pads: Array = []
	var pcols: Array = []
	var flw: Array = []
	for k in 14:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.3, r * 0.78)
		var x := center.x + cos(a) * d
		var z := center.y + sin(a) * d
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.9, 1.5)), Vector3(x, water_y + 0.01, z))
		if k % 4 == 0:
			flw.append(xf)
		else:
			pads.append(xf)
			pcols.append(Color.WHITE * rng.randf_range(0.85, 1.05))
	var lm := pmat("lily", Color.WHITE, {"base_shade": 0.0})
	fscatter("lily_pad", pads, pcols, lm, false, "LilyPads")
	fscatter("lily_flower", flw, [], lm, false, "LilyFlowers")

## 共用的水池把水面放在「池邊往內三成半徑的地面再低 0.6」：池子半徑 3 公尺左右時，那裡已經是池底，
## 整片水面埋在地底下看不到（第二關的池塘一直只是一個綠色的坑）。這裡改成貼齊「池邊往內 0.35 公尺」一圈地面的最低點，
## 水面邊緣被岸邊的地形蓋住，看起來就是一圈自然的岸。只是外觀：在不在水裡照舊由 in_water() 判斷。
func _build_ponds() -> void:
	super()
	for p in ponds:
		var c: Vector2 = p.center
		var r: float = p.r
		var wy := INF
		for k in 12:
			var a := TAU * float(k) / 12.0
			wy = minf(wy, height_at(c.x + cos(a) * (r - 0.35), c.y + sin(a) * (r - 0.35)))
		water_y = wy - 0.04
	for ch in get_children():
		if String(ch.name).begins_with("Pond") and ch is MeshInstance3D:
			(ch as MeshInstance3D).position.y = water_y

## 池塘岸邊一圈石頭
func pond_stones(center: Vector2, r: float, n: int) -> void:
	var xfs: Array = []
	var cols: Array = []
	for k in n:
		var a := TAU * float(k) / float(n) + 0.3
		xfs.append(_on_ground(center.x + cos(a) * r, center.y + sin(a) * r, a * 2.0, 0.7 + 0.25 * float(k % 3), 0.08))
		cols.append(Color.WHITE * (0.9 + 0.05 * float(k % 3)))
	fscatter("rock_moss_b", xfs, cols, pmat("solid"), true, "PondStones")

# ---------------------------------------------------------------- 天色
## 每一小關一個時段：第一關早晨、第二關午後、第三關黃昏（第三關會隨著小紅帽的計時慢慢變暗）。
## 小關在 _layout_level() 設 look（和 look2，有的話 set_look(k) 會在兩者之間漸變）。
## 只改這個場景自己的 WorldEnvironment（先 duplicate，不會影響到別的關卡）。
var look := {}
var look2 := {}
var _env: Environment
var _sky_mat: ShaderMaterial
var _sun: DirectionalLight3D
var _lamp: OmniLight3D

func _setup_look() -> void:
	var main := get_parent()
	if main == null or look.is_empty():
		return
	var we := main.get_node_or_null("WorldEnvironment") as WorldEnvironment
	_sun = main.get_node_or_null("Sun") as DirectionalLight3D
	if we and we.environment:
		_env = we.environment.duplicate(true)
		we.environment = _env
		if _env.sky:
			_sky_mat = _env.sky.sky_material as ShaderMaterial
	_lamp = get_node_or_null("House/Lamp") as OmniLight3D
	set_look(0.0)

func _lk(key: String, k: float) -> Variant:
	var a = look.get(key)
	var b = look2.get(key, a)
	if a == null:
		return null
	return lerp(a, b, k)

func set_look(k: float) -> void:
	k = clampf(k, 0.0, 1.0)
	if _env:
		var amb = _lk("ambient", k)
		if amb != null:
			_env.ambient_light_color = amb
		var fog = _lk("fog", k)
		if fog != null:
			_env.fog_light_color = fog
		var fd = _lk("fog_density", k)
		if fd != null:
			_env.fog_density = fd
	if _sky_mat:
		var top = _lk("sky_top", k)
		if top != null:
			_sky_mat.set_shader_parameter("top_color", Vector3(top.r, top.g, top.b))
		var hor = _lk("sky_hor", k)
		if hor != null:
			_sky_mat.set_shader_parameter("horizon_color", Vector3(hor.r, hor.g, hor.b))
	if _sun:
		var sc = _lk("sun_color", k)
		if sc != null:
			_sun.light_color = sc
		var se = _lk("sun_energy", k)
		if se != null:
			_sun.light_energy = se
		var sr = _lk("sun_rot", k)
		if sr != null:
			_sun.rotation = sr
	if _lamp:
		_lamp.light_energy = lerpf(0.4, 6.0, k)
		_lamp.omni_range = lerpf(7.0, 11.0, k)
	if glow_mat:
		glow_mat.set_shader_parameter("emission_k", lerpf(0.3, 2.2, k * k))

## 小關覆寫：種樹、蓋房子
func _dress() -> void:
	pass

func in_house(x: float, z: float) -> bool:
	if not has_house:
		return false
	var lx := x - house_center.x
	var lz := z - house_center.y
	var room := absf(lx) < house_half_x - 0.15 and absf(lz) < house_half_z - 0.05
	# 門開在 +Z。站在門檻上也算進了屋子，家豪才救得到小紅帽。
	var porch := absf(lx) < door_half + 0.45 and lz > house_half_z - 0.55 and lz < house_half_z + 1.25
	return room or porch

## 繞過木屋的路：直線被牆擋住時，回傳下一個要先走去的點。
## 共用的「繞牆」只看擋住的那一面牆、往近的那一端走，走到屋角會被另一面牆推回去，卡在屋角來回抖。
## 這裡用屋子四個外角＋門口內外兩點做一張小地圖，找最短路（每一格都重算，結果穩定，不會來回跳）。
const ROUTE_PAD := 0.9          # 外角離牆多遠
func route_point(from: Vector3, to: Vector3) -> Vector3:
	if not has_house or _route_clear(Vector2(from.x, from.z), Vector2(to.x, to.z)):
		return to
	var c := house_center
	var ex := house_half_x + ROUTE_PAD
	var ez := house_half_z + ROUTE_PAD
	var nodes: Array = [Vector2(from.x, from.z), Vector2(to.x, to.z),
		c + Vector2(-ex, -ez), c + Vector2(ex, -ez), c + Vector2(ex, ez), c + Vector2(-ex, ez),
		c + Vector2(0, house_half_z + 1.0), c + Vector2(0, house_half_z - 0.9)]
	var n := nodes.size()
	var dist: Array = []
	var prev: Array = []
	var done: Array = []
	for i in n:
		dist.append(INF)
		prev.append(-1)
		done.append(false)
	dist[0] = 0.0
	for _k in n:
		var u := -1
		for i in n:
			if not done[i] and (u < 0 or dist[i] < dist[u]):
				u = i
		if u < 0 or dist[u] == INF:
			break
		done[u] = true
		if u == 1:
			break
		for v in n:
			if done[v] or v == u:
				continue
			var a: Vector2 = nodes[u]
			var b: Vector2 = nodes[v]
			if not _route_clear(a, b):
				continue
			var nd: float = dist[u] + a.distance_to(b)
			if nd < dist[v]:
				dist[v] = nd
				prev[v] = u
	if prev[1] < 0:
		return to                    # 找不到路：照舊直直走
	var step := 1
	while prev[step] != 0:
		step = prev[step]
	var p: Vector2 = nodes[step]
	return Vector3(p.x, to.y, p.y)

## a→b 有沒有穿過木屋的牆（牆兩端多算 0.3，跟共用的繞牆判斷一樣）
func _route_clear(a: Vector2, b: Vector2) -> bool:
	for seg in wall_segments:
		var s0: Vector2 = seg[0]
		var s1: Vector2 = seg[1]
		var d := (s1 - s0).normalized()
		if Geometry2D.segment_intersects_segment(a, b, s0 - d * 0.3, s1 + d * 0.3) != null:
			return false
	return true

## 狼外婆不准走出木屋
func clamp_house(p: Vector3) -> Vector3:
	var x := clampf(p.x, house_center.x - house_half_x + 0.55, house_center.x + house_half_x - 0.55)
	var z := clampf(p.z, house_center.y - house_half_z + 0.55, house_center.y + house_half_z - 0.5)
	return Vector3(x, p.y, z)

func house_walls() -> Array:
	var c := house_center
	var x0 := c.x - house_half_x
	var x1 := c.x + house_half_x
	var z0 := c.y - house_half_z
	var z1 := c.y + house_half_z
	var g := door_half
	# 門開在 +Z（朝家豪來的方向）
	return [
		[Vector2(x0, z0), Vector2(x0, z1)],
		[Vector2(x1, z0), Vector2(x1, z1)],
		[Vector2(x0, z0), Vector2(x1, z0)],
		[Vector2(x0, z1), Vector2(c.x - g, z1)],
		[Vector2(c.x + g, z1), Vector2(x1, z1)],
	]

const K_CASTLE := "res://levels/forest/assets/kenney_castle/"
const K_SURV := "res://levels/forest/assets/kenney_survival/"
const K_PLAT := "res://levels/forest/assets/kenney_platformer/"

## 樹：本組做的針葉樹（大的 pine_a、矮的 pine_b）。
## 結構跟舊的一樣（第 0 個孩子是樹幹、"Crown" 是樹冠），戰局腳本靠這個結構做倒樹、燒焦：
## 整棵模型放在 Crown 底下（著火時整棵一起變焦黑、縮小）；第 0 個孩子只是空的樹幹節點，真正的高度記在 meta "h"。
## 材質用 material_override（燒焦時戰局換成焦黑色，澆熄再換回來）。
func add_tree(x: float, z: float, spacing: float, avoid: Array, corridor: Dictionary) -> bool:
	if _tree_blocked(x, z, spacing, avoid, corridor):
		return false
	var y := height_at(x, z)
	var n := Node3D.new()
	n.name = "Tree%d" % trees.size()
	n.position = Vector3(x, y, z)
	add_child(n)
	var roll := absf(sin(x * 3.7 + z * 1.3))
	var big := roll > 0.38
	var sc := (1.55 + 0.55 * absf(sin(x * 1.7 + z * 0.8))) if big else (1.9 + 0.4 * absf(sin(z * 2.9)))
	var h := (1.85 if big else 1.35) * sc
	var trunk := Node3D.new()
	trunk.name = "Trunk"
	n.add_child(trunk)
	var crown := Node3D.new()
	crown.name = "Crown"
	n.add_child(crown)
	var mesh := fmesh("pine_a" if big else "pine_b")
	if mesh:
		var m := MeshInstance3D.new()
		m.mesh = mesh
		m.scale = Vector3.ONE * sc
		m.position.y = -0.05
		m.rotation.y = fmod(x * 5.1 + z * 2.3, TAU)
		m.material_override = _tree_mat()
		crown.add_child(m)
	n.set_meta("h", h)
	var spot := [Vector2(x, z), 0.42]
	obstacles.append(spot)
	trees.append({
		"pos": Vector3(x, y, z), "node": n, "rest": n.position, "block": spot,
		"radius": 0.42, "alive": true, "fall": 0.0,
	})
	return true

var tree_tint := Color(1.0, 1.0, 1.0)      # 小關在 _layout_level 設：每一關樹的顏色跟著時段變

## 場內的樹（可以砍、會燒）：鏡頭貼近時用抖色漸隱，不會一棵樹擋掉半個畫面；風吹會輕輕晃
func _tree_mat() -> ShaderMaterial:
	return pmat("tree", tree_tint, {"sway": 0.006, "fade_near": 0.9, "fade_far": 3.2, "base_h": 0.6})

## 擺一個 Kenney 模型（不擋路，除非給 block）。path 是 K_SURV / K_CASTLE / K_PLAT 底下的檔名
func prop(path: String, x: float, z: float, yaw := 0.0, scale := 1.0, block := 0.0) -> Node3D:
	return place_model(self, path, Vector3(x, 0, z), yaw, scale, block)

## 營地：帳篷、營火、柴堆、木桶、木箱（中心 c）
func camp(c: Vector2, yaw := 0.0) -> void:
	var r := Basis(Vector3.UP, yaw)
	var at := func(v: Vector3) -> Vector2:
		var w: Vector3 = r * v
		return Vector2(c.x + w.x, c.y + w.z)
	var t: Vector2 = at.call(Vector3(-1.6, 0, 0.0))
	prop(K_SURV + "tent.glb", t.x, t.y, yaw + 0.4, 2.4, 1.5)
	var f: Vector2 = at.call(Vector3(1.0, 0, 0.9))
	prop(K_SURV + "campfire-pit.glb", f.x, f.y, 0.0, 2.0, 0.6)
	var w: Vector2 = at.call(Vector3(0.9, 0, -1.4))
	prop(K_SURV + "resource-wood.glb", w.x, w.y, yaw + 0.7, 2.2, 0.8)
	var b: Vector2 = at.call(Vector3(-0.6, 0, 1.9))
	prop(K_SURV + "barrel.glb", b.x, b.y, 0.0, 2.0, 0.45)
	var bx: Vector2 = at.call(Vector3(2.0, 0, -0.2))
	prop(K_SURV + "box.glb", bx.x, bx.y, yaw - 0.5, 2.0, 0.5)

## 樹墩（砍完留下來的）和橫躺的原木，純裝飾
func stumps(pts: Array) -> void:
	var xfs: Array = []
	for p in pts:
		var v: Vector2 = p
		xfs.append(_on_ground(v.x, v.y, fmod(v.x * 3.0, TAU), 1.15 + 0.15 * absf(sin(v.y * 2.1)), 0.04))
	fscatter("stump", xfs, [], pmat("solid"), true, "Stumps")

func logs(pts: Array) -> void:
	var xfs: Array = []
	for p in pts:
		var v: Vector3 = p       # x, z, yaw
		xfs.append(_on_ground(v.x, v.y, v.z, 1.3, 0.04))
	fscatter("log", xfs, [], pmat("solid"), true, "Logs")

## 石頭堆（擋路的大石頭）
func rocks(pts: Array) -> void:
	var xfs: Array = []
	for p in pts:
		var v: Vector3 = p       # x, z, scale
		xfs.append(_on_ground(v.x, v.y, fmod(v.x * 1.7 + v.y, TAU), v.z * 0.85, 0.08))
		obstacles.append([Vector2(v.x, v.y), 0.9 * v.z / 2.0])
	fscatter("rock_big", xfs, [], pmat("solid"), true, "Rocks")

## 一排矮木柵欄
func fence_row(a: Vector2, b: Vector2, step := 1.05) -> void:
	var len := a.distance_to(b)
	var n := maxi(int(len / step), 1)
	var yaw := atan2(b.x - a.x, b.y - a.y) + PI * 0.5
	for i in n:
		var q := a.lerp(b, (float(i) + 0.5) / float(n))
		prop(K_PLAT + "fence-rope.glb", q.x, q.y, yaw, 1.5)

func scatter_trees(count: int, spacing: float, avoid: Array, corridor: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed + 90
	var guard := 0
	while trees.size() < count and guard < 5000:
		guard += 1
		var x := rng.randf_range(play_min.x + 1.4, play_max.x - 1.4)
		var z := rng.randf_range(play_min.y + 1.4, play_max.y - 1.4)
		add_tree(x, z, spacing, avoid, corridor)
	if trees.size() < count:
		guard = 0
		while trees.size() < count and guard < 4000:
			guard += 1
			var x := rng.randf_range(play_min.x + 1.4, play_max.x - 1.4)
			var z := rng.randf_range(play_min.y + 1.4, play_max.y - 1.4)
			add_tree(x, z, spacing * 0.82, avoid, corridor)

## 繞著木屋種一圈，南邊留給回家豪的路
func ring_trees(radius: float, n: int, spacing: float, avoid: Array, corridor: Dictionary) -> void:
	for i in n:
		var a := TAU * float(i) / float(n)
		if absf(wrapf(a, -PI, PI)) < 0.62:
			continue
		add_tree(house_center.x + sin(a) * radius, house_center.y + cos(a) * radius * 0.92, spacing, avoid, corridor)

## 狼外婆的木屋：原木牆、木瓦屋頂、石頭煙囪、雙開的門（往外開）、會亮的窗、屋裡的床和圓桌（模型 cabin.glb）
## 尺寸跟 house_half_x / house_half_z / door_half 對齊（改這三個數字要重新跑 Blender 腳本）。
func build_house() -> void:
	has_house = true
	var y0 := height_at(house_center.x, house_center.y)
	var house := Node3D.new()
	house.name = "House"
	house.position = Vector3(house_center.x, y0 - 0.04, house_center.y)
	add_child(house)
	var cabin := fmodel(house, "cabin", Vector3.ZERO, 0.0, 1.0, pmat("cabin", Color.WHITE, {"base_h": 0.7, "base_shade": 0.2}))
	if cabin:
		cabin.name = "Cabin"
	# 屋裡的燈：天黑了窗子會亮起來（強度由 set_look 控制）
	var lamp := OmniLight3D.new()
	lamp.name = "Lamp"
	lamp.light_color = Color(1.0, 0.72, 0.4)
	lamp.light_energy = 0.5
	lamp.omni_range = 7.0
	lamp.position = Vector3(0, 1.7, 0.2)
	house.add_child(lamp)

## 小紅帽（模型 red_hood.glb）＋頭頂一個會發光的小標記，遠看也找得到她
func build_hood(pos: Vector3) -> void:
	var y := height_at(pos.x, pos.z)
	var n := Node3D.new()
	n.name = "RedHood"
	n.position = Vector3(pos.x, y, pos.z)
	n.rotation.y = PI   # 面向木屋裡面的狼外婆（-Z）
	add_child(n)
	fmodel(n, "red_hood", Vector3.ZERO, 0.0, 1.0, pmat("hood", Color.WHITE, {"base_h": 0.3, "base_shade": 0.12}))
	var mark := StandardMaterial3D.new()
	mark.albedo_color = Color(1.0, 0.9, 0.3)
	mark.emission_enabled = true
	mark.emission = Color(1.0, 0.8, 0.2)
	mark.emission_energy_multiplier = 1.6
	mark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var m := MeshInstance3D.new()
	var mm := SphereMesh.new()
	mm.radius = 0.07
	mm.height = 0.14
	m.mesh = mm
	m.material_override = mark
	m.position = Vector3(0, 1.58, 0)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(m)

func _tree_blocked(x: float, z: float, spacing: float, avoid: Array, corridor: Dictionary) -> bool:
	if x < play_min.x + 1.0 or x > play_max.x - 1.0 or z < play_min.y + 1.0 or z > play_max.y - 1.0:
		return true
	if has_house and Vector2(x, z).distance_to(house_center) < house_clear:
		return true
	if not corridor.is_empty() and _seg_dist(Vector2(x, z), corridor.a, corridor.b) < float(corridor.half):
		return true
	for item in avoid:
		var p: Vector3 = item.p
		if Vector2(x, z).distance_to(Vector2(p.x, p.z)) < float(item.r):
			return true
	for t in trees:
		var tp: Vector3 = t.pos
		if Vector2(x, z).distance_to(Vector2(tp.x, tp.z)) < spacing:
			return true
	return false

## 樹腳的灌木（不擋路、也不能砍，只是讓林子看起來滿）：有莓果的、沒有的兩種
func undergrowth(n: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed + 44
	var sets := {"bush_a": [[], []], "bush_b": [[], []]}
	var placed := 0
	var guard := 0
	while placed < n and guard < 2500:
		guard += 1
		var x := rng.randf_range(play_min.x + 0.8, play_max.x - 0.8)
		var z := rng.randf_range(play_min.y + 0.8, play_max.y - 0.8)
		if has_house and Vector2(x, z).distance_to(house_center) < house_clear - 0.8:
			continue
		if _near_tree(x, z, 1.15) or on_trail(x, z, 0.4) or _wet(x, z, 0.8):
			continue
		var model := "bush_a" if rng.randf() < 0.45 else "bush_b"
		sets[model][0].append(_on_ground(x, z, rng.randf_range(0.0, TAU), rng.randf_range(1.0, 1.6), 0.04))
		var v := rng.randf_range(0.88, 1.06)
		sets[model][1].append(Color(v, v, v * 0.96))
		placed += 1
	var bm := pmat("bush", tree_tint, {"base_h": 0.35, "base_shade": 0.3, "sway": 0.02})
	for model in sets:
		fscatter(model, sets[model][0], sets[model][1], bm, true)

## 蘑菇：紅底白點的、咖啡色的，一叢兩三朵
func mushrooms(n: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed + 71
	var sets := {"mushroom_red": [[], []], "mushroom_brown": [[], []]}
	var placed := 0
	var guard := 0
	while placed < n and guard < 1500:
		guard += 1
		var x := rng.randf_range(play_min.x + 1.0, play_max.x - 1.0)
		var z := rng.randf_range(play_min.y + 1.0, play_max.y - 1.0)
		if has_house and Vector2(x, z).distance_to(house_center) < 4.2:
			continue
		if _near_tree(x, z, 0.7) or on_trail(x, z, 0.2) or _wet(x, z, 0.3):
			continue
		var model := "mushroom_red" if rng.randf() < 0.5 else "mushroom_brown"
		sets[model][0].append(_on_ground(x, z, rng.randf() * TAU, rng.randf_range(1.3, 1.9), 0.0))
		sets[model][1].append(Color.WHITE)
		placed += 1
	for model in sets:
		fscatter(model, sets[model][0], sets[model][1], pmat("solid"), false)

## 在池塘裡或岸邊 pad 公尺以內（花草石頭不要擺進水裡）
func _wet(x: float, z: float, pad: float) -> bool:
	for p in ponds:
		if Vector2(x, z).distance_to(p.center) < float(p.r) + pad:
			return true
	return false

func _near_tree(x: float, z: float, r: float) -> bool:
	for t in trees:
		var p: Vector3 = t.pos
		if Vector2(x, z).distance_to(Vector2(p.x, p.z)) < r:
			return true
	return false

func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len2 := ab.length_squared()
	if len2 < 0.001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
	return p.distance_to(a + ab * t)
