extends "res://scripts/items/item.gd"
## 點一下機關就觸發一次。風的作用由各關決定，不能直接對人施放。
const PixelIcon := preload("res://levels/liuchiyu/items/pixel_icon.gd")

var hint := "點一下沙地或機關就能起風"
var no_direct := true

func _init() -> void:
	id = "wind"
	name = "風"
	tutorial = "用左鍵點一下沙地或機關。\n沙子會向四周揚起，讓附近的敵人暫時看不見。\n風不能直接吹人。"
	color = Color(0.75, 0.92, 1.0)
	radius = 6.0
	cooldown = 0.25
	# 像素風圖示：三道捲起來的風
	icon = PixelIcon.make([
		".............",
		".....WWW.....",
		"....W...W....",
		"........W....",
		"WWWWWWWW.....",
		".............",
		".........BB..",
		"........B..B.",
		"...........B.",
		".BBBBBBBBBB..",
		".............",
		"..WWWWWW.W...",
		"........W....",
	], {"W": Color(0.96, 0.99, 1.0), "B": Color(0.62, 0.86, 1.0)})

## 風作用在機關上，火山、樹幹和風車都不屬於可行走地面。
func placement_error(_bt, _p: Vector3) -> String:
	return ""

func cast(bt, p: Vector3) -> void:
	bt.gust(p)
	var fx := CPUParticles3D.new()
	fx.one_shot = true
	fx.amount = 28
	fx.lifetime = 0.42
	fx.explosiveness = 0.88
	fx.direction = Vector3.RIGHT
	fx.spread = 180.0
	fx.flatness = 1.0
	fx.gravity = Vector3.UP * 2.0
	fx.initial_velocity_min = 6.0
	fx.initial_velocity_max = 12.0
	fx.particle_flag_align_y = true
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.045, 0.75, 0.045)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mesh.material = mat
	fx.mesh = mesh
	bt.fx_root.add_child(fx)
	fx.global_position = p + Vector3.UP * 0.65
	fx.finished.connect(fx.queue_free)
	fx.emitting = true
