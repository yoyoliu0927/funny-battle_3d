extends Node
## 攤位模式（園遊會、devJam 現場試玩用）
##
## 怎麼開：
##   桌機：bash tools/booth.sh               （建議：存檔放在另一個資料夾，換人清存檔不會清到自己的）
##         或 Godot --path . -- --booth       （直接加參數也行，但換人時只清記憶體裡的進度，不刪存檔）
##   網頁版：網址後面加 ?booth                （清的是這個瀏覽器裡這個遊戲的存檔）
##
## 攤位模式的規則：
##   1. 不經過標題、開場、農莊，一開就進冰羽踏雪第 1 關；路線只有冰羽踏雪 1 → 2 → 3，
##      第 3 關過關按 Enter →「謝謝試玩！」→ 清存檔、回第 1 關給下一位
##   2. 鎖住 M（回地圖）和 Esc（暫停選單裡可以回地圖）：路人不會跑到農莊亂逛
##   3. 45 秒沒人碰：清存檔、回第 1 關自動示範（輪流：照參考解法過關、什麼都不放被抓去烤），
##      畫面上寫「你是神，但不能出手」「按任意鍵開始玩」；一碰（按鍵或點滑鼠）就從第 1 關重新開始
##   4. 組員換人：按 F9 立刻清存檔、回第 1 關（不用等 45 秒）
##
## 戰局（scripts/battle/battle_base.gd）在 _ready 時呼叫 Booth.attach(self)；開場（scripts/intro.gd）呼叫 Booth.boot()

const Progress := preload("res://scripts/progress.gd")
const Registry := preload("res://scripts/registry.gd")
const UIStyle := preload("res://scripts/ui/ui_style.gd")

const ROUTE := ["ice/1", "ice/2", "ice/3"]   # 攤位只開這幾關（評審建議：冰 2 的「連環撞！」最好看）
const IDLE_SECONDS := 45.0                  # 多久沒人碰就回去示範
const STAFF_RESET_KEY := KEY_F9             # 組員換人用：立刻清存檔、回第 1 關
const DEMO_START := 2.5                     # 示範：進場後幾秒開打
const DEMO_HOLD := 9.0                      # 示範：結束後停幾秒再重來一次
## 示範用的參考解法：小關 id → [[道具序號, x, z], …]（準備階段放；levels/ice/tests/play.gd 驗過會贏）
const DEMO_PLANS := {
	"ice/1": [[0, -1.5, -3.25]],
	"ice/2": [[0, -4.5, -6.8]],      # 第 2 關的進階解法：一片香蕉皮，阿土撞阿水再撞守衛，三人同洞（「連環撞！」）
}
## 示範輪播：冰 1 照解法過關 → 冰 1 什麼都不放（烤家豪）→ 冰 2 連環撞（評審：示範只輪冰 1）
const DEMO_ROTATION := [["ice/1", true], ["ice/1", false], ["ice/2", true]]
const RESCUE_SCRIPT := "res://levels/ice/rescue_battle.gd"   # 冰雪島記在記憶體裡的星星、教學（換人要忘掉）
## 換人時刪掉的存檔（只在 tools/booth.sh 開的、或網頁版才刪；settings.cfg 是音量和畫質，不刪）
const WIPE_FILES := ["user://progress.cfg", "user://journal.cfg", "user://wardrobe.cfg"]

static var _on := -1                         # -1＝還沒判斷

var bt: Node                                 # 這一關的戰局
var _attract := false                        # 正在自動示範
var _idle := 0.0
var _t := 0.0
var _started := false
var _end_t := 0.0
var _leaving := false
var _banner: CanvasLayer
var _banner_big: Control                     # 上方的大紙條（準備、結束時）
var _banner_small: Control                   # 開打中改成下方的小膠囊（不擋「撲通！」那些特寫）

## 現在是不是攤位模式（--booth 參數，或網頁版網址有 booth）
static func on() -> bool:
	if _on < 0:
		var yes := "--booth" in OS.get_cmdline_user_args() or "--booth" in OS.get_cmdline_args()
		if not yes and OS.has_feature("web"):
			var q = JavaScriptBridge.eval("window.location.search + window.location.hash", true)
			yes = q is String and String(q).contains("booth")
		_on = 1 if yes else 0
	return _on == 1

