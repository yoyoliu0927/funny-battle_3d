extends Control
## 漫畫狀聲字：白底鋸齒爆炸框＋米色粗框字，跟冰雪島的「撲通！」同一個樣子。
## 冰雪島的是 3D 字（levels/ice/rescue_battle.gd 的 pop_label）；這個畫在 2D：
## 不會被樹擋住，也不會被各關的畫面濾鏡（霧山楓燃的筆刷）染色。評審：南方的「偷襲！」是淡淡的土黃字，看不到。
##
## 用法（事件發生時呼叫一次，不要每一畫面叫）：
##   const ComicPop := preload("res://scripts/ui/comic_pop.gd")
##   ComicPop.spawn(self, camera, f.pos + Vector3(0, 2.2, 0), "偷襲！", f)   # 最後一個參數：跟著誰（可省）
## 字會跟著那個人（或那個點）在畫面上的位置，從 1.3 倍彈回來、往上飄一點、最後淡掉，然後自己刪掉。

const UIStyle := preload("res://scripts/ui/ui_style.gd")
const LIFE := 1.25               # 停幾秒（最後 0.3 秒淡掉）
const FONT_PX := 50              # 字多大（遊戲畫面 1600×900 的座標）
const FILL := Color("fff8e4")    # 爆炸框的底色（跟冰雪島一樣）
const EDGE := Color("3b2a20")    # 框線、字的外框（手帳的墨色）
const TEXT := Color("fff1cf")    # 字（冰雪島的米色）
const MAX_AT_ONCE := 2           # 畫面上同時最多幾個（評審第 5 輪：一次五、六個疊在一起，家豪被蓋住）

static var _burst: ImageTexture
static var _layers := {}         # 每個場景一層放字的 CanvasLayer

var cam: Camera3D
var at := Vector3.ZERO
var follow: Node3D               # 跟著這個人（有 pos 就用 pos，沒有用 global_position）
var follow_dy := 2.2
var text := ""
var tilt := 0.0
var _t := 0.0
var _w := 0.0

## 把這個場景畫面上的狀聲字全部收掉（例如「過關！」便條紙出來的時候）
static func clear(owner_node: Node) -> void:
	if owner_node == null or not owner_node.is_inside_tree():
		return
	var scene := owner_node.get_tree().current_scene if owner_node.get_tree().current_scene else owner_node
	var layer: CanvasLayer = _layers.get(scene.get_instance_id())
	if layer and is_instance_valid(layer):
		for c in layer.get_children():
			c.queue_free()

## 跳一個狀聲字。owner：場景裡的任何節點（字會放在那個場景自己的一層）；cam：現在的鏡頭
static func spawn(owner_node: Node, camera: Camera3D, world_pos: Vector3, word: String, who: Node3D = null) -> Control:
	if owner_node == null or camera == null or not owner_node.is_inside_tree():
		return null
	var scene := owner_node.get_tree().current_scene if owner_node.get_tree().current_scene else owner_node
	var layer: CanvasLayer = _layers.get(scene.get_instance_id())
	if layer == null or not is_instance_valid(layer):
		layer = CanvasLayer.new()
		layer.layer = 18
		layer.name = "ComicPops"
		scene.add_child(layer)
		_layers[scene.get_instance_id()] = layer
	# 那個人在畫面外：不跳（不然字被推到畫面邊緣）
	var sp := camera.unproject_position(world_pos)
	var vs := owner_node.get_viewport().get_visible_rect().size
	if camera.is_position_behind(world_pos) or sp.x < 0.0 or sp.y < 0.0 or sp.x > vs.x or sp.y > vs.y:
		return null
	# 同一個字還在畫面上：不再跳一個（「看不見！」「電到了！」一次好幾個人中招時只跳一次）
	var live: Array = []
	for old in layer.get_children():
		if old.is_queued_for_deletion():
			continue
		if String(old.get("text")) == word:
			return null
		live.append(old)
	# 最多同時兩個：新的來了，最舊的先收掉
	while live.size() >= MAX_AT_ONCE:
		(live.pop_front() as Node).queue_free()
	var c: Control = load("res://scripts/ui/comic_pop.gd").new()
	c.cam = camera
	c.at = world_pos
	c.follow = who
	if who:
		var base: Vector3 = who.get("pos") if who.get("pos") != null else who.global_position
		c.follow_dy = world_pos.y - base.y
	c.text = word
	c.tilt = 0.08 if (layer.get_child_count() % 2 == 0) else -0.07
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(c)
	return c

