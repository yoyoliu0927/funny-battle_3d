extends RefCounted
## 把「不會動的模型」合併成一種材質一個面（所有平台都用；網頁版最吃的就是繪製次數）
##
## 為什麼：一個 .glb 模型常常拆成幾十個零件（一棟木樓 60 幾個），每個零件、每種材質都要畫一次，開影子再畫一次。
## 場上擺十幾棟就是上千次。把同一種材質的零件合成一個網格，整片只要畫「材質種類數」次，看起來完全一樣
## （頂點已經換到同一個座標系；用世界座標算花紋的著色器結果也不變）。
##
## 用法（蓋完場景之後呼叫一次）：
##   const StaticBatch := preload("res://scripts/static_batch.gd")
##   StaticBatch.merge(root, [模型1, 模型2, ...])     # 這些節點和它們的父節點之後都不會再移動
## 合併後原本的 MeshInstance3D 會被刪掉，其他節點（燈、文字、碰撞）留著。
## 不合併的：有動畫、骨架、形狀鍵、腳本的零件，半透明的材質，有設淡出（transparency）或可見距離的零件，藏起來的零件。
## 測試用：命令列加 -- --perf-nobatch 就完全不合併（拿來對照畫面一不一樣）
##
## 網頁版要注意：讀一個網格的頂點（SurfaceTool.append_from、surface_get_arrays）在網頁版要從顯示卡讀回來，
## 每讀一次整條繪圖管線都要停下來等（一次幾毫秒）；一座島幾百個零件，第一次蓋地圖光是這個就多好幾秒。
## 所以每個網格的每一面只讀一次，存在 _src（這次開遊戲都留著），之後合併都用存好的資料（見 source()）。
## 自己用陣列做出來的網格，資料本來就在手上：做的時候用 remember() 記起來，合併時完全不用讀顯示卡。

## 合併 pieces 底下所有可以合併的零件，結果掛在 root 底下（名字 "Batched"）。回傳合併掉幾個 MeshInstance3D
##   strict：只合「換了座標系看起來也一樣」的材質（整座島一起合的時候用；見 _local_space）
##   skip：這些節點（和底下的東西）不合（之後還會被程式移動、藏起來的）
##   cache：合好的結果留著，下次蓋出一模一樣的東西直接拿來用（選關地圖每次回來都重蓋，用這個）
static func merge(root: Node3D, pieces: Array, strict := false, skip := {}, cache := false) -> int:
	var r := _build(root, pieces, strict, skip, cache, "Batched")
	if r.is_empty():
		return 0
	for mi in r.done:
		mi.get_parent().remove_child(mi)
		mi.queue_free()
	return (r.done as Array).size()

## 遠景替身：跟 merge() 一樣合併，但原本的零件留著。鏡頭離替身比 far 遠的時候只畫替身（繪製次數少），
## 比 far 近的時候只畫原本的零件（一個一個切掉看不到的、照距離用簡化的網格）。切換是引擎照距離自動做的
## （替身設 visibility_range_begin，原本的零件把 visibility_parent 指到替身），兩邊同時只會有一邊。
## 用在世界地圖：整片地圖都在遠處，每座島只要畫幾次；走到島上時島和附近的島照原本的畫。回傳做好的替身（沒做是空的）
## （之後要改切換距離就改替身的 visibility_range_begin）
## 頂點很多的模型（掃描的大石頭一顆六萬多個頂點）不放進替身：它們自己有照距離簡化的網格（LOD），
## 合進替身反而變成遠遠的也要畫全部細節，做替身也慢（網頁版要先從顯示卡讀回來）
const PROXY_MAX_VERTS := 4000
static func proxy(root: Node3D, pieces: Array, far: float, strict := true, skip := {}, max_verts := PROXY_MAX_VERTS) -> Array:
	# 只合認得出來的網格（程式每次重做的島面不合，不然網頁版每次都要從顯示卡讀）；結果不另外留（替身本身就一直留著，見 level_select 的 _keep_isles）
	var r := _build(root, pieces, strict, skip, false, "FarProxy", max_verts, true)
	if r.is_empty():
		return []
	var meshes: Dictionary = r.meshes
	for nk in meshes:
		var p := meshes[nk] as MeshInstance3D
		p.visibility_range_begin = far
		p.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	for mi in r.done:
		var m := mi as MeshInstance3D
		m.visibility_parent = m.get_path_to(meshes["%d|%d" % [m.cast_shadow, m.layers]])
	return meshes.values()

