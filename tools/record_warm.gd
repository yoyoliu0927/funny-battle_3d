extends SceneTree
## 錄「預熱檔」：把每個場景玩一遍，記下出現過的每一種材質、字、粒子，存成 assets/web/warm/<場景>.scn
## （scripts/web_perf.gd 換場景時先把這些在鏡頭前畫一次：網頁版玩到一半才第一次出現的特效、字、粒子就不會卡一下）
##
## 用法（從專案根目錄；HOME 換成空資料夾，才不會動到玩家的存檔）：
##   HOME=<空資料夾> Godot --headless --path . -s res://tools/record_warm.gd -- [--only=ice,forest] [--hub=hubtest]
##   不加 --hub：照 scripts/registry.gd 的順序把每一小關各打兩局（第一局放道具、第二局什麼都不放），
##               第一關會先播的開場動畫也一起錄（自動按 Esc 跳過）。
##   --hub=hubtest／autotest／freetest：改錄主島（選關地圖），跑它內建的那一套自動驗收（釣魚、戳戳樂、手帳、開船……）。
##   --only=大關的資料夾名字（逗號分隔，例如 ice,forest）：只錄這幾個大關。
##   --fresh：不合併舊的預熱檔，整個重錄（關卡拿掉了某些特效時用）。
## 同一個場景錄過的會合併（只加新的），所以主島可以分幾次錄。關卡加了新的特效、新材質之後重錄一次就好；
## 沒錄到的只是第一次出現時會卡一下，不會壞掉。

const WebPerfS := preload("res://scripts/web_perf.gd")
const Registry := preload("res://scripts/registry.gd")

## 第一局的放法（道具序號,x,z;…）：冰雪島用 levels/ice/tests/lib.sh 回歸裡會贏的走法；沒寫的關卡自動找放得下的地方每種道具放一個
const STRATS := {
	"res://levels/ice/stage_9/stage.tscn": "0,-1.5,-3.25",
	"res://levels/ice/stage_12/stage.tscn": "0,-6,-6.8;0,-2.0,-7.8",
	"res://levels/ice/stage_13/stage.tscn": "0,1.15,-6.3;1,5.7,-3.8",
	"res://levels/ice/stage_14/stage.tscn": "0,-3,-2;0,-1.5,-2;1,2.7,-3.8",
	"res://levels/ice/stage_15/stage.tscn": "1,-2.7,0.7;0,5,-3.4;0,-6,-6.5",
	"res://levels/ice/stage_16/stage.tscn": "1,-2.7,-2.3;0,-4,1.2;0,-4,-6.5",
}
const SPEED := 3.0             # 打的時候加速（只是錄材質，不用照真實速度）
const ROUND_LIMIT := 1500      # 一局最多跑幾格（60 格＝1 秒；加速後大約 75 秒的遊戲時間）
const OUT_DIR := "res://assets/web/warm/"

var _rec := {}                 # 場景路徑 -> {key: 預熱用的節點}
var _txt := {}                 # 場景路徑 -> {字的 key: 出現過的字}
var _pending: Array = []
var _mk_cache := {}            # 著色器 instance id -> 程式碼的 hash
var _props := {}               # 材質類別 -> 會影響著色器的屬性名稱（開關、模式、貼圖）
var _lights: Array = []        # 場上的點光源、聚光燈
var _ph: ImageTexture          # 貼圖都換成這張 2×2 的空白（著色器只看有沒有貼圖、不看內容）
var _quad: QuadMesh
var _frame := 0
var _speed_node: Node
var _only: PackedStringArray = []
var _hub := ""
var _fresh := false            # --fresh：不合併舊的預熱檔（整個重錄）
var _saved := {}               # 這次已經存過的場景（--fresh 時第二次存才合併自己這次的）