func _ready() -> void:
	var f := UIStyle.font()
	_w = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX).x if f else FONT_PX * text.length()
	size = Vector2(_w * 1.25 + FONT_PX * 1.1, FONT_PX * 2.1)
	pivot_offset = size * 0.5
	rotation = tilt
	_place()

func _process(dt: float) -> void:
	_t += dt
	if _t >= LIFE:
		queue_free()
		return
	_place()
	var pop := 1.0 + 0.3 * clampf(1.0 - _t / 0.12, 0.0, 1.0)      # 剛出現時從 1.3 倍彈回來
	scale = Vector2(pop, pop)
	modulate.a = clampf((LIFE - _t) / 0.3, 0.0, 1.0)

## 位置：跟著的人（或那個點）在畫面上，往上飄一點；碰到畫面邊往內推
func _place() -> void:
	if cam == null or not is_instance_valid(cam):
		return
	var p := at
	if follow and is_instance_valid(follow):
		var base: Vector3 = follow.get("pos") if follow.get("pos") != null else follow.global_position
		p = base + Vector3(0, follow_dy, 0)
	if cam.is_position_behind(p):
		visible = false
		return
	var vs := get_viewport_rect().size
	var raw := cam.unproject_position(p)
	# 那個人在畫面外：不畫（不然好幾個字被推到畫面邊緣疊在一起，評審第 5 輪前自己看到的）
	if raw.x < -40.0 or raw.y < -40.0 or raw.x > vs.x + 40.0 or raw.y > vs.y + 40.0:
		visible = false
		return
	visible = true
	var s := raw - Vector2(0, 18.0 + 26.0 * _t)
	s.x = clampf(s.x, size.x * 0.5 + 12.0, vs.x - size.x * 0.5 - 12.0)
	s.y = clampf(s.y, size.y * 0.5 + 12.0, vs.y * 0.78 - size.y * 0.5)      # 不壓到畫面最下面的道具格、愛心
	position = s - size * 0.5

func _draw() -> void:
	draw_texture_rect(_burst_tex(), Rect2(Vector2.ZERO, size), false)
	var f := UIStyle.font()
	if f == null:
		return
	var base := Vector2((size.x - _w) * 0.5, size.y * 0.5 + FONT_PX * 0.36)
	draw_string_outline(f, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX, 14, EDGE)
	draw_string(f, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX, TEXT)

## 爆炸框（漫畫的鋸齒框）：跟冰雪島 _burst_tex() 同一個畫法，程式畫一次之後重複用
static func _burst_tex() -> Texture2D:
	if _burst == null:
		var w := 384
		var h := 192
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color(1, 1, 1, 0))
		for y in h:
			for x in w:
				var nx := (x + 0.5 - w * 0.5) / (w * 0.5)
				var ny := (y + 0.5 - h * 0.5) / (h * 0.5)
				var r := sqrt(nx * nx + ny * ny)
				var k := fposmod(atan2(ny, nx * 1.25) / TAU * 16.0, 1.0)
				var lim := 0.7 + 0.27 * absf(k * 2.0 - 1.0)
				if r > lim:
					continue
				var c := EDGE if r > lim - 0.055 else FILL
				img.set_pixel(x, y, Color(c.r, c.g, c.b, 0.96))
		_burst = ImageTexture.create_from_image(img)
	return _burst