## 存檔在隔離的資料夾（tools/booth.sh 設的）或網頁版：換人時可以真的刪檔
static func _sandboxed() -> bool:
	return OS.has_feature("web") or OS.get_environment("FUNNY_BOOTH_SANDBOX") == "1"

static func is_last(stage_id: String) -> bool:
	return stage_id == ROUTE[ROUTE.size() - 1]

static func in_route(stage_id: String) -> bool:
	return stage_id in ROUTE

## 換下一位：清掉這一位的進度（存檔、記憶體裡的星星和看過的教學）
static func wipe() -> void:
	if _sandboxed():
		for p in WIPE_FILES:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
		Progress.reload()
	else:
		Progress.forget()
	if ResourceLoader.exists(RESCUE_SCRIPT):
		var rs = load(RESCUE_SCRIPT)
		if rs and rs.has_method("booth_forget"):
			rs.booth_forget()

## 回到路線的第一關（attract＝自動示範：照輪播挑這一次示範哪一關、放不放）
static func restart(tree: SceneTree, attract := false) -> void:
	wipe()
	var id: String = ROUTE[0]
	if attract:
		var n := int(Engine.get_meta("booth_demo_n", 0))
		Engine.set_meta("booth_demo_n", n + 1)
		var pick: Array = DEMO_ROTATION[n % DEMO_ROTATION.size()]
		id = String(pick[0])
		Engine.set_meta("booth_demo_solve", bool(pick[1]))
	var st := _stage(id)
	if st.is_empty():
		return
	Engine.set_meta("booth_attract", attract)
	Engine.set_meta("next_scene", st.scene)
	Engine.set_meta("stage_id", st.id)
	tree.paused = false
	Engine.time_scale = 1.0
	tree.change_scene_to_file("res://scenes/loading.tscn")

## 一開遊戲（開場場景的 _ready）：攤位模式就直接進第一關，回傳 true
static func boot(tree: SceneTree) -> bool:
	if not on():
		return false
	tree.process_frame.connect(func(): restart(tree, false), CONNECT_ONE_SHOT)
	return true

static func _stage(id: String) -> Dictionary:
	for ch in Registry.chapters():
		for st in ch.stages:
			if String(st.id) == id and String(st.scene) != "":
				return st
	return {}

## 戰局建好時呼叫：攤位模式才掛上這個節點
static func attach(battle: Node) -> void:
	if not on():
		return
	var n: Node = load("res://scripts/booth.gd").new()
	n.name = "Booth"
	n.bt = battle
	battle.add_child(n)

# ================================================================== 掛在戰局底下的那一個

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS       # 暫停中也要算閒置時間
	_attract = bool(Engine.get_meta("booth_attract", false)) and in_route(String(bt.get("stage_id")))
	Engine.set_meta("booth_attract", false)
	if _attract:
		# 示範不跑新手教學（教學會停住畫面等人按）；換真人玩的時候 wipe() 會再把教學打開
		var rs = load(RESCUE_SCRIPT) if ResourceLoader.exists(RESCUE_SCRIPT) else null
		if rs and rs.has_method("booth_skip_tut"):
			rs.booth_skip_tut(String(bt.get_parent().scene_file_path))
		_build_banner()

func _process(dt: float) -> void:
	if _leaving:
		return
	dt = minf(dt / maxf(Engine.time_scale, 0.01), 0.1)   # 真實時間（慢動作、快轉都不影響）
	if not _attract:
		_idle += dt
		if _idle >= IDLE_SECONDS:
			_leaving = true
			restart(get_tree(), true)
		return
	_t += dt
	if _banner:
		# 大紙條只在準備階段：開打和結束都換成下方小膠囊（評審第 6 輪：結尾的特寫被大紙條蓋住「唉……可以回家了嗎」）
		var prep := int(bt.get("phase")) == 0
		_banner_big.visible = prep
		_banner_small.visible = not prep
		var k := 1.0 + 0.04 * sin(_t * 3.2)
		_banner_big.scale = Vector2(k, k)
	if not _started and _t >= DEMO_START and int(bt.get("phase")) == 0:
		_started = true
		_play_demo()
	if _started and int(bt.get("phase")) == 2:
		_end_t += dt
		if _end_t >= DEMO_HOLD:
			_leaving = true
			restart(get_tree(), true)