class Speed extends Node:
	var on := false
	func _process(_d: float) -> void:
		if on:
			Engine.time_scale = SPEED

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			_only = a.substr(7).split(",", false)
		elif a.begins_with("--hub="):
			_hub = a.substr(6)
		elif a == "--fresh":
			_fresh = true
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_ph = ImageTexture.create_from_image(img)
	_quad = QuadMesh.new()
	node_added.connect(func(n: Node): _pending.append(n))
	_speed_node = Speed.new()
	_speed_node.process_priority = 1000000000
	_speed_node.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child.call_deferred(_speed_node)
	Engine.set_meta("stage_id", "")
	_run.call_deferred()

func _process(_delta: float) -> bool:
	_frame += 1
	var sp := _scene_path()
	if sp != "":
		for n in _pending:
			if is_instance_valid(n) and n.is_inside_tree():
				_collect(n, sp)
		if _frame % 20 == 0:
			for n in root.find_children("*", "", true, false):
				_collect(n, sp)
	_pending.clear()
	return false

func _finalize() -> void:
	_save_all()   # 主島的自動驗收跑完會自己 quit：在這裡存

func _scene_path() -> String:
	var cs := current_scene
	return cs.scene_file_path if cs != null else ""

func _wait(frames: int) -> void:
	for i in frames:
		await process_frame

# ---------------------------------------------------------------- 玩一遍

func _run() -> void:
	if _hub != "":
		print("WARM 錄主島：--%s" % _hub)
		change_scene_to_file("res://scenes/level_select.tscn")
		return      # level_select 讀到 --hubtest 之類的參數會自己跑、跑完 quit（_finalize 存檔）
	for ch in Registry.chapters():
		if bool(ch.example) or String(ch.id).begins_with("_"):
			continue
		if not _only.is_empty() and not String(ch.id) in _only:
			continue
		for s in ch.stages:
			await _play_stage(String(s.scene))
			_save_all()
	quit()

func _play_stage(path: String) -> void:
	print("WARM 小關 ", path)
	change_scene_to_file(path)
	var bt := await _find_battle(path)
	if bt == null:
		print("WARM   找不到 Battle，跳過")
		return
	for r in 2:
		if not _same(bt):
			return
		_unblock(bt)
		bt.reset()
		await _wait(20)
		if r == 0:
			await _cast_all(bt, String(STRATS.get(path, "")))
		_speed_node.on = true
		bt.start()
		var f := 0
		var cast_again := true
		while _same(bt) and bt.phase == bt.Phase.RUNNING and f < ROUND_LIMIT:
			await process_frame
			f += 1
			_unblock(bt)
			if r == 0 and cast_again and f >= 90:
				cast_again = false
				await _cast_all(bt, "")      # 開打後還能放的道具也各放一次（開打後的特效）
		print("WARM   第 %d 局 %s（%d 格）" % [r + 1, bt.outcome if _same(bt) else "換場景了", f])
		await _wait(300)                   # 結束的演出：過關卡片、輸了的晚餐
		_speed_node.on = false
		Engine.time_scale = 1.0

func _same(bt: Node) -> bool:
	return is_instance_valid(bt) and bt.is_inside_tree() and current_scene == bt.get_parent()

## 等這一關的 Battle 出現（第一關會先換去播開場動畫：每半秒按一次 Esc 跳過，動畫本身也錄進去）
func _find_battle(path: String) -> Node:
	for i in 3600:
		await process_frame
		var cs := current_scene
		if cs == null:
			continue
		var bt := cs.get_node_or_null("Battle")
		if bt != null and bt.has_method("start") and cs.scene_file_path == path:
			await _wait(60)
			return bt
		if cs.scene_file_path != path and i % 30 == 29:
			_key(KEY_ESCAPE)
	return null

