extends RefCounted
## 森林道具的模型。場上放下去的東西和道具欄的圖示（tools/make_icons.gd 拍的）都用這裡，長得一模一樣。
## 用法：const Models := preload("res://levels/forest/items/models.gd")；Models.decoy(parent)

const TOON := "res://shaders/toon_color.gdshader"

static func toon(c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(TOON)
	m.set_shader_parameter("albedo", c)
	return m

static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func ball(parent: Node3D, r: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 10
	sm.rings = 5
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

## 鳥叫：一隻停在插進土裡的小樹枝上、張嘴在叫的黃色小鳥（頭朝 +Z）
static func chirp(root: Node3D) -> void:
	var twig := toon(Color(0.42, 0.28, 0.14))
	var yellow := toon(Color(0.98, 0.80, 0.22))
	var wing := toon(Color(0.86, 0.55, 0.14))
	var beak := toon(Color(0.95, 0.45, 0.12))
	var eye := toon(Color(0.08, 0.06, 0.05))
	box(root, Vector3(0.07, 0.62, 0.07), Vector3(0, 0.31, 0), twig)              # 樹枝
	box(root, Vector3(0.34, 0.05, 0.05), Vector3(0, 0.6, 0), twig)               # 橫的枝
	box(root, Vector3(0.2, 0.04, 0.2), Vector3(0, 0.02, 0), toon(Color(0.42, 0.3, 0.16)))
	ball(root, 0.13, Vector3(0, 0.76, 0), yellow)                               # 身體
	ball(root, 0.09, Vector3(0, 0.92, 0.07), yellow)                            # 頭
	box(root, Vector3(0.06, 0.03, 0.09), Vector3(0, 0.93, 0.18), beak, Vector3(-0.35, 0, 0))   # 張開的嘴（上）
	box(root, Vector3(0.05, 0.025, 0.07), Vector3(0, 0.885, 0.165), beak, Vector3(0.3, 0, 0))  # 張開的嘴（下）
	box(root, Vector3(0.025, 0.03, 0.02), Vector3(-0.05, 0.95, 0.13), eye)
	box(root, Vector3(0.025, 0.03, 0.02), Vector3(0.05, 0.95, 0.13), eye)
	box(root, Vector3(0.04, 0.14, 0.18), Vector3(-0.12, 0.77, -0.01), wing, Vector3(0.3, 0, 0.2))
	box(root, Vector3(0.04, 0.14, 0.18), Vector3(0.12, 0.77, -0.01), wing, Vector3(0.3, 0, -0.2))
	box(root, Vector3(0.1, 0.04, 0.16), Vector3(0, 0.74, -0.18), wing, Vector3(0.5, 0, 0))   # 尾巴

## 假獵物（舊的道具，已經換成鳥叫；留著模型給以前的截圖、測試用）：一隻蹲著的棕色兔子（頭朝 +Z）
static func decoy(root: Node3D) -> void:
	var fur := toon(Color(0.62, 0.42, 0.24))
	var dark := toon(Color(0.45, 0.28, 0.16))
	var pale := toon(Color(0.93, 0.86, 0.74))
	var eye := toon(Color(0.08, 0.06, 0.05))
	box(root, Vector3(0.46, 0.3, 0.62), Vector3(0, 0.25, -0.04), fur)            # 身體
	box(root, Vector3(0.36, 0.14, 0.4), Vector3(0, 0.1, -0.12), fur)              # 後腿
	box(root, Vector3(0.3, 0.28, 0.3), Vector3(0, 0.48, 0.26), fur)               # 頭
	box(root, Vector3(0.16, 0.1, 0.06), Vector3(0, 0.42, 0.42), pale)             # 嘴邊
	box(root, Vector3(0.05, 0.04, 0.03), Vector3(0, 0.47, 0.45), toon(Color(0.9, 0.5, 0.55)))  # 鼻子
	box(root, Vector3(0.05, 0.06, 0.03), Vector3(-0.1, 0.53, 0.41), eye)
	box(root, Vector3(0.05, 0.06, 0.03), Vector3(0.1, 0.53, 0.41), eye)
	box(root, Vector3(0.1, 0.32, 0.07), Vector3(-0.09, 0.76, 0.22), dark, Vector3(-0.25, 0, 0.25))   # 耳朵
	box(root, Vector3(0.1, 0.32, 0.07), Vector3(0.09, 0.76, 0.22), dark, Vector3(-0.25, 0, -0.25))
	box(root, Vector3(0.05, 0.22, 0.03), Vector3(-0.09, 0.76, 0.26), pale, Vector3(-0.25, 0, 0.25))  # 耳朵裡面
	box(root, Vector3(0.05, 0.22, 0.03), Vector3(0.09, 0.76, 0.26), pale, Vector3(-0.25, 0, -0.25))
	ball(root, 0.09, Vector3(0, 0.3, -0.38), pale)                                # 尾巴
	box(root, Vector3(0.08, 0.06, 0.12), Vector3(-0.1, 0.03, 0.2), fur)           # 前腳
	box(root, Vector3(0.08, 0.06, 0.12), Vector3(0.1, 0.03, 0.2), fur)

## 引路點：插在地上的小旗子（label 另外加）
static func guide(root: Node3D) -> void:
	var pole := toon(Color(0.95, 0.82, 0.25))
	var flag := toon(Color(0.9, 0.25, 0.18))
	box(root, Vector3(0.07, 1.0, 0.07), Vector3(0, 0.5, 0), pole)
	ball(root, 0.06, Vector3(0, 1.02, 0), pole)
	# 三角旗：三條越來越短的布疊出來
	box(root, Vector3(0.05, 0.1, 0.42), Vector3(0, 0.9, 0.23), flag)
	box(root, Vector3(0.05, 0.08, 0.3), Vector3(0, 0.81, 0.17), flag)
	box(root, Vector3(0.05, 0.07, 0.16), Vector3(0, 0.74, 0.1), flag)
	box(root, Vector3(0.24, 0.04, 0.24), Vector3(0, 0.02, 0), toon(Color(0.42, 0.3, 0.16)))  # 插進土裡的小土堆

## 外婆的籃子：編織籃、紅格子布、提把，冒出一條麵包
static func basket(root: Node3D) -> void:
	var wicker := toon(Color(0.72, 0.52, 0.28))
	var weave := toon(Color(0.56, 0.38, 0.18))
	var cloth := toon(Color(0.86, 0.24, 0.22))
	var check := toon(Color(0.97, 0.94, 0.88))
	box(root, Vector3(0.5, 0.3, 0.36), Vector3(0, 0.15, 0), wicker)
	for y in [0.07, 0.17, 0.27]:
		box(root, Vector3(0.52, 0.035, 0.38), Vector3(0, y, 0), weave)          # 編織的紋
	box(root, Vector3(0.54, 0.05, 0.4), Vector3(0, 0.31, 0), cloth)
	for k in 3:
		box(root, Vector3(0.08, 0.052, 0.08), Vector3(-0.16 + 0.16 * k, 0.315, 0.1 if k % 2 == 0 else -0.1), check)
	box(root, Vector3(0.24, 0.1, 0.1), Vector3(0.1, 0.38, -0.04), toon(Color(0.86, 0.62, 0.3)), Vector3(0, 0.4, 0.35))  # 麵包
	box(root, Vector3(0.05, 0.34, 0.05), Vector3(-0.2, 0.47, 0), wicker)
	box(root, Vector3(0.05, 0.34, 0.05), Vector3(0.2, 0.47, 0), wicker)
	box(root, Vector3(0.45, 0.05, 0.05), Vector3(0, 0.64, 0), wicker)

# ---------------------------------------------------------------- 結算卡用的小圖（只拍成圖示，不放到場上）

## 一棵樹（跟場上可砍的樹同一個樣子：樹幹＋兩層方塊樹冠）
static func tree(root: Node3D) -> void:
	box(root, Vector3(0.28, 2.4, 0.28), Vector3(0, 1.2, 0), toon(Color(0.40, 0.26, 0.14)))
	box(root, Vector3(1.7, 1.15, 1.7), Vector3(0, 2.75, 0), toon(Color(0.33, 0.58, 0.24)))
	box(root, Vector3(1.15, 0.85, 1.15), Vector3(0, 3.45, 0), toon(Color(0.42, 0.68, 0.3)))

## 燒成焦炭的樹樁
static func stump(root: Node3D) -> void:
	box(root, Vector3(0.36, 1.3, 0.36), Vector3(0, 0.65, 0), toon(Color(0.16, 0.12, 0.1)))
	box(root, Vector3(0.14, 0.55, 0.14), Vector3(0.12, 1.45, 0.02), toon(Color(0.12, 0.09, 0.08)), Vector3(0, 0, -0.5))
	box(root, Vector3(0.9, 0.08, 0.9), Vector3(0, 0.04, 0), toon(Color(0.22, 0.2, 0.2)))
	ball(root, 0.09, Vector3(-0.1, 1.3, 0.12), toon(Color(1.0, 0.45, 0.1)))   # 還在悶燒的火星

## 被砍倒的樹（橫躺的樹幹＋樹樁）
static func log_down(root: Node3D) -> void:
	var bark := toon(Color(0.40, 0.26, 0.14))
	box(root, Vector3(0.34, 0.4, 0.34), Vector3(0, 0.2, 0), bark)
	box(root, Vector3(0.3, 0.06, 0.3), Vector3(0, 0.42, 0), toon(Color(0.86, 0.7, 0.45)))     # 年輪
	box(root, Vector3(2.0, 0.28, 0.28), Vector3(1.25, 0.14, 0.2), bark)
	box(root, Vector3(1.0, 0.8, 1.0), Vector3(2.5, 0.4, 0.2), toon(Color(0.33, 0.58, 0.24)))

## 小紅帽（跟木屋裡那個同一個樣子）
static func hood(root: Node3D) -> void:
	var skin := toon(Color(0.96, 0.78, 0.66))
	var red := toon(Color(0.84, 0.10, 0.13))
	box(root, Vector3(0.32, 0.62, 0.24), Vector3(0, 0.55, 0), toon(Color(0.45, 0.16, 0.22)))
	box(root, Vector3(0.38, 0.75, 0.30), Vector3(0, 0.62, -0.04), red)
	box(root, Vector3(0.24, 0.24, 0.24), Vector3(0, 1.08, 0), skin)
	box(root, Vector3(0.05, 0.05, 0.02), Vector3(-0.06, 1.1, 0.12), toon(Color(0.1, 0.07, 0.06)))
	box(root, Vector3(0.05, 0.05, 0.02), Vector3(0.06, 1.1, 0.12), toon(Color(0.1, 0.07, 0.06)))
	box(root, Vector3(0.42, 0.16, 0.42), Vector3(0, 1.24, 0), red)
	box(root, Vector3(0.2, 0.12, 0.2), Vector3(0.26, 0.42, 0.16), toon(Color(0.58, 0.38, 0.16)))

## 一團火
static func flame(root: Node3D) -> void:
	for spec in [[0.42, 1.2, Vector3(0, 0.6, 0), Color(1.0, 0.38, 0.06)], [0.24, 0.75, Vector3(0.04, 0.42, 0.3), Color(1.0, 0.82, 0.25)]]:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.02
		cm.bottom_radius = spec[0]
		cm.height = spec[1]
		cm.radial_segments = 10
		mi.mesh = cm
		var m := StandardMaterial3D.new()
		m.albedo_color = spec[3]
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = m
		mi.position = spec[2]
		root.add_child(mi)

## 水桶：Kenney 的木桶模型（放大一點），桶口有一圈水花
static func bucket(root: Node3D) -> Node3D:
	var ps := load("res://levels/forest/assets/kenney_survival/bucket.glb") as PackedScene
	var n := Node3D.new()
	root.add_child(n)
	if ps:
		var m := ps.instantiate() as Node3D
		m.scale = Vector3.ONE * 3.2
		n.add_child(m)
	return n

## 道具欄圖示；還沒拍（或檔案不見）就回傳 null，道具欄會畫原本的圓圈
static func icon(id: String) -> Texture2D:
	var path := "res://levels/forest/assets/icons/%s.png" % id
	if ResourceLoader.exists(path):
		return load(path)
	return null