## 示範：照輪播（DEMO_ROTATION）照參考解法過關（看特寫、連環撞），或什麼都不放（看烤家豪）
func _play_demo() -> void:
	var plan: Array = DEMO_PLANS.get(String(bt.get("stage_id")), [])
	if bool(Engine.get_meta("booth_demo_solve", true)):
		for p in plan:
			var i := int(p[0])
			var w: Node = bt.get("world")
			var pos := Vector3(float(p[1]), 0.0, float(p[2]))
			if w and w.has_method("height_at"):
				pos.y = float(w.height_at(pos.x, pos.z))
			bt.cooldowns[i] = 0.0
			bt.cast(i, pos)
	bt.start()

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).physical_keycode == STAFF_RESET_KEY:
		if not _leaving:
			_leaving = true
			get_viewport().set_input_as_handled()
			restart(get_tree(), false)              # 組員換人：清存檔、回第 1 關
		return
	var touched := false
	if e is InputEventKey and e.pressed and not e.echo:
		touched = true
	elif e is InputEventMouseButton and e.pressed:
		touched = true
	elif e is InputEventMouseMotion and (e as InputEventMouseMotion).relative.length() > 6.0:
		touched = not _attract                        # 示範中滑鼠被碰一下不算（桌上震動），要按鍵或點一下
	if not touched:
		return
	if _attract and _t < 0.6:
		return            # 示範剛換場景的一瞬間：系統可能送一個假的按鍵（輸入法、視窗切換），不算有人來了
	_idle = 0.0
	if _attract and not _leaving:
		_leaving = true
		get_viewport().set_input_as_handled()
		restart(get_tree(), false)                   # 有人來了：從第 1 關重新開始（新手教學會出現）

## 示範中的紙條：準備、結束時上方一張大的（遠遠就看得到那句話），開打中換成下方一顆小膠囊（不擋特寫）
func _build_banner() -> void:
	_banner = CanvasLayer.new()
	_banner.layer = 40
	add_child(_banner)
	var p := PanelContainer.new()
	UIStyle.sticky(p, -0.015)
	var s := UIStyle._box(UIStyle.STICKY, UIStyle.STICKY_EDGE, 10, 3)
	s.content_margin_left = 44
	s.content_margin_right = 44
	s.content_margin_top = 14
	s.content_margin_bottom = 18
	p.add_theme_stylebox_override("panel", s)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	# 評審：走道上的人兩公尺外要看得到「你是神，但不能出手」，所以這一句最大；開始玩的方法放第二行
	var a := Label.new()
	a.text = "你是神，但不能出手"
	a.label_settings = UIStyle.ls(48, UIStyle.INK)
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(a)
	var b := Label.new()
	b.text = "只能讓路上剛好多一片香蕉皮\n按任意鍵或點一下開始玩"
	b.label_settings = UIStyle.ls(26, Color(UIStyle.INK, 0.85))
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(b)
	_banner.add_child(p)
	# 放右上角：正中間會蓋住冰雪第 1 關籠子上的「救我！」（評審第 4 輪），左上角留給「把香蕉皮丟到紅線上」
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.offset_right = -24
	p.offset_top = 24
	p.resized.connect(func(): p.pivot_offset = p.size * 0.5)
	_banner_big = p
	var pill := Label.new()
	pill.text = "按任意鍵或點一下開始玩"
	pill.label_settings = UIStyle.ls(26, UIStyle.INK)
	UIStyle.pill(pill)
	_banner.add_child(pill)
	pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	pill.offset_bottom = -28
	pill.visible = false
	_banner_small = pill

# ================================================================== 戰局問的

## 第 3 關過關按 Enter：謝謝試玩、換下一位
func thanks_and_restart() -> void:
	if _leaving:
		return
	_leaving = true
	if bt.has_method("toast"):
		bt.toast("謝謝試玩！換下一位", 2.0)
	await get_tree().create_timer(2.0, true, false, true).timeout
	restart(get_tree(), false)