## 打開的說明卡、教學卡關掉；遊戲暫停解除（錄的時候不看說明）
func _unblock(bt: Node) -> void:
	if paused:
		paused = false
	if _frame % 30 == 0 and current_scene:
		for n in current_scene.find_children("*", "", true, false):
			if is_instance_valid(n) and n.has_method("is_open") and n.has_method("close") and n.is_open():
				n.close()
	if bt.has_method("_end_intro"):
		bt._end_intro()                 # 要塞的進場鏡頭（沒在播的話什麼都不做）
	if paused:
		paused = false

func _key(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)

## 放道具：strat 有寫就照寫的放；沒寫就每一種道具在場上找一個放得下的地方放一個
func _cast_all(bt: Node, strat: String) -> void:
	var w = bt.get("world")
	if w == null:
		return
	if strat != "":
		for p in strat.split(";", false):
			var v := p.split(",")
			var i := int(v[0])
			var x := float(v[1])
			var z := float(v[2])
			bt.cooldowns[i] = 0.0
			bt.cast(i, Vector3(x, w.height_at(x, z), z))
			await _wait(10)
		return
	for i in bt.items.size():
		if int(bt.charges[i]) == 0 and not bt.get("no_limit"):
			continue
		var done := false
		for gx in range(-12, 13, 3):
			for gz in range(-12, 13, 3):
				if done:
					break
				var p := Vector3(gx, w.height_at(gx, gz), gz)
				if bt.placement_error(i, p) == "":
					bt.cooldowns[i] = 0.0
					done = bt.cast(i, p)
		await _wait(10)

# ---------------------------------------------------------------- 記下出現過的東西

## 這個東西現在有沒有被點光源照到（被照到的要另外編一份著色器；預熱時放在一盞很暗的小燈旁邊）：
## 燈的範圍碰得到它的外框（AABB）就算
func _lit(n: Node) -> bool:
	if not n is VisualInstance3D or _lights.is_empty():
		return false
	var vi := n as VisualInstance3D
	var box := vi.global_transform * vi.get_aabb()
	for l in _lights:
		if is_instance_valid(l) and (l as Light3D).is_visible_in_tree() and (l as Light3D).light_energy > 0.0:
			var r := float(l.get("omni_range") if l is OmniLight3D else l.get("spot_range"))
			var c := (l as Node3D).global_position
			var q := c.clamp(box.position, box.end)      # 外框上離燈最近的一點
			if q.distance_to(c) < r:
				return true
	return false

func _collect(n: Node, sp: String) -> void:
	if n.name.begins_with("WebPerfWarm") or (n.get_parent() and n.get_parent().name.begins_with("WebPerfWarm")):
		return
	if n is OmniLight3D or n is SpotLight3D:
		if not n in _lights:
			_lights.append(n)
		return
	if n is Label3D:
		_add_label(n as Label3D, sp)
	elif n is SpriteBase3D:
		_add_sprite(n as SpriteBase3D, sp)
	elif n is GPUParticles3D:
		_add_gpu(n as GPUParticles3D, sp)
	elif n is CPUParticles3D:
		_add_cpu(n as CPUParticles3D, sp)
	elif n is MultiMeshInstance3D:
		var mmi := n as MultiMeshInstance3D
		var cast := mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lit := _lit(mmi)
		if mmi.material_override:
			_add_mat(mmi.material_override, sp, true, cast, lit)
		elif mmi.multimesh and mmi.multimesh.mesh:
			for i in mmi.multimesh.mesh.get_surface_count():
				_add_mat(mmi.multimesh.mesh.surface_get_material(i), sp, true, cast, lit)
		if mmi.material_overlay:
			_add_mat(mmi.material_overlay, sp, true, false, lit)
	elif n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var cast := mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tr := mi.transparency > 0.0
		if mi.material_override:
			_add_mat(mi.material_override, sp, false, cast, _lit(mi), tr)
		elif mi.mesh:
			var lit := _lit(mi)
			for i in mi.mesh.get_surface_count():
				_add_mat(mi.get_active_material(i), sp, false, cast, lit, tr)
		if mi.material_overlay:
			_add_mat(mi.material_overlay, sp, false, false, _lit(mi), tr)
	elif n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		if g.material_override:
			_add_mat(g.material_override, sp, false, g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, _lit(g))
	elif n is CanvasItem and (n as CanvasItem).material != null:
		_add_canvas((n as CanvasItem).material, sp)