## 合併（merge、proxy 共用）：回傳 {meshes: "影子|圖層" → 做好的 MeshInstance3D, done: 被合進去的 MeshInstance3D}；沒合是 {}
static func _build(root: Node3D, pieces: Array, strict: bool, skip: Dictionary, cache: bool, name: String, max_verts := 0, stable_only := false) -> Dictionary:
	if root == null or not root.is_inside_tree() or "--perf-nobatch" in OS.get_cmdline_user_args():
		return {}
	var inv := root.global_transform.affine_inverse()
	var parts: Array = []      # [網格, 第幾面, 位置, 第幾組]
	var groups: Array = []     # 每一組：[材質, 影子, 圖層]
	var group_of := {}         # 材質＋影子＋圖層 → 第幾組
	var done: Array = []
	for p in pieces:
		if p == null or not is_instance_valid(p) or not (p as Node).is_inside_tree():
			continue
		_collect(p, inv, parts, groups, group_of, done, strict, skip, cache or stable_only, max_verts)
	if done.size() < 2:
		return {}
	var arrays: Array = []
	var ck := 0
	var reuse := cache
	for g in groups:
		if String(g[3]) != "":
			reuse = false       # 調色盤的面記的是「第幾格」，每次蓋的材質不一定是同一個：不拿上次合好的結果
			break
	if cache:
		var sig := PackedStringArray([name])
		for pt in parts:
			sig.append("%s:%s:%d" % [_key(pt[0], pt[1]), pt[2], pt[3]])
		ck = "|".join(sig).hash()
		if reuse:
			arrays = _results.get(ck, [])
	var refs: Array = []       # 調色盤用到的原本材質（跟著合好的網格留著，見 palette_arrays）
	if arrays.size() != groups.size():
		var sts: Array = []
		var pal_items: Array = []
		for g in groups:
			sts.append(SurfaceTool.new())
			pal_items.append([])
		for pt in parts:
			if String(groups[pt[3]][3]) != "":
				(pal_items[pt[3]] as Array).append([pt[0], pt[1], pt[2], pt[4]])
			else:
				(sts[pt[3]] as SurfaceTool).append_from(source(pt[0], pt[1]), 0, pt[2])
		arrays = []
		for gi in groups.size():
			arrays.append(palette_arrays(pal_items[gi], refs) if String(groups[gi][3]) != "" else (sts[gi] as SurfaceTool).commit_to_arrays())
		if reuse:
			_results[ck] = arrays
	var meshes := {}       # "影子|圖層" → MeshInstance3D
	for gi in groups.size():
		var g: Array = groups[gi]
		var nk := "%d|%d" % [g[1], g[2]]
		if not meshes.has(nk):
			var mi := MeshInstance3D.new()
			mi.name = name
			mi.mesh = ArrayMesh.new()
			if cache:
				mi.mesh.set_meta(&"batch_key", "batch:%d:%s" % [ck, nk])
			if not refs.is_empty():
				mi.mesh.set_meta(&"palette_refs", refs)
			mi.cast_shadow = g[1]
			mi.layers = g[2]
			root.add_child(mi)
			meshes[nk] = mi
		var am: ArrayMesh = (meshes[nk] as MeshInstance3D).mesh
		add_surface(am, arrays[gi])
		am.surface_set_material(am.get_surface_count() - 1, g[0])
		if cache:
			remember(am, am.get_surface_count() - 1, arrays[gi])
	return {"meshes": meshes, "done": done}