func _bucket(sp: String) -> Dictionary:
	if not _rec.has(sp):
		_rec[sp] = {}
	return _rec[sp]

## 材質的 key：會影響著色器的設定（開關、模式、有沒有貼圖），數值和顏色不算；ShaderMaterial 看著色器程式碼
## （不照材質快取：遊戲裡常常先放上去、之後才改設定，例如被選到時打開發光，那時會換一份著色器，要另外記）
func _mkey(m: Material) -> String:
	if m == null:
		return "-"
	var k: String
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		if sh == null:
			k = "SM|0"
		else:
			var sid := sh.get_instance_id()
			if not _mk_cache.has(sid):
				_mk_cache[sid] = sh.code.hash()
			k = "SM|%d" % int(_mk_cache[sid])
	else:
		var cls := m.get_class()
		if not _props.has(cls):
			var names := PackedStringArray()
			for p in m.get_property_list():
				var pn := String(p.name)
				if pn in ["render_priority", "resource_local_to_scene", "resource_path", "resource_name", "resource_scene_unique_id", "script", "next_pass"]:
					continue
				if (int(p.usage) & PROPERTY_USAGE_STORAGE) and int(p.type) in [TYPE_BOOL, TYPE_INT, TYPE_OBJECT]:
					names.append(pn)
			_props[cls] = names
		var parts := PackedStringArray([cls])
		for pn in _props[cls]:
			var v = m.get(pn)
			parts.append(("1" if v != null else "0") if (v == null or v is Object) else str(v))
		k = "|".join(parts)
	if m.next_pass:
		k += "|np:" + _mkey(m.next_pass)
	return k

## 預熱用的材質：複製一份，貼圖都換成 2×2 的空白（檔案才不會很大）
func _mat_recipe(m: Material) -> Material:
	if m is ShaderMaterial:
		var sm := ShaderMaterial.new()
		sm.shader = (m as ShaderMaterial).shader
		sm.render_priority = m.render_priority
		if m.next_pass:
			sm.next_pass = _mat_recipe(m.next_pass)
		return sm
	var d := m.duplicate() as Material
	_strip_tex(d)
	if m.next_pass:
		d.next_pass = _mat_recipe(m.next_pass)
	return d

func _strip_tex(o: Object) -> void:
	for p in o.get_property_list():
		if int(p.type) == TYPE_OBJECT and (int(p.usage) & PROPERTY_USAGE_STORAGE):
			var v = o.get(p.name)
			if v is Texture2D:
				o.set(p.name, _ph)

func _add_mat(m: Material, sp: String, inst: bool, cast: bool, lit := false, transp := false) -> void:
	if m == null:
		return
	var key := _mkey(m) + ("|inst" if inst else "") + ("|cast" if cast else "") + ("|lit" if lit else "") + ("|tr" if transp else "")
	var b := _bucket(sp)
	if b.has(key):
		return
	var rec := _mat_recipe(m)
	var gi: GeometryInstance3D
	if inst:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _quad
		mm.instance_count = 1
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		gi = mmi
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = _quad
		gi = mi
	gi.material_override = rec
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if transp:
		gi.transparency = 0.5
	if lit:
		gi.set_meta(&"warm_lit", true)
	gi.set_meta(&"warm_key", key)
	b[key] = gi

func _add_canvas(m: Material, sp: String) -> void:
	var key := "C|" + _mkey(m)
	var b := _bucket(sp)
	if b.has(key):
		return
	var r := ColorRect.new()
	r.size = Vector2(1, 1)
	r.color = Color(1, 1, 1, 0.02)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.material = _mat_recipe(m)
	r.set_meta(&"warm_key", key)
	b[key] = r

const LABEL_PROPS := ["billboard", "double_sided", "shaded", "no_depth_test", "fixed_size", "alpha_cut", "alpha_antialiasing_mode",
	"texture_filter", "font_size", "outline_size", "uppercase", "render_priority", "outline_render_priority"]

## 把一個字、圖片複製成預熱用的（全部設定照抄，位置歸零；固定大小的縮到看不見）
func _copy_geom(g: GeometryInstance3D) -> GeometryInstance3D:
	var r := g.duplicate(0) as GeometryInstance3D
	for c in r.get_children():
		r.remove_child(c)
		c.free()
	r.transform = Transform3D.IDENTITY
	r.visible = true
	r.visibility_range_begin = 0.0
	r.visibility_range_end = 0.0
	return r

## 字：同樣設定的字只留一個，但把出現過的字都收進去（中文字第一次出現要算字形，順便先算好）
func _add_label(l: Label3D, sp: String) -> void:
	var lit := l.shaded and _lit(l)
	var parts := PackedStringArray(["L", l.font.resource_path if l.font else "-", str(l.modulate.a < 1.0), str(lit)])
	for p in LABEL_PROPS:
		parts.append(str(l.get(p)))
	var key := "|".join(parts)
	var b := _bucket(sp)
	if not _txt.has(sp):
		_txt[sp] = {}
	var t: Dictionary = _txt[sp]
	var have: String = t.get(key, "")
	for ch in l.text:
		if ch != "\n" and ch != " " and not have.contains(ch) and have.length() < 400:
			have += ch
	t[key] = have
	if b.has(key):
		return
	var r := _copy_geom(l) as Label3D
	if r.fixed_size:
		r.pixel_size = 0.000001         # 固定大小的字不受縮放影響：縮到看不見
	if lit:
		r.set_meta(&"warm_lit", true)
	r.set_meta(&"warm_key", key)
	b[key] = r

func _add_sprite(s: SpriteBase3D, sp: String) -> void:
	var props := ["billboard", "transparent", "shaded", "double_sided", "no_depth_test", "fixed_size", "alpha_cut", "alpha_antialiasing_mode", "texture_filter", "render_priority"]
	var lit := s.shaded and _lit(s)
	var parts := PackedStringArray(["S", s.get_class(), str(s.modulate.a < 1.0), str(lit)])
	for p in props:
		parts.append(str(s.get(p)))
	var key := "|".join(parts)
	var b := _bucket(sp)
	if b.has(key):
		return
	var r: SpriteBase3D
	if s is Sprite3D:
		r = _copy_geom(s) as Sprite3D
		(r as Sprite3D).texture = _ph
		(r as Sprite3D).region_enabled = false
		(r as Sprite3D).hframes = 1
		(r as Sprite3D).vframes = 1
	else:
		r = Sprite3D.new()              # 動畫圖片：材質跟 Sprite3D 一樣，用一張空白圖
		for p in props + ["modulate", "alpha_scissor_threshold"]:
			r.set(p, s.get(p))
		(r as Sprite3D).texture = _ph
	r.pixel_size = 0.000001 if r.fixed_size else 0.01
	if lit:
		r.set_meta(&"warm_lit", true)
	r.set_meta(&"warm_key", key)
	b[key] = r

func _draw_mesh(m: Mesh) -> Mesh:
	if m == null:
		return null
	if m is PrimitiveMesh:
		var d := m.duplicate() as PrimitiveMesh
		if d.material:
			d.material = _mat_recipe(d.material)
		return d
	var q := QuadMesh.new()          # 模型做的粒子：換成方塊，材質留著
	if m.get_surface_count() > 0 and m.surface_get_material(0):
		q.material = _mat_recipe(m.surface_get_material(0))
	return q