static func _collect(n: Node, inv: Transform3D, parts: Array, groups: Array, group_of: Dictionary, done: Array, strict: bool, skip: Dictionary, stable: bool, max_verts := 0) -> void:
	if skip.has(n):
		return
	if n is AnimationPlayer or n is AnimationTree or n is Skeleton3D:
		return
	if n.get_script() != null:
		return
	if n is Node3D and not (n as Node3D).visible:
		return
	if strict:
		for c in n.get_children():
			if c is AnimationMixer:
				return         # 模型裡有動畫播放器：它動的是旁邊的零件，整個模型都不合（一般的呼叫是呼叫的人自己挑好不會動的）
	for c in n.get_children():
		_collect(c, inv, parts, groups, group_of, done, strict, skip, stable, max_verts)
	if not n is MeshInstance3D:
		return
	var mi := n as MeshInstance3D
	if mi.mesh == null or mi.skin != null or mi.get_child_count() > 0:
		return
	if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0:
		return
	if mi.transparency > 0.0 or mi.visibility_range_end > 0.0 or mi.material_overlay != null:
		return
	if mi.mesh is PointMesh or not (mi.mesh is ArrayMesh or mi.mesh is PrimitiveMesh):
		return
	if max_verts > 0 and mi.mesh is ArrayMesh:
		var nv := 0
		for s in mi.mesh.get_surface_count():
			nv += (mi.mesh as ArrayMesh).surface_get_array_len(s)
		if nv > max_verts:
			return
	for s in mi.mesh.get_surface_count():
		if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			return
		var m := mi.get_active_material(s)
		if _see_through(m) or (strict and _local_space(m)):
			return
		if stable and _key(mi.mesh, s).begins_with("#"):
			return             # 要留結果的合併：每次都重新做的網格（程式蓋的島面）認不出來是同一個，不合
	var xf := inv * mi.global_transform
	for s in mi.mesh.get_surface_count():
		var mat := canon(mi.get_active_material(s))
		var pal := palette_sig(mat)
		var key := ("pal:%s|%d|%d" % [pal, mi.cast_shadow, mi.layers]) if pal != "" else ("%d|%d|%d" % [mat.get_instance_id() if mat else 0, mi.cast_shadow, mi.layers])
		if not group_of.has(key):
			group_of[key] = groups.size()
			groups.append([palette_material(pal) if pal != "" else mat, mi.cast_shadow, mi.layers, pal])
		parts.append([mi.mesh, s, xf, int(group_of[key]), mat])
	done.append(mi)