func _add_gpu(g: GPUParticles3D, sp: String) -> void:
	var parts := PackedStringArray(["G", _mkey(g.process_material), _mkey(g.material_override), str(g.transform_align)])
	for i in g.draw_passes:
		var m := g.get("draw_pass_%d" % (i + 1)) as Mesh
		parts.append(_mkey(m.surface_get_material(0)) if m and m.get_surface_count() > 0 else "-")
	var key := "|".join(parts)
	var b := _bucket(sp)
	if b.has(key):
		return
	var r := GPUParticles3D.new()
	r.amount = 2
	r.lifetime = 1.0
	r.local_coords = true
	r.transform_align = g.transform_align
	r.draw_order = g.draw_order
	if g.process_material:
		var pm := g.process_material.duplicate() as Material
		_strip_tex(pm)
		r.process_material = pm
	if g.material_override:
		r.material_override = _mat_recipe(g.material_override)
	r.draw_passes = g.draw_passes
	for i in g.draw_passes:
		r.set("draw_pass_%d" % (i + 1), _draw_mesh(g.get("draw_pass_%d" % (i + 1))))
	r.set_meta(&"warm_key", key)
	b[key] = r

func _add_cpu(c: CPUParticles3D, sp: String) -> void:
	var m := c.material_override
	if m == null and c.mesh and c.mesh.get_surface_count() > 0:
		m = c.mesh.surface_get_material(0)
	var key := "P|" + _mkey(m) + "|" + str(c.particle_flag_align_y) + str(c.color_ramp != null)
	var b := _bucket(sp)
	if b.has(key):
		return
	var r := CPUParticles3D.new()
	r.amount = 2
	r.lifetime = 1.0
	r.local_coords = true
	r.mesh = _draw_mesh(c.mesh) if c.mesh else _quad
	if c.material_override:
		r.material_override = _mat_recipe(c.material_override)
	r.set_meta(&"warm_key", key)
	b[key] = r

# ---------------------------------------------------------------- 存檔（同一個場景錄過的合併）

func _save_all() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	for sp in _rec:
		var b: Dictionary = _rec[sp]
		if b.is_empty():
			continue
		var path := WebPerfS.warm_path(String(sp))
		var root := Node.new()
		root.name = "Warm"
		var w3 := Node3D.new()
		w3.name = "W3D"
		root.add_child(w3)
		w3.owner = root
		var w2 := Node.new()
		w2.name = "W2D"
		root.add_child(w2)
		w2.owner = root
		var have := {}
		if ResourceLoader.exists(path) and not (_fresh and not _saved.has(sp)):
			var old := (load(path) as PackedScene).instantiate()
			for grp in ["W3D", "W2D"]:
				var g := old.get_node_or_null(grp)
				if g == null:
					continue
				for c in g.get_children():
					var k := String(c.get_meta(&"warm_key", ""))
					if k == "" or b.has(k) or have.has(k):
						continue
					have[k] = true
					g.remove_child(c)
					(w2 if grp == "W2D" else w3).add_child(c)
					c.owner = root
			old.free()
		var n3 := 0
		var n2 := 0
		var t: Dictionary = _txt.get(sp, {})
		for k in b:
			var node: Node = (b[k] as Node).duplicate()
			node.set_meta(&"warm_key", k)
			if (b[k] as Node).has_meta(&"warm_lit"):
				node.set_meta(&"warm_lit", true)
			if node is Label3D:
				(node as Label3D).text = String(t.get(k, "字"))
			if node is Node3D:
				w3.add_child(node)
				n3 += 1
			else:
				w2.add_child(node)
				n2 += 1
			node.owner = root
		var ps := PackedScene.new()
		var err := ps.pack(root)
		if err == OK:
			err = ResourceSaver.save(ps, path, ResourceSaver.FLAG_COMPRESS)
		_saved[sp] = true
		print("WARM 存 %s：3D %d、2D %d（舊的留 %d）%s" % [path, n3, n2, have.size(), "" if err == OK else " 錯誤 %d" % err])
		root.free()