## 半透明的材質不合併（合併後前後順序會亂）
static func _see_through(m: Material) -> bool:
	if m == null:
		return false
	if m is BaseMaterial3D:
		return (m as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
	if m is ShaderMaterial and (m as ShaderMaterial).shader:
		var code := (m as ShaderMaterial).shader.code
		return code.contains("ALPHA") or code.contains("blend_")
	return m.next_pass != null

## 這個材質的樣子跟「物件自己的座標系」有關（合到別的座標系就會變樣）：
## 物件座標的三面投影、看板、照物件距離淡出；著色器在 vertex() 裡改頂點、用到物件的原點（NODE_POSITION、MODEL_MATRIX[3]）。
## 只讀頂點換成世界座標（MODEL_MATRIX * vec4(VERTEX, 1.0)）的不算（合併後世界座標不變）。
static var _local_cache := {}
static func _local_space(m: Material) -> bool:
	if m == null:
		return false
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		return (b.uv1_triplanar and not b.uv1_world_triplanar) or (b.uv2_triplanar and not b.uv2_world_triplanar) \
			or b.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or b.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_OBJECT_DITHER \
			or b.grow or (b.next_pass != null and _local_space(b.next_pass))
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		if sh == null:
			return false
		if not _local_cache.has(sh):
			var code := sh.code
			var re := RegEx.create_from_string("VERTEX(\\.[xyzw]+)?\\s*[-+*/]?=[^=]")
			_local_cache[sh] = code.contains("NODE_POSITION") or code.contains("MODEL_MATRIX[3]") or code.contains("INSTANCE_CUSTOM") \
				or code.contains("billboard") or re.search(code) != null
		return bool(_local_cache[sh]) or ((m as ShaderMaterial).next_pass != null and _local_space((m as ShaderMaterial).next_pass))
	return true

# ---------------------------------------------------------------- 一模一樣的材質當成同一個

## 匯入的模型每一個都有自己的一份材質：Kenney 素材包的幾十個模型都是「同一張 colormap.png、同樣的設定」，
## 卻是幾十個不同的材質，合併時一個材質一個面，畫面上一樣的東西要分好幾次畫。
## 有貼圖的內建材質（StandardMaterial3D／ORMMaterial3D）設定完全一樣的，合併時用同一個（第一個看到的）：樣子不會變。
## 沒貼圖的交給調色盤（它會照每個原本的材質跟著變色）；著色器材質不動。
static var _canon_sig := {}   # 材質 id → 設定的簽名
static var _canon := {}       # 簽名 → WeakRef(代表的材質)
static func canon(m: Material) -> Material:
	if not m is BaseMaterial3D:
		return m
	var b := m as BaseMaterial3D
	if b.albedo_texture == null:
		return m
	var id := m.get_instance_id()
	var sig = _canon_sig.get(id)
	if sig == null:
		var parts := PackedStringArray([m.get_class()])
		for pr in m.get_property_list():
			if not (int(pr.usage) & PROPERTY_USAGE_STORAGE):
				continue
			var nm := String(pr.name)
			if nm.begins_with("resource_") or nm == "script" or nm.begins_with("metadata/"):
				continue
			var v = m.get(nm)
			parts.append("%s=%s" % [nm, ("#%d" % (v as Object).get_instance_id()) if v is Object else str(v)])
		sig = "|".join(parts)
		if _canon_sig.size() > 8192:
			_canon_sig.clear()
		_canon_sig[id] = sig
	var w = _canon.get(sig)
	var c = (w as WeakRef).get_ref() if w != null else null
	if c == null:
		if _canon.size() > 4096:
			_canon.clear()
		_canon[sig] = weakref(m)
		return m
	return c

# ---------------------------------------------------------------- 調色盤合併（選關地圖、畫質中低）
#
# 合併之後還是「一種材質一個面」：一座島幾十種顏色就是幾十個面、幾十次繪製（網頁版每次二十幾個 WebGL 指令）。
# 選關地圖的島和裝飾大多是沒有貼圖、不透明的 StandardMaterial3D，只差顏色、發光、粗糙度（丹穴山一座島 61 種）。
# palette 打開時，這種材質的面改合進「調色盤」：每個頂點只記「調色盤第幾格」（UV.x），顏色、發光、粗糙度放在一張很小的貼圖
# （每個簽名一張，一格一個原本的材質），共用一個著色器（照著色方式、雙面、金屬度這些設定分幾種）——幾十個面變幾個。
# 貼圖每一格開始畫之前照原本的材質更新（palette_refresh，有變才上傳）：時段、心情改了材質的顏色、發光，合併後一樣跟著變。
# 只有選關地圖在畫質「中」「低」時打開（scripts/level_select.gd 的 _ready／_exit_tree）；關卡、高、最高照原本。
# 合過一次的調色盤面（材質有 palette_sig 記號）再合（遠景替身）時照樣併在一起，第幾格直接沿用。
static var palette := false       # 合併時要不要合進調色盤（選關地圖、畫質中低）
static var palette_live := false  # 調色盤要不要每格對顏色（在選關地圖上就要：畫質改成高之後，已經合好的島還是調色盤）
static var _pal_mats := {}    # 簽名 → ShaderMaterial
static var _pal_src := {}     # 簽名 → [WeakRef(原本的材質)]（第幾格是哪個材質；材質被釋放了那一格就可以給別人用）
static var _pal_idx := {}     # 原本材質的 instance id → 第幾格
static var _pal_vals := {}    # 簽名 → 上次寫進貼圖的值（有變才重寫）
static var _pal_hooked := false

## 這個材質可以合進調色盤嗎：可以就回傳簽名（簽名一樣的共用同一個著色器），不行回傳 ""
static func palette_sig(m: Material) -> String:
	if m is ShaderMaterial and m.has_meta(&"palette_sig"):
		return String(m.get_meta(&"palette_sig"))   # 已經是調色盤（合過一次的）
	if not palette or not m is StandardMaterial3D or m.next_pass != null or m.render_priority != 0:
		return ""
	var b := m as StandardMaterial3D
	if b.albedo_texture != null or b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or b.albedo_color.a < 0.999 \
			or b.emission_texture != null or b.normal_enabled or b.rim_enabled or b.clearcoat_enabled or b.anisotropy_enabled \
			or b.ao_enabled or b.heightmap_enabled or b.subsurf_scatter_enabled or b.backlight_enabled or b.refraction_enabled \
			or b.detail_enabled or b.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or b.grow \
			or b.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED or b.proximity_fade_enabled \
			or b.depth_draw_mode != BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY or b.metallic_texture != null or b.roughness_texture != null \
			or b.emission_operator != BaseMaterial3D.EMISSION_OP_ADD:
		return ""
	for f in [BaseMaterial3D.FLAG_DISABLE_DEPTH_TEST, BaseMaterial3D.FLAG_ALBEDO_FROM_VERTEX_COLOR, BaseMaterial3D.FLAG_USE_POINT_SIZE,
			BaseMaterial3D.FLAG_FIXED_SIZE, BaseMaterial3D.FLAG_UV1_USE_TRIPLANAR, BaseMaterial3D.FLAG_UV2_USE_TRIPLANAR,
			BaseMaterial3D.FLAG_USE_SHADOW_TO_OPACITY]:
		if b.get_flag(f):
			return ""
	if int(b.get("stencil_mode") if "stencil_mode" in b else 0) != 0 or int(b.get("depth_test") if "depth_test" in b else 0) != 0:
		return ""
	return "%d|%d|%d|%d|%d|%d|%d|%.3f|%.3f" % [b.shading_mode, b.cull_mode, b.diffuse_mode, b.specular_mode,
		int(b.get_flag(BaseMaterial3D.FLAG_DONT_RECEIVE_SHADOWS)), int(b.get_flag(BaseMaterial3D.FLAG_DISABLE_AMBIENT_LIGHT)),
		int(b.get_flag(BaseMaterial3D.FLAG_DISABLE_FOG)), b.metallic, b.metallic_specular]

## 調色盤的著色器（同一個簽名只做一個）
static func palette_material(sig: String) -> ShaderMaterial:
	var mat = _pal_mats.get(sig)
	if mat != null:
		return mat
	var p := sig.split("|")
	var modes := PackedStringArray()
	if int(p[0]) == BaseMaterial3D.SHADING_MODE_UNSHADED:
		modes.append("unshaded")
	elif int(p[0]) == BaseMaterial3D.SHADING_MODE_PER_VERTEX:
		modes.append("vertex_lighting")
	modes.append(["cull_back", "cull_front", "cull_disabled"][clampi(int(p[1]), 0, 2)])
	modes.append(["diffuse_burley", "diffuse_lambert", "diffuse_lambert_wrap", "diffuse_toon"][clampi(int(p[2]), 0, 3)])
	modes.append(["specular_schlick_ggx", "specular_toon", "specular_disabled"][clampi(int(p[3]), 0, 2)])
	if p[4] == "1":
		modes.append("shadows_disabled")
	if p[5] == "1":
		modes.append("ambient_light_disabled")
	if p[6] == "1":
		modes.append("fog_disabled")
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode %s;\n" % ", ".join(modes) + """
// 調色盤（scripts/static_batch.gd）：UV.x＝第幾格；pal_tex 第 0 列＝顏色＋粗糙度、第 1 列＝發光（顏色×強度）。
// 存的是材質面板上的顏色（sRGB）。Compatibility 渲染器直接在 sRGB 算（OUTPUT_IS_SRGB），材質的顏色不換算；
// 其他渲染器才換成線性（跟 StandardMaterial3D 一樣）
uniform sampler2D pal_tex : filter_nearest, repeat_disable;
vec3 pal_lin(vec3 c) {
	return OUTPUT_IS_SRGB ? c : mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}
void fragment() {
	int i = int(UV.x);
	vec4 a = texelFetch(pal_tex, ivec2(i, 0), 0);
	vec4 e = texelFetch(pal_tex, ivec2(i, 1), 0);
	ALBEDO = pal_lin(a.rgb);
	ROUGHNESS = a.a;
""" + "\tMETALLIC = %s;\n\tSPECULAR = %s;\n" % [p[7], p[8]] + """	EMISSION = pal_lin(e.rgb);
}
"""
	mat = ShaderMaterial.new()
	mat.shader = sh
	mat.set_meta(&"palette_sig", sig)
	_pal_mats[sig] = mat
	if not _pal_hooked:
		_pal_hooked = true
		RenderingServer.frame_pre_draw.connect(palette_refresh)
	return mat

## 原本的材質在調色盤的第幾格（第一次看到就放進空出來的格子或排在最後）。
## 主島每次回地圖都重蓋、材質都是新的：舊的材質被釋放之後那一格空出來給新的用，調色盤不會一直變大
static func _pal_slot(sig: String, m: Material) -> int:
	var id := m.get_instance_id()
	if _pal_idx.has(id):
		return int(_pal_idx[id])
	var list: Array = _pal_src.get(sig, [])
	var slot := -1
	for i in list.size():
		if (list[i] as WeakRef).get_ref() == null:
			slot = i
			break
	if slot < 0:
		list.append(null)
		slot = list.size() - 1
	list[slot] = weakref(m)
	_pal_src[sig] = list
	_pal_idx[id] = slot
	return slot

## 畫之前：照原本的材質更新調色盤的貼圖（有變才重寫、上傳）。只在選關地圖上做（palette_live）
static func palette_refresh() -> void:
	if not palette_live:
		return
	# 時段、心情的顏色是慢慢變的：每 4 格對一次就夠（一座地圖幾百種材質，每格都讀很浪費）；格子變多（剛合好）馬上做
	var full := Engine.get_frames_drawn() % 4 == 0
	for sig in _pal_src:
		var list: Array = _pal_src[sig]
		if not full and (_pal_vals.get(sig, PackedFloat32Array()) as PackedFloat32Array).size() == list.size() * 8:
			continue
		var vals := PackedFloat32Array()
		vals.resize(list.size() * 8)
		for i in list.size():
			var b = (list[i] as WeakRef).get_ref()
			if b == null:
				continue
			var c: Color = b.albedo_color
			var e: Color = (b.emission * b.emission_energy_multiplier) if b.emission_enabled else Color(0, 0, 0)
			vals[i * 8] = c.r
			vals[i * 8 + 1] = c.g
			vals[i * 8 + 2] = c.b
			vals[i * 8 + 3] = b.roughness
			vals[i * 8 + 4] = e.r
			vals[i * 8 + 5] = e.g
			vals[i * 8 + 6] = e.b
		if vals == _pal_vals.get(sig, PackedFloat32Array()):
			continue
		_pal_vals[sig] = vals
		var w := maxi(list.size(), 1)
		var img := Image.create_empty(w, 2, false, Image.FORMAT_RGBAF)
		for i in list.size():
			img.set_pixel(i, 0, Color(vals[i * 8], vals[i * 8 + 1], vals[i * 8 + 2], vals[i * 8 + 3]))
			img.set_pixel(i, 1, Color(vals[i * 8 + 4], vals[i * 8 + 5], vals[i * 8 + 6], 1.0))
		var mat: ShaderMaterial = _pal_mats.get(sig)
		if mat == null:
			continue
		var tex = mat.get_shader_parameter("pal_tex")
		if tex is ImageTexture and (tex as ImageTexture).get_width() == w:
			(tex as ImageTexture).update(img)
		else:
			mat.set_shader_parameter("pal_tex", ImageTexture.create_from_image(img))

## 調色盤那一面的頂點資料：items = [[網格, 第幾面, 換到合併後座標的 Transform3D, 原本的材質], ...]。
## refs 收集用到的原本材質：呼叫的人要把它掛在合好的網格上（meta palette_refs）。調色盤只記弱參照，
## 原本的節點合併後就刪掉了，沒人留著的材質會被釋放，那一格就變黑——由合好的網格留著，網格不在了格子才空出來
static func palette_arrays(items: Array, refs: Array) -> Array:
	# 每個零件只換掉 UV（整片填「第幾格」），位置、法線照原本的，交給 SurfaceTool.append_from 在引擎裡搬（跟一般的合併一樣）。
	# 以前在 GDScript 裡一個頂點一個頂點轉、一個索引一個索引加：丹穴山一座島要一秒多（慢的電腦），開機卡在那裡
	var st := SurfaceTool.new()
	var any := false
	for it in items:
		var a: Array = (source(it[0], it[1]) as _CpuMesh).arrays
		var v = a[Mesh.ARRAY_VERTEX]
		if v == null or (v as PackedVector3Array).size() == 0:
			continue
		var nv := (v as PackedVector3Array).size()
		var a2 := a.duplicate()        # 淺的複製：只換掉下面這幾個陣列，其他的照用
		var m: Material = it[3]
		if m is ShaderMaterial and a[Mesh.ARRAY_TEX_UV] != null:
			for r in (it[0] as Mesh).get_meta(&"palette_refs", []):    # 已經是調色盤：第幾格照舊，原本的材質也跟著留
				if not refs.has(r):
					refs.append(r)
		else:
			if not refs.has(m):
				refs.append(m)
			var u := PackedVector2Array()
			u.resize(nv)
			u.fill(Vector2(_pal_slot(palette_sig(m), m) + 0.5, 0.0))
			a2[Mesh.ARRAY_TEX_UV] = u
		# 調色盤只用位置、法線、UV：其他的不帶（每個零件帶的不一樣，合在一起也用不到）
		for k in [Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1,
				Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
			a2[k] = null
		var n = a2[Mesh.ARRAY_NORMAL]
		if n == null or (n as PackedVector3Array).size() != nv:
			var up := PackedVector3Array()
			up.resize(nv)
			up.fill(Vector3.UP)
			a2[Mesh.ARRAY_NORMAL] = up
		var ia = a2[Mesh.ARRAY_INDEX]
		if ia == null or (ia as PackedInt32Array).size() == 0:
			a2[Mesh.ARRAY_INDEX] = PackedInt32Array(range(nv))     # 沒有索引的（很少）：一個頂點一個
		var xf: Transform3D = it[2]
		var sc := xf.basis.get_scale()
		if not (is_equal_approx(sc.x, sc.y) and is_equal_approx(sc.y, sc.z)):
			# 不等比縮放（壓扁的雲）：append_from 的法線只乘 basis，方向會歪；先自己用反轉置轉好，位置也先轉好
			a2[Mesh.ARRAY_NORMAL] = Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * (a2[Mesh.ARRAY_NORMAL] as PackedVector3Array)
			a2[Mesh.ARRAY_VERTEX] = xf * (v as PackedVector3Array)
			xf = Transform3D.IDENTITY
		st.append_from(cpu_mesh(a2), 0, xf)
		any = true
	if not any:
		var out := []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = PackedVector3Array()
		out[Mesh.ARRAY_NORMAL] = PackedVector3Array()
		out[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
		out[Mesh.ARRAY_INDEX] = PackedInt32Array()
		return out
	return st.commit_to_arrays()

## 加一個面（跟 add_surface_from_arrays 一樣；留著這個入口，調色盤以後要換存法只改這裡）
static func add_surface(am: ArrayMesh, arrays: Array) -> void:
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

# ---------------------------------------------------------------- 網格資料（不從顯示卡讀）

static var _src := {}       # 網格的鍵|第幾面 → _CpuMesh（存好的頂點資料）
static var _results := {}   # merge(cache = true) 合好的結果：簽名 → 每一組的頂點資料

## 給 SurfaceTool.append_from 用的「網格」：資料直接從記憶體拿，不經過 RenderingServer（網頁版不用從顯示卡讀回來）
class _CpuMesh:
	extends Mesh
	var arrays: Array = []
	func _get_surface_count() -> int:
		return 1
	func _surface_get_array_len(_i: int) -> int:
		return (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	func _surface_get_array_index_len(_i: int) -> int:
		return (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if arrays[Mesh.ARRAY_INDEX] != null else 0
	func _surface_get_arrays(_i: int) -> Array:
		return arrays
	func _surface_get_blend_shape_arrays(_i: int) -> Array[Array]:
		return []
	func _surface_get_lods(_i: int) -> Dictionary:
		return {}
	func _surface_get_format(_i: int) -> int:
		# 做碰撞形狀（get_faces）會看有沒有索引；其他的照有哪些陣列填
		var f := 0
		var bits := [[Mesh.ARRAY_VERTEX, Mesh.ARRAY_FORMAT_VERTEX], [Mesh.ARRAY_NORMAL, Mesh.ARRAY_FORMAT_NORMAL],
			[Mesh.ARRAY_TANGENT, Mesh.ARRAY_FORMAT_TANGENT], [Mesh.ARRAY_COLOR, Mesh.ARRAY_FORMAT_COLOR],
			[Mesh.ARRAY_TEX_UV, Mesh.ARRAY_FORMAT_TEX_UV], [Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_FORMAT_TEX_UV2],
			[Mesh.ARRAY_INDEX, Mesh.ARRAY_FORMAT_INDEX]]
		for b in bits:
			if arrays[b[0]] != null:
				f |= int(b[1])
		return f
	func _surface_get_primitive_type(_i: int) -> int:
		return Mesh.PRIMITIVE_TRIANGLES
	func _surface_set_material(_i: int, _m: Material) -> void:
		pass
	func _surface_get_material(_i: int) -> Material:
		return null
	func _get_blend_shape_count() -> int:
		return 0
	func _get_blend_shape_name(_i: int) -> StringName:
		return &""
	func _set_blend_shape_name(_i: int, _n: StringName) -> void:
		pass
	func _get_aabb() -> AABB:
		return AABB()

## 網格的鍵：有檔案路徑的（模型檔裡的網格）用路徑，換場景重新載入也認得；合併做出來的網格用它的 batch_key（meta）；
## 其他自己做的網格用物件編號（「#」開頭：認不出來，不留）
static func _key(mesh: Mesh, s: int) -> String:
	if mesh.has_meta(&"batch_key"):
		return "%s|%d" % [mesh.get_meta(&"batch_key"), s]
	if mesh.resource_path != "":
		return "%s|%d" % [mesh.resource_path, s]
	if mesh is PrimitiveMesh:
		# 程式做的方塊、球……：形狀設定一樣就是同一個網格（每次蓋都 new 一個也認得）
		var desc := PackedStringArray(["prim", mesh.get_class()])
		for pr in mesh.get_property_list():
			var nm := String(pr.name)
			if int(pr.usage) & PROPERTY_USAGE_STORAGE and nm != "material" and nm != "script" and not nm.begins_with("resource_") and not nm.begins_with("metadata/"):
				desc.append("%s=%s" % [nm, mesh.get(nm)])
		mesh.set_meta(&"batch_key", ",".join(desc))
		return "%s|%d" % [mesh.get_meta(&"batch_key"), s]
	return "#%d|%d|%d" % [mesh.get_instance_id(), s, mesh.surface_get_array_len(s)]

## 用手上的頂點資料（ArrayMesh 那種陣列）做一個「網格」：可以拿去 SurfaceTool.append_from、create_trimesh_shape、
## create_convex_shape，結果跟真的網格一樣，但不用從顯示卡讀（不能拿來畫）
static func cpu_mesh(arrays: Array) -> Mesh:
	var cm := _CpuMesh.new()
	cm.arrays = arrays
	return cm

## mesh 的第 s 面，換成資料存在記憶體裡的網格（第一次要從顯示卡讀一次，之後直接拿）
static func source(mesh: Mesh, s: int) -> Mesh:
	var k := _key(mesh, s)
	var cm = _src.get(k)
	if cm == null:
		cm = _CpuMesh.new()
		# 方塊、球這類程式做的網格自己就算得出頂點（不用讀顯示卡）
		(cm as _CpuMesh).arrays = (mesh as PrimitiveMesh).get_mesh_arrays() if mesh is PrimitiveMesh else mesh.surface_get_arrays(s)
		if not k.begins_with("#"):
			_src[k] = cm       # 認不出來的（每次都重新做的網格）不留，不然每換一次場景就多存一份
	return cm

## 合併做出來的網格（有 batch_key）：把第 s 面的資料記起來，之後再合併它不用讀顯示卡。
## 用 batch_key 當鍵：換場景再做一次一模一樣的網格也認得（不會每次都多存一份）；沒有 batch_key 的不記
static func remember(mesh: ArrayMesh, s: int, arrays: Array) -> void:
	var k := _key(mesh, s)
	if k.begins_with("#"):
		return
	var cm := _CpuMesh.new()
	cm.arrays = arrays
	_src[k] = cm
