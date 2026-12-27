extends "res://levels/ice/billiards_battle.gd"
## 【救企鵝＋整人清單】
##
## 一眼就懂：籠子裡的企鵝在喊「救我！」。家豪會沿著地上的黃色虛線自己走過去開籠子。
## 工人的衝刺路線一開始就畫在地上（紅色虛線，終點紅叉＝他要在那裡抓家豪）。
## 守衛站著不動；家豪走進紅圈，他就會沿紅色箭頭撲過去。
## 你要在準備階段想好：香蕉皮丟在路線的哪一段，工人就會往那一段的方向滑出去。
##
##   - 香蕉皮：在冰上奔跑的工人踩到會沿著「那一段路線的方向」直線滑出去
##              進冰洞出局；撞到別人會把別人一起撞出去（連環撞）；撞到雪人會停；滑到雪地就停
##   - 準備階段拿著香蕉皮、瞄在紅線上：黃線畫出他會滑到哪（只畫到第一次撞到東西為止）
##   - 已經放下的香蕉皮：淡淡標出它真正的結果
##   - 整人清單（左上角）：做到就打勾，勾幾項就是幾顆星
## 小關的 battle.gd：extends 這個檔案，設定 _make_items()、_enemy_specs()、_checklist()、_how_to()。
## 工人：rusher(名字, 出生點, [衝刺路線點…])；守衛：guard(名字, 位置)。

const UISkin := preload("res://scripts/ui/ui_style.gd")
const WebPerf := preload("res://scripts/web_perf.gd")   # 只用來問現在的畫質等級（_line_turn）
const BODY_K := 1.1            # 工人放大（畫面上角色要夠大）；Q 版小人含安全帽大約 2.9 公尺高
const BIRD_WALK := 2.3         # 家豪走路的速度
const BIRD_RUN := 4.5          # 擋路的人都解決了：家豪衝向籠子
const RUSH_SPEED := 2.1        # 工人衝刺的速度
const CATCH := 1.1             # 碰到家豪的距離
const LUNGE_R := 2.6           # 守衛撲過來的距離
const CAGE_REACH := 2.7        # 籠子變大了，走到籠門前就算
const ON_ROUTE := 0.5          # 香蕉皮離路線多近算「在路線上」：要比 PEEL_STEP 小，不然準心是綠的、工人卻直接走過去
const LIFT_TIME := 0.9         # 被抓住之後拎起來晃多久才結束
const WIN_SHOW := 2.8          # 過關演出幾秒後才跳結算
const HAT_Y := 2.45            # 雪人頭扣在工人頭上的高度（貼著頭頂）
const PILE_R := 1.9
const PEEL_STEP := 0.55        # 走到離香蕉皮這麼近就踩到（跟 banana_item 的 PEEL_RADIUS 一樣）
const HANG := 1.05            # （舊）手到家豪腳底的距離
const BIRD_K := 1.85           # 家豪的外觀放大幾倍（原本 1.6）
const HOOD_Y := 0.72           # 家豪帽兜（後頸）的高度（模型自己的座標）            # 滑停在雪堆這麼近的地方，就倒栽進雪堆

var path: Array = []
var path_i := 0
var falls := 0
var caroms := 0
var _done := {}
var _list_layer: CanvasLayer
var _list_label: Label
var _how_label: Label
var _goal_label: Label
var _path_line: MeshInstance3D
var _route_line: MeshInstance3D
var _peel_line: MeshInstance3D
var _bird_tag: Label3D
var _bird_ring: MeshInstance3D
var _cut_cam: Camera3D
var _cut_t := 0.0              # 特寫還剩幾秒（遊戲時間）
var _ended_t := 0.0            # 結束後過了幾秒（遊戲時間）
var _summary_pending := false
var _hint_until := 0
var _caught_by := ""
var _catcher: Fighter
var _ran := false
## 預告完整度：true＝畫出滑到哪、結果是什麼（教學關）；false＝只畫方向箭頭（後面的關卡自己想）
var preview_full := true
var _new_stars: Array = []
var _help_gated := false        # 已經把「結算時不開教學彈窗」接到共用的教學彈窗上了
var _guard_labels := {}        # 守衛 -> 「撲」字
var _stars := {}               # 暈倒的人 -> 頭上轉圈的星星 [Label3D x3]
var _vb: Array = []            # 要畫的三角形：[顏色, 頂點, 顏色, 頂點…]（沒有頂點就不開 surface）
var _recap_t := 0.0            # 過關前「今日最佳」受害者特寫還剩幾秒
var _told_giveup := false
var _miss_text := ""            # 時機差一點時：晚了／早了幾秒（寫進失敗提示）
## 第 3 關（時機）：紅線上每 1 秒標一個點；瞄準時標出「他踩到的那一刻，別人在哪」
var show_timing := false      # 舊的總開關（stage_11）：下面的輔助全開＋開場示範
## 時機輔助，各自開關（關卡在 _level_setup() 設）
var aid_cross_mark := false       # 交叉點的地上標記
var aid_ghost := false            # 瞄準「滑的人」的紅線時：穿越的人的剪影、滑行道、圓盤
var aid_last_try := 0             # 重來後留幾個「上次的記號」
var aid_tab_seconds := false      # Tab 俯視：紅線上的秒數刻度
var aid_demo := false             # 開場示範
var aid_after_first_star := false # true＝交叉點標記和剪影要拿過第一顆星之後才出現
var timing_slider := ""           # 滑的人的名字（空白＝第一個工人）
var timing_crosser := ""          # 穿越的人的名字（空白＝第二個工人）
## 台詞（空白＝預設）
var win_line := ""
var caught_line := ""
var _time_labels: Array = []
var _ghost_label: Label3D
var _reroute_label: Label3D
var _cross_label: Label3D
var _top_cam: Camera3D
var _cross_lead: Array = []
var _victim_in_shot := false
var _phase_mode := ""
var _follow: Fighter             # 滑行特寫要跟著誰
var _follow_off := Vector3.ZERO
var _card: Control               # 結算卡的內容
var _how_tab: Control            # 「怎麼玩」收起來後的小入口（圓的 ? ＋ H 鍵帽並排）：按 H 看這一關的提示
var _how_new: Control            # 「?」右上角的小紅點：輸了之後剛打開一張新提示、還沒看過
var _how_panel: Control          # 便利貼
var _how_row: HBoxContainer
var _pending_line := ""          # 過關時家豪晚一點才說的台詞
var _prep_t0 := 0.0              # 準備階段開始的時間（開場示範用）
var _demo_labels: Array = []
## 紅色大標題「救出企鵝！」：只有第一關打開（而且只在第一次進來時出現）
var show_goal := false
static var _goal_seen := {}
## 追人繞洞：true＝工人跑完紅線（或被撞停爬起來）改追家豪時，攔截點不會直線穿過「已經開著的洞」
## （原有的冰洞、破掉的薄冰）；每個點都會穿過就坐下「追不上了」。還沒破的薄冰不會繞。撲擊不繞。
var chase_avoids_holes := false
## 測試／截圖用：不用按 Tab 也切到正上方視角
var force_top := false
var _std_focus := Vector3.ZERO
var _std_offset := Vector3(0, 2, 5)
var _reroute_used := false
var _pop_seen := {}            # 「字 + 誰」 -> 上次跳字的時間（0.5 秒內同一個字不重複跳）

## 每一關拿過的星星（這次開遊戲期間累積；不同解法可以分次拿）
static var best_stars := {}

# ---------------------------------------------------------------- 關卡設定用

## 會沿著路線衝過來的工人
func rusher(name: String, spawn: Vector3, rush: Array) -> Dictionary:
	var d := worker(name, [spawn], {"rush": rush})
	d.has_cone = false
	d.reach = 0.6
	d.model = MODEL_WORKER
	return d

## 站著不動、家豪靠近就沿箭頭撲過去的守衛
func guard(name: String, at: Vector3) -> Dictionary:
	var d := worker(name, [at], {"guard": true})
	d.has_cone = false
	d.reach = 0.6
	d.model = MODEL_GUARD
	return d

## 這關的整人清單：[{"id", "text"}]。可用的 id：
##   rescue 救出企鵝　fall1 有人掉進冰洞　fall2 兩個人掉進冰洞　carom 連環撞
##   guard_carom 用連環撞把守衛撞進冰洞　guard_slip 讓守衛自己撲上香蕉皮
##   one_banana 只用 1 片香蕉皮救出　two_banana 只用 2 片
##   snow_hole 戴著雪人頭掉進冰洞　pile 有人倒栽進雪堆
##   first_try 第一次就成功（這次開遊戲以來的第一局）　clean_fall2 不碰雪人、兩個一起泡進冰洞
func _checklist() -> Array:
	return [{"id": "rescue", "text": "救出企鵝"}]

## 左上角「怎麼玩」的說明（每關自己寫）
func _how_to() -> String:
	return ""

## 救企鵝模式不用會自動翻頁的教學框（改用左上角的「怎麼玩」）
func _tutorial_texts() -> Array:
	return []

# ---------------------------------------------------------------- 新手引導：帶玩家真的放一次（格式見 levels/forest/do_guide.gd）

const DoGuide := preload("res://levels/forest/do_guide.gd")
var tut: DoGuide
static var _ice_tut_seen := {}       # 這次開遊戲已經看完（或跳過）教學的關卡

## 這一關的引導步驟；空陣列＝沒有
func _tutorial_steps() -> Array:
	return []

func tut_on() -> bool:
	return tut != null and tut.active()

## 攤位模式換人（scripts/booth.gd）：這次開遊戲記住的星星、過關次數、看過的教學都忘掉
static func booth_forget() -> void:
	best_stars.clear()
	win_count.clear()
	_ice_tut_seen.clear()

## 攤位模式自動示範：這一關先當作看過教學（教學會停住畫面等人按）
static func booth_skip_tut(key: String) -> void:
	_ice_tut_seen[key] = true

func _start_tut() -> void:
	var key := String(get_parent().scene_file_path)
	if _ice_tut_seen.has(key):
		return
	if _automated_run() and not Engine.has_meta("ice_tut_force"):   # 自動測試不跑教學（截圖腳本會設 ice_tut_force）
		return
	var list := _tutorial_steps()
	if list.is_empty():
		return
	tut = DoGuide.new()
	tut.name = "DoGuide"
	add_child(tut)
	tut.finished.connect(func(_skipped): _ice_tut_seen[key] = true)
	tut.begin(self, list)

## 給教學步驟用的小工具
func tut_enemy(n: String) -> Fighter:
	for f in enemies:
		if f.name == n:
			return f
	return null

# ---------------------------------------------------------------- 視角（按 C）和拍立得特寫

const HeroView := preload("res://levels/forest/hero_view.gd")
const PhotoInset := preload("res://levels/forest/photo_inset.gd")
var hero_view: Node
var _inset: CanvasLayer          # 開打後的特寫：旁邊的小照片，主畫面不切走
var _shot_word := ""             # 下一張照片底下寫的字
var _view_hint: Control

func _build_view_toggle() -> void:
	super()
	hero_view = HeroView.new()
	hero_view.name = "HeroView"
	hero_view.setup(player, camera, func() -> Vector3: return bird.node.global_position if bird else player.global_position, _view_area)
	hero_view.back = 7.0             # 冰雪島的人是 Q 版大頭：站遠一點，兩邊衝過來的工人才看得到
	hero_view.up = 2.0
	hero_view.tilt = -0.46
	hero_view.running = func() -> bool: return phase != Phase.PREPARE
	hero_view.facing = _bird_heading
	hero_view.floor_y = func(x: float, z: float) -> float: return world.height_at(x, z)
	hero_view.foes = func() -> Array:
		return enemies.filter(func(f): return f.alive()).map(func(f): return f.pos)
	hero_view.prep_back = 12.5       # 準備時按 C：站遠一點、往下看，他前面的湖面和紅線都看得到
	hero_view.prep_tilt = -0.72
	hero_view.pose = _all_pose
	hero_view.blocked = func() -> bool:
		return phase == Phase.ENDED or defeat_shown or _demo_playing or (_cut_cam != null and _cut_cam.current) or (_top_cam != null and _top_cam.current)
	add_child(hero_view)
	var slip: Label = hero_view._name      # 換視角的小紙條：字數不一樣也擺在正中間
	slip.resized.connect(func() -> void:
		slip.position.x = (slip.get_viewport_rect().size.x - slip.size.x) * 0.5)      # 只搬位置：改左右邊界會把它撐寬
	_inset = PhotoInset.new()
	_inset.name = "PhotoInset"
	_inset.setup(world, bird.node, _keep_clear)
	add_child(_inset)

## 看全場＝一進關的構圖：從斜上方往下看，紅線、黃線、冰洞和所有人剛好裝滿畫面，看得出東西要放哪裡。
## （原本的 camera_start 站得低又遠，畫面有一半是家豪腳下的雪地，紅線擠成一小條）
const ALL_PITCH := -0.86

func _all_pose() -> Transform3D:
	var pts: Array = [bird.start_pos + Vector3(0, 1.8, 0), bird.start_pos + Vector3(0, 0, 1.0), (world.cage as Vector3) + Vector3(0, 2.6, 0)]
	for f in enemies:
		pts.append(f.start_pos + Vector3(0, 2.6, 0))
		for p in f.get_meta("rush", []):
			pts.append(ground(p))
	for q in world.ponds:
		pts.append(ground(Vector3(q.center.x, 0, q.center.y)))
	var d: Vector3 = world.camera_look - world.camera_start
	return hero_view.fit_pose(pts, atan2(-d.x, -d.z), ALL_PITCH, [0.05, 0.05, 0.12, 0.2])   # 下面多留一點給引導的紙條

## 一進關就站到「看全場」的位置
func _start_view() -> void:
	if hero_view != null and phase == Phase.PREPARE and not hero_view.busy and not hero_view.following:
		hero_view._place_player(_all_pose())

# 開打後自動跟著家豪（2026-12-27 使用者：北方的關按下開始就跟著他）。
# 一按 WASD／空白／Shift 就從現在的位置接手自由飛（hero_view.gd 本來就會），之後不會再自己黏回去，按 C 才跟著。
var _auto_wait := false          # 按了開始、還沒飛過去（特寫、開場小劇情正在借鏡頭就先等）
var _auto_view := false          # 這一局是自動跟著的：重來時鏡頭要回到準備時的位置
var _prep_xf := Transform3D.IDENTITY     # 按開始的那一刻，準備用的鏡頭在哪
static var _fly_told := false    # 「WASD 自由飛」只在第一次自動跟著時寫

func _auto_follow_begin() -> void:
	if hero_view == null or camera == null or hero_view.following:     # 準備時自己按了 C：本來就跟著
		return
	_prep_xf = _all_pose() if hero_view.busy else camera.global_transform
	_auto_wait = true
	_auto_view = true

func _auto_follow_tick() -> void:
	if not _auto_wait:
		return
	if phase != Phase.RUNNING or hero_view.following or hero_view._wants_fly():
		_auto_wait = false
		return
	if hero_view.busy or not hero_view._can():
		return
	_auto_wait = false
	hero_view.follow()
	if not _fly_told:
		_fly_told = true
		hero_view._say("跟著家豪（WASD 自由飛）")
		hero_view._name_t = 2.6

## 重來：回到準備時的鏡頭（不然會一直黏在家豪背後，看不到全場、不好放道具）
func _auto_follow_reset() -> void:
	_auto_wait = false
	if not _auto_view:
		return
	_auto_view = false
	hero_view.following = false
	hero_view.busy = false
	hero_view._live = false
	hero_view._freeze_player(false)
	hero_view._place_player(_prep_xf)
	hero_view._name_t = 0.0      # 「跟著家豪」的小紙條一起收掉

## 家豪要往哪走：準備時、剛起步還沒轉過去的時候看路線的下一點，走起來之後看他自己面向哪
func _bird_heading() -> float:
	var to: Vector3 = world.cage
	if path_i < path.size():
		to = ground(path[path_i])
		if flat_dist(to, bird.pos) < 1.0:
			to = ground(path[path_i + 1]) if path_i + 1 < path.size() else world.cage
	if bird.state in ["lifted", "fly", "dead"] or flat_dist(to, bird.pos) < 0.3:
		return bird.yaw
	return atan2(to.x - bird.pos.x, to.z - bird.pos.z)

## 照片不能蓋到的地方 [畫面上的點, 多重要]：家豪、他接下來要走的路、籠子、正在滑的人
func _keep_clear() -> Array:
	var out: Array = []
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return out
	var add := func(p: Vector3, w: float) -> void:
		if not cam.is_position_behind(p):
			out.append([cam.unproject_position(p), w])
	add.call(bird.pos + Vector3(0, 0.9, 0), 6.0)
	add.call(bird.pos + Vector3(0, 2.4, 0), 6.0)
	var from: Vector3 = bird.pos
	for i in range(path_i, path.size() + 1):
		var to: Vector3 = ground(path[i]) if i < path.size() else world.cage
		for k in 3:
			add.call(from.lerp(to, (k + 1) / 3.0), 2.0)
		from = to
	add.call((world.cage as Vector3) + Vector3(0, 1.5, 0), 2.0)
	for f in enemies:
		if f.alive():
			add.call(f.pos + Vector3(0, 1.2, 0), 2.0 if f.state == "kslide" else 1.0)
	return out

## 開打中的特寫用小照片；被抓走、過關才整個畫面切過去（那就是結局了）
func _use_inset() -> bool:
	return _inset != null and phase == Phase.RUNNING and bird.state != "lifted" and not defeat_shown

func _inset_on() -> bool:
	return _inset != null and _inset.live

func _inset_sort() -> void:
	var lines: Array = [_path_line, _route_line, _peel_line, _bird_ring]
	for e in _labels:
		lines.append(e.node)
		if e.get("burst") != null:
			lines.append(e.burst)
	_inset.sort_layers(lines)
	# 場邊的小擺設本來特寫時會收起來（會擋鏡頭）：現在只從照片裡拿掉
	var props = world.get("_clutter")
	if props is Array:
		for n in props:
			if n != null and is_instance_valid(n):
				_inset.main_only(n, true)

## 家豪站在照片的鏡頭前面：比主體近、又在畫面裡，會變成一大顆黑球
func _bird_in_lens() -> bool:
	var fwd := -_cut_cam.global_basis.z
	var mid: Vector3 = bird.node.global_position + Vector3(0, 0.95, 0)
	var v := mid - _cut_cam.global_position
	var depth := v.dot(fwd)
	return depth > 0.0 and (depth < (_cut_look - _cut_cam.global_position).dot(fwd) - 0.8 or v.length() < 2.8)

func _update_view_hint(cut: bool) -> void:
	if hero_view == null or _ui2 == null:
		return
	_auto_follow_tick()
	if _view_hint == null:
		_view_hint = hero_view.key_hint(17)
		_ui2.add_child(_view_hint)
		_view_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_view_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_view_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_view_hint.offset_right = -36
		_view_hint.offset_bottom = -8
	_view_hint.visible = not cut and phase != Phase.ENDED and not defeat_shown and not _demo_playing

func help_list() -> Array:
	var rows := super()
	rows.append(["C", "跟著家豪／看全場"])
	return rows

## 按 H 的說明彈窗：換成冰雪島的規則（共用的預設寫的是別的玩法）
func _hero_logic_text() -> String:
	return "家豪會沿著地上的黃色虛線，自己走去開籠子。\n\n工人沿紅色虛線衝過來，碰到家豪就把他抓走。\n雞在冰上不會滑，人會。"

# ---------------------------------------------------------------- 按 H：這一關的提示（左上角「? 提示 H」）
#
# 按 H 打開說明卡，第一頁就是「這一關」：右邊是這一關的規則，左邊是提示板，從上到下越來越直白——
#   怎麼玩（一直看得到，就是左上角那張便利貼）→ 提示 1（輸 1 次打開）→ 提示 2（輸 3 次打開）→ 沒拿到的星星（過關以後）。
# 後面幾頁才是這一關有的道具、家豪和工人怎麼動、操作方式（道具的說明照這個大關的規則重寫，見 _item_help）。
# 過關以後提示全部打開。輸了幾次記在 hint_fails（這次開遊戲期間；按 R 重來、回地圖再進來都還在）。
# 說明卡本身是共用教學彈窗的子類別（ice_help_popup.gd），共用檔案沒改。

const IceHelp := preload("res://levels/ice/ice_help_popup.gd")
const HINT_AT := [1, 3]              # 提示 1、提示 2 各要輸幾次才打開
static var hint_fails := {}          # 關卡 -> 這次開遊戲輸了幾次
static var _hint_seen := {}          # 關卡 -> 說明卡上已經看過幾張提示（多打開的那張標「新！」、左上角亮紅點）

## 這一關的規則（說明卡第一頁的右邊）；預設是大關 chapter.gd 裡這一關的 desc
func _level_rule() -> String:
	return String(_stage_info().get("desc", ""))

## 這一關的兩層提示：[提示 1, 提示 2]，後面那張比較直白（關卡覆寫）。字裡的 [Tab] 會畫成鍵帽
func _level_hints() -> Array:
	return []

## 說明卡上道具那幾頁的字：照這個大關的規則講（共用的預設寫的是別的玩法）；回傳空字串就用道具自己的 tutorial
func _item_help(it) -> String:
	match String(it.id):
		"banana":
			return "丟在紅線上：人踩到，就沿著那一段紅線的方向直直滑出去。\n\n滑進冰洞就出局；撞到別人會一起撞走；撞到雪人、滑到雪地就停。\n家豪是雞，踩到不會滑。"
		"bait":
			return "放在黃線旁邊：家豪會繞過去，路過順便啄兩口。\n\n黃線一彎，守衛撲過來的紅箭頭也跟著轉。\n只有準備的時候能放。"
	return ""

## 大關 chapter.gd 裡這一關的那一筆（title、desc；n＝第幾關）
func _stage_info() -> Dictionary:
	var cpath: String = get_script().resource_path.get_base_dir().get_base_dir() + "/chapter.gd"
	if not ResourceLoader.exists(cpath):
		return {}
	var chapter := load(cpath) as Script
	if chapter == null:
		return {}
	var stages: Array = chapter.get_script_constant_map().get("STAGES", [])
	var base := chapter.resource_path.get_base_dir()
	for i in stages.size():
		if base.path_join(String(stages[i].scene)) == _stage_key():
			var d: Dictionary = (stages[i] as Dictionary).duplicate()
			d.n = i + 1
			return d
	return {}

func help_fails() -> int:
	return int(hint_fails.get(_stage_key(), 0))

## 測試、截圖用：假裝這一關已經輸過 n 次
func help_fake_fails(n: int) -> void:
	hint_fails[_stage_key()] = n

## 輸的次數夠了、打開了幾張提示（不算過關後全開的）
func _hint_unlocked() -> int:
	var n := 0
	for i in _level_hints().size():
		if help_fails() >= int(HINT_AT[mini(i, HINT_AT.size() - 1)]):
			n = i + 1
	return n

## 有沒有剛打開、還沒在說明卡上看過的提示
func _hint_fresh() -> bool:
	return _hint_unlocked() > int(_hint_seen.get(_stage_key(), 0))

func _hint_mark_seen() -> void:
	_hint_seen[_stage_key()] = maxi(int(_hint_seen.get(_stage_key(), 0)), _hint_unlocked())

## 提示板上的每一列（格式見 ice_help_popup.gd）
func _hint_board() -> Array:
	var rows: Array = []
	var how := _how_to()
	if how != "":
		rows.append({"tag": "怎麼玩", "text": how})
	var cleared: bool = _best().has("rescue")
	var hs := _level_hints()
	var got := hs.size() if cleared else _hint_unlocked()
	var seen_n := int(_hint_seen.get(_stage_key(), 0))
	for i in hs.size():
		var left: int = int(HINT_AT[mini(i, HINT_AT.size() - 1)]) - help_fails()
		rows.append({"tag": "提示 %d" % (i + 1), "text": String(hs[i]), "open": i < got,
			"fresh": i < got and i >= seen_n and not cleared,
			"lock": ("再試 %d 次就打開" % left) if left > 0 else "過關以後打開"})
	# 過關以後：還沒拿到的星星，一顆一張（跟結算卡按住 H 看到的是同一句）
	if cleared:
		for c in _checklist():
			if not _best().has(c.id) and String(c.get("hint", "")) != "":
				rows.append({"tag": "★", "star": true, "text": "%s：%s" % [c.text, c.hint]})
	return rows

## 說明卡的頁面：這一關 → 道具 → 家豪會自己行動 → 操作方式
func _tutorial_pages() -> Array:
	var base: Array = super()
	var info := _stage_info()
	var pages: Array = [{"title": String(info.get("title", "這一關")), "level": true, "body": _level_rule(),
		"keys": [["Tab", "按住看全場"], ["C", "跟著家豪／看全場"], ["WASD", "自由飛"]]}]
	for p in base:
		if p.has("item"):
			var q: Dictionary = p.duplicate()
			var t := _item_help(p.item)
			if t != "":
				q.body = t
			pages.append(q)
	for p in base:
		if not p.has("item") and not p.has("controls"):
			pages.append(p)
	for p in base:
		if p.has("controls"):
			var q: Dictionary = p.duplicate()
			var ctl: Array = (p.controls as Array).filter(func(r): return String(r[0]) != "H")
			if not ctl.any(func(r): return String(r[0]) == "Tab"):
				ctl.append(["Tab", "按住看全場"])
			ctl.append(["H", "這一關的提示"])
			q.controls = ctl
			pages.append(q)
	return pages

## 共用的教學彈窗換成冰雪島的說明卡（同一個位置、同樣的開關條件；多了「這一關」那一頁的提示板）
func _build_help_popup() -> void:
	super()
	var old := help_popup
	if old == null:
		return
	var pop := IceHelp.new()
	remove_child(old)
	old.queue_free()
	pop.name = "HelpPopup"
	add_child(pop)
	pop.clip_dir = old.clip_dir
	pop.hotkey_h = old.hotkey_h
	pop.can_open = old.can_open
	pop.board = _hint_board
	pop.seen = _hint_mark_seen
	pop.set_pages(_tutorial_pages())
	# 關掉說明卡時把游標鎖回去（共用的那張在 super() 裡接好了，換掉之後要再接一次；
	# 沒接的話游標一直露在外面：點畫面放不出道具、滑鼠一動視角就跟著跑）
	if has_method("_on_help_closed"):
		pop.closed.connect(Callable(self, "_on_help_closed"))
	help_popup = pop

# ---------------------------------------------------------------- 建立、重置

func _level_setup() -> void:
	super()
	show_tutorial = false
	show_start_button = false  # 這一系列自己畫了右下角的開始鈕
	show_corner_keys = false   # 也自己畫了右上角的「R 重來」
	use_view_toggle = false    # 這一系列自己有「準備時按住 Tab 從正上方看」
	auto_next = false          # 這一系列過關後自己有「下一關」的按鈕
	avoid_thin = true
	thin_auto = false          # 薄冰在 _step_thin() 處理：踩到的人先定住 0.3 秒
	path = _build_path(null)
	var specs := _enemy_specs()
	for i in enemies.size():
		var s: Dictionary = specs[i]
		enemies[i].set_meta("rush", s.get("rush", []))
		enemies[i].set_meta("guard", s.get("guard", false))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true           # 路線是謎題的重點：不吃光、不吃霧，早晨、夕陽、黃昏三關看起來都一樣
	_path_line = _mesh_node(m)
	_route_line = _mesh_node(m)
	_peel_line = _mesh_node(m)
	# 家豪：放大一點、加大紅雞冠和黃嘴、頭上掛名字、腳下一圈光，一眼認得出主角（也跟黑白的企鵝分開）
	bird.node.scale = Vector3.ONE * BIRD_K     # 只是外觀放大（碰撞、判定都用戰局裡的數字，不看模型大小）
	fall_toast = false
	for i in enemies.size():
		enemies[i].node.scale = enemies[i].node.scale * BODY_K
		_setup_mini(enemies[i], i)
	var head := bird.node.find_child("Head", true, false) as Node3D
	_bird_head = head
	if head:
		head.scale = Vector3.ONE * 1.35           # 頭放大（跟工人一樣的大頭比例，表情才看得到）
		head.position.y += 0.03
		# 原本的眼睛是兩顆小黑球（畫面上只有幾個像素）：換成跟工人同一套手繪的眼睛（半閉的厭世眼）
		# 眼睛現在由商店的設定決定（小黑眼就不換；手繪大眼共用的 characters.gd 已經換好了）。
		# 只有共用模型沒換成功（頭上沒有 drawn_eyes 記號）而設定又是手繪大眼時，才用這裡自己的貼圖補上
		var own_eyes: bool = load("res://scripts/wardrobe.gd").eyes() == "drawn" and not head.has_meta("drawn_eyes")
		if own_eyes:
			for c in head.get_children():
				if String(c.name).begins_with("Eye"):      # 只收眼睛：頭上還可能有商店買的紙袋、帽子
					(c as Node3D).visible = false
		var eye_tex := load("res://levels/ice/assets/faces/face_bird.png") as Texture2D
		for k in (2 if own_eyes else 0):
			var eye := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(0.088, 0.088)
			eye.mesh = qm
			var em := StandardMaterial3D.new()
			em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			em.alpha_scissor_threshold = 0.5
			em.albedo_texture = eye_tex
			em.uv1_scale = Vector3(0.5, 1, 1)
			em.uv1_offset = Vector3(0.5 * k, 0, 0)
			em.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			eye.material_override = em
			eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var sx := -1.0 if k == 0 else 1.0
			eye.position = Vector3(0.05 * sx, 0.058, 0.103)
			eye.rotation = Vector3(-0.1, 0.4 * sx, 0)
			head.add_child(eye)
		var comb := MeshInstance3D.new()
		comb.mesh = prop_mesh("rescue/rooster_comb")
		comb.position = Vector3(0, 0.1, 0.0)
		comb.scale = Vector3(1.6, 1.7, 1.8)       # 雞冠加大：從背後也認得出是雞
		# 共用模型的紅色肉垂很長，會蓋住胸口的 W（看起來像紅領帶）：縮短
		for c in head.get_children():
			var mi := c as MeshInstance3D
			if mi and mi.mesh is CapsuleMesh and mi.position.y < -0.1:
				mi.scale = Vector3(1.0, 0.42, 0.8)
				mi.position.y = -0.1
		head.add_child(comb)
		var beak := MeshInstance3D.new()
		beak.mesh = prop_mesh("rescue/rooster_beak")
		beak.position = Vector3(0, 0.0, 0.1)
		head.add_child(beak)
	# 背後原本是一片白色的扇形尾巴（遠看像企鵝）：換成往上翹的紅、橘、黃色尾羽
	var tail_mesh := prop_mesh("rescue/rooster_tail")
	if tail_mesh:
		var tail_parent: Node3D = null
		for tm in bird.node.find_children("*", "MeshInstance3D", true, false):
			var mi2 := tm as MeshInstance3D
			if mi2.mesh is CapsuleMesh and mi2.position.z < -0.3 and mi2.position.y > 0.5:
				mi2.visible = false
				tail_parent = mi2.get_parent() as Node3D
		if tail_parent:
			var tail := MeshInstance3D.new()
			tail.mesh = tail_mesh
			tail.position = Vector3(0, 0.6, -0.24)
			tail.scale = Vector3.ONE * 0.95
			tail_parent.add_child(tail)
	_bird_tag = Label3D.new()
	_bird_tag.text = "家豪"
	_bird_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bird_tag.no_depth_test = true
	_bird_tag.font_size = 44
	_bird_tag.pixel_size = 0.0006
	_bird_tag.fixed_size = true
	_bird_tag.outline_size = 16
	_bird_tag.outline_modulate = Color(0, 0, 0, 0.85)
	world.add_child(_bird_tag)
	_bird_ring = MeshInstance3D.new()
	_bird_ring.mesh = prop_mesh("rescue/fx_ring")      # 細細的青色圈（比原本小三成、線細一半）
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(0.35, 0.95, 1.0)
	rmat.disable_fog = true
	_bird_ring.material_override = rmat
	_bird_ring.scale = Vector3(0.72, 1.0, 0.72)
	_bird_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(_bird_ring)
	# 道具格的圖示：拿香蕉皮模型算出來的圖
	for it in items:
		if it.id == "bait" and ResourceLoader.exists(PROP_DIR + "rescue/feed_icon.png"):
			it.icon = load(PROP_DIR + "rescue/feed_icon.png")
			it.set("icon_tex", it.icon)
		if it.id == "banana" and ResourceLoader.exists(PROP_DIR + "rescue/banana_peel_icon.png"):
			it.icon = load(PROP_DIR + "rescue/banana_peel_icon.png")
			it.set("icon_tex", it.icon)
	_cut_cam = Camera3D.new()
	_cut_cam.fov = 60.0
	world.add_child(_cut_cam)
	for f in enemies:
		if f.get_meta("guard", false):
			var gl := Label3D.new()
			gl.text = "撲"
			gl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			gl.no_depth_test = true
			gl.font_size = 64
			gl.pixel_size = 0.0006
			gl.fixed_size = true
			gl.outline_size = 16
			gl.modulate = Color(1.0, 0.6, 0.15)
			world.add_child(gl)
			_guard_labels[f] = gl
	if _players.has("bgm"):
		(_players["bgm"] as AudioStreamPlayer).volume_db = -16.0
		_players["bgm"].play()
	# 左上角：整人清單＋怎麼玩
	_list_layer = CanvasLayer.new()
	_list_layer.layer = 5
	add_child(_list_layer)
	_ui2 = CanvasLayer.new()
	_ui2.layer = 5
	add_child(_ui2)
	var box := VBoxContainer.new()
	box.position = Vector2(20, 60)
	box.add_theme_constant_override("separation", 10)
	_list_layer.add_child(box)
	_list_label = _panel_label(box, 22)
	_how_label = _panel_label(box, 19)
	_how_panel = _how_label.get_parent() as Control
	_how_row = HBoxContainer.new()
	_how_row.add_theme_constant_override("separation", 8)
	_how_panel.remove_child(_how_label)
	_how_panel.add_child(_how_row)
	_how_row.add_child(_how_label)
	# 清單和便利貼各自多寬就多寬（便利貼的字比較長時，不要把清單撐寬）
	_how_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	(_list_label.get_parent() as Control).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	# 說明收起來之後的小入口：圓形的「?」＋H 鍵帽並排（沒有底框、沒有字）；按 H 打開說明卡，第一頁就是這一關的提示。
	# 剛打開新的提示、還沒看過時，「?」右上角亮一顆跳動的小紅點
	var tab_note := HBoxContainer.new()
	tab_note.add_theme_constant_override("separation", 6)
	var qm := Label.new()
	qm.text = "?"
	qm.label_settings = UISkin.ls(20, UISkin.INK)
	qm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	qm.custom_minimum_size = Vector2(32, 32)
	var qs := StyleBoxFlat.new()
	qs.bg_color = UISkin.STICKY
	qs.border_color = UISkin.INK
	qs.set_border_width_all(2)
	qs.border_width_bottom = 4
	qs.set_corner_radius_all(16)
	qm.add_theme_stylebox_override("normal", qs)
	tab_note.add_child(qm)
	tab_note.add_child(_keycap("H"))
	_how_new = Panel.new()
	_how_new.size = Vector2(12, 12)
	_how_new.position = Vector2(23, -3)
	_how_new.pivot_offset = Vector2(6, 6)
	var ns := StyleBoxFlat.new()
	ns.bg_color = UISkin.RIBBON
	ns.border_color = Color(1, 1, 1)
	ns.set_border_width_all(2)
	ns.set_corner_radius_all(6)
	ns.anti_aliasing = true
	_how_new.add_theme_stylebox_override("panel", ns)
	_how_new.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_how_new.visible = false
	qm.add_child(_how_new)
	_how_tab = tab_note
	_how_tab.visible = false
	_how_tab.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(_how_tab)
	_goal_label = Label.new()
	_goal_label.text = "救出企鵝！"
	_goal_label.add_theme_font_size_override("font_size", 50)
	UISkin.ribbon(_goal_label)
	_goal_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_goal_label.offset_top = 26   # 貼著畫面上緣：鏡頭收窄後籠子在畫面上方，標題再低就會蓋到「救我！」
	_goal_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_list_layer.add_child(_goal_label)
	var hint := get_node_or_null("../HUD/Hint") as Label
	if hint:
		hint.text = "滑鼠 看　WASD／空白／Shift 移動　左鍵 丟道具　Enter 開始　R 重來　F 快轉"
		UISkin.pill(hint, Color(0.1, 0.13, 0.2, 0.75), Color(1, 1, 1, 0.35), Color(1, 1, 1))
	_skin_hud()
	_hint_until = Time.get_ticks_msec() + 3000
	_start_view.call_deferred()
	_start_tut.call_deferred()      # 新手引導（HUD 都建好之後才開始）
	_warm_fx.call_deferred()        # 特效先做一次，第一次撞上、落水時才不會卡（見 _warm_fx）

# ---------------------------------------------------------------- 預熱：特效第一次出現不要卡

## 狀聲字會用到的字（冰雪島和丹穴山的說法都放進來），先用一樣的字型、大小、粗框把字形算好
const WARM_TEXT := "撲通！連環撞！差一點！咚！咻！喀！喀喀喀…咕嚕嚕…追不上了…來抓我啊～呼——！哇啊啊！啄噗嚇會心略晚了一步，沒吹到嘶？"

## 特效「第一次」出現時要做很多事：讀模型檔（碎冰、星星、水滴、水圈）、編新材質的著色器、
## 用程式一點一點畫狀聲字的爆炸框、算 96 號粗框大字的字形。這些剛好都擠在「開始滑、撞上、落水」那一格，
## 特寫鏡頭一切過去就卡一下（網頁版一次 0.1～0.5 秒；第二次就不卡了，所以是「有時候」）。
## 換表情（嚇到、暈、凍僵）、被抓時的對白泡泡框、輸了的晚餐換人也一樣是第一次才做，一起提早做好。
## 這裡趁關卡剛載入（本來就在等第一格畫出來）先全部做一次：在鏡頭正前方擺一份縮到看不見的，畫三格再收掉。
func _warm_fx() -> void:
	if silent or not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	for k in FACES:
		face_texture(String(k))           # 表情圖：讀圖、縮成 512、做 mipmap
	_recast_dinner()                       # 輸了的晚餐：餐桌旁換成這一關的小人（房間本來就蓋好藏著）
	await get_tree().process_frame
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	var root := Node3D.new()
	root.name = "WarmFx"
	cam.add_child(root)
	root.position = Vector3(0, 0, -3.0)
	root.scale = Vector3.ONE * 0.0005         # 3 公尺外縮成不到一個像素：照樣會畫（著色器照樣編），玩家看不到
	# 被點光源照到的東西要另外編一份著色器（營火、燈籠、補光旁邊落水的水花）：
	# 場上有點光源的話，鏡頭前也放一盞很暗、範圍很小的燈，只照得到這一份（影子設定跟場上的燈一樣）
	var lit: OmniLight3D = null
	for l in world.find_children("*", "OmniLight3D", true, false):
		if (l as Light3D).is_visible_in_tree():
			lit = OmniLight3D.new()
			lit.omni_range = 0.5
			lit.light_energy = 0.001
			lit.shadow_enabled = (l as Light3D).shadow_enabled
			cam.add_child(lit)
			lit.position = Vector3(0, 0, -3.0)
			break
	for p in [["fx_shard", "ice"], ["fx_star", "star"], ["fx_drop", "drop"], ["rescue/fx_ring", "drop"]]:
		var m := prop_mesh(String(p[0]))
		if m == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = _fx_mat(String(p[1]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	var dust := MeshInstance3D.new()          # 共用的煙（puff）
	dust.mesh = fx_sphere(0.35)
	dust.material_override = fx_material(Color(1, 1, 1, 0.8))
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(dust)
	# 狀聲字（pop_label：96 號、粗框、自己轉向）和後面的爆炸框
	var big := Label3D.new()
	big.text = WARM_TEXT
	if UISkin.font():
		big.font = UISkin.font()
	big.font_size = 96
	big.outline_size = 26
	big.no_depth_test = true
	big.render_priority = 3
	big.outline_render_priority = 2
	root.add_child(big)
	var sp := Sprite3D.new()
	sp.texture = _burst_tex()
	sp.no_depth_test = true
	sp.shaded = false
	sp.render_priority = 1
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	root.add_child(sp)
	# 對白泡泡（bubble：56 號、面向鏡頭、固定大小）和底下的框
	var small := Label3D.new()
	small.text = WARM_TEXT + "……完了可以回家了吧"
	if UISkin.font():
		small.font = UISkin.font()
	small.font_size = 56
	small.outline_size = 0
	small.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	small.no_depth_test = true
	small.fixed_size = true
	small.pixel_size = 0.000001
	small.render_priority = 3
	root.add_child(small)
	var plate := Sprite3D.new()
	plate.texture = _burst_tex()
	plate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	plate.no_depth_test = true
	plate.fixed_size = true
	plate.pixel_size = 0.000001
	plate.render_priority = 2
	plate.shaded = false
	plate.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	plate.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	root.add_child(plate)
	# 被抓時家豪說的那一句：泡泡框照字的大小當場一點一點畫，先畫好（同樣大小的框之後直接拿來用）
	for line in [caught_line, "……完了"]:
		if String(line) == "":
			continue
		var say := Label3D.new()
		say.text = String(line)
		say.font_size = 56
		say.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		say.no_depth_test = true
		say.fixed_size = true
		say.pixel_size = 0.000001
		root.add_child(say)
		UISkin.plate(say, "bubble")
	for i in 3:
		if not is_inside_tree():
			return               # 這三格之間場景被換掉了（攤位模式換人、重新示範）：節點跟著場景一起刪，不用再等
		await get_tree().process_frame
	if is_instance_valid(root):
		root.queue_free()
	if lit and is_instance_valid(lit):
		lit.queue_free()

func _mesh_node(m: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = ImmediateMesh.new()
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(n)
	return n

func _panel_label(parent: Control, size: int) -> Label:
	# 美術：整人清單是筆記紙、怎麼玩是便利貼（參考 Untitled Goose Game 的待辦清單）
	var panel := PanelContainer.new()
	parent.add_child(panel)
	if size >= 22:
		UISkin.paper(panel)
	else:
		UISkin.sticky(panel)
	var l := Label.new()
	UISkin.use_font(l, size + 2, UISkin.INK)
	l.add_theme_constant_override("line_spacing", 6)
	panel.add_child(l)
	return l

func _level_reset() -> void:
	super()
	if world.has_method("reset_cage"):
		world.reset_cage()
	path_i = 0
	feed_pos = null
	_feed_node = null
	path = _build_path(null)
	falls = 0
	caroms = 0
	_done.clear()
	_summary_pending = false
	_cut_t = 0.0
	if _inset:
		_inset.clear()
	_ended_t = 0.0
	_caught_by = ""
	_catcher = null
	_ran = false
	_new_stars.clear()
	_finale_stop()
	_hitstop_until = 0
	_miss_hold_until = 0
	_catch_cut = []
	_chip_list.clear()      # 冰屑放在 fx_root 底下，已經被一起刪掉了
	_boxes_ready = false
	_pop_seen.clear()
	_recap_t = 0.0
	_told_giveup = false
	_pending_line = ""
	_follow = null
	_phase_mode = ""
	_prep_t0 = _clock
	_demo_caption_text = ""
	if world.has_method("set_clutter"):
		world.set_clutter(true)
	_miss_text = ""
	bird.data.erase("held")
	bird.data.erase("sighed")
	# 雪人扶正（被撞倒過的）
	for sn in world.get("snowman_nodes"):
		(sn.node as Node3D).rotation = Vector3(0, (sn.pos as Vector3).x * 0.7, 0)
		for nm in ["Scarf", "ScarfTail"]:
			var sc := (sn.node as Node3D).find_child(nm, true, false) as Node3D
			if sc:
				sc.visible = true
		(sn.node as Node3D).position = sn.pos
		(sn.node as Node3D).visible = true
		for ob in world.obstacles:
			if (ob[0] as Vector2).distance_to(Vector2(sn.pos.x, sn.pos.z)) < 0.05:
				ob[1] = 0.6
	for f in enemies:
		f.data.erase("pile")
		f.data.erase("chase_to")
		f.data.erase("pair")
		f.data.erase("hit_any")
		_set_frost(f, false)
		f.data.erase("hit_once")
		f.data.erase("missed")
		f.data.erase("snow_hat")
	if _list_layer:
		_list_layer.visible = true
	if camera:
		camera.make_current()
	_auto_follow_reset()
	for f in enemies:
		f.data.rush = f.get_meta("rush", [])
		f.data.guard = f.get_meta("guard", false)
		f.data.ri = 0
	if _goal_label:
		_goal_label.visible = false
	_refresh_list()
	if _how_label:
		_set_how(_how_to())
		_how_panel.visible = true
	if _hotbar:
		var hb := _hotbar.bar_size()
		_hotbar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_hotbar.offset_left = 28
		_hotbar.offset_right = 28 + hb.x
		_hotbar.offset_top = -hb.y - 30
		_hotbar.offset_bottom = -30
	# 字卡放在畫面下三分之一，不要擋住事件
	if _toast_label:
		_toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		_toast_label.offset_top = -200
		_toast_label.offset_bottom = -160
		_toast_label.grow_horizontal = Control.GROW_DIRECTION_BOTH

func _level_start() -> void:
	sfx("go")
	path = _build_path(feed_pos)      # 瞄準飼料時畫面上的黃線是暫時的：開打一律用放好的那一條
	_goal_label.visible = false
	_goal_seen[_stage_key()] = true
	for f in enemies:
		f.aggro = true
		f.set_state("rush" if not f.data.get("guard", false) else "guard")
		anim(f, "Run" if not f.data.get("guard", false) else "Idle")
	for f in enemies:
		if not f.data.get("guard", false):
			pop_label("！", f.pos + Vector3(0, 3.2, 0), Color(1.0, 0.3, 0.25), 800, f)
	_how_panel.visible = false   # 開打後收起說明
	_auto_follow_begin()

func _prepare_hint() -> String:
	return "準備中　｜　Enter 開始"

func _update_phase_label() -> void:
	# 共用的上方提示不用：開始鈕、重來提示改成自己的鍵帽樣式（_update_buttons）
	_phase_mode = "none"
	_phase_label.text = ""
	_phase_label.visible = false

func _dock(l: Control, preset: int, off: Vector2) -> void:
	l.set_anchors_preset(preset)
	l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	l.grow_vertical = Control.GROW_DIRECTION_BEGIN if off.y < 0.0 else Control.GROW_DIRECTION_END
	l.offset_left = off.x
	l.offset_right = off.x
	l.offset_top = off.y
	l.offset_bottom = off.y
	l.reset_size()

# ---------------------------------------------------------------- 整人清單

func _stage_key() -> String:
	var root := get_parent()
	return root.scene_file_path if root else "?"

func _best() -> Dictionary:
	var k := _stage_key()
	if not best_stars.has(k):
		best_stars[k] = {}
	return best_stars[k]

func mark(id: String) -> void:
	if _done.has(id) or not _checklist().any(func(c): return c.id == id):
		return
	_done[id] = true
	if not _best().has(id):
		_new_stars.append(id)
	var text: String = _checklist().filter(func(c): return c.id == id)[0].text
	_star_toast(text)
	sfx("win")
	log_event("整人清單：%s" % text)
	_refresh_list()

func stars() -> int:
	return _done.size()

## 清單：這一局做到的打勾；以前拿過的顯示「★（之前）」
func _refresh_list() -> void:
	if _list_label == null:
		return
	# 每個條件前面一顆星（三個條件＝三顆星）：空心＝還沒做到，金色＝這一局做到了，淡金＝以前拿過
	_list_label.visible = false
	if _list_rows == null or not is_instance_valid(_list_rows):
		_list_rows = VBoxContainer.new()
		_list_rows.add_theme_constant_override("separation", 4)
		_list_label.get_parent().add_child(_list_rows)
	for c in _list_rows.get_children():
		_list_rows.remove_child(c)
		c.queue_free()
	var best := _best()
	# 最上面一行「目標」：跟森林、霧山、要塞左上角的清單同一個標題（評審：三種寫法：沒寫、目標、星星）
	var head := Label.new()
	head.text = "目標"
	head.label_settings = UISkin.ls(20, UISkin.INK)
	_list_rows.add_child(head)
	for c in _checklist():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_list_rows.add_child(row)
		var now_done: bool = _done.has(c.id)
		var had: bool = best.has(c.id)
		var st := Label.new()
		st.text = "★"
		st.label_settings = UISkin.ls(24, Color("f6c445") if now_done else (Color("f5e2a8") if had else Color("fff8e7")), 6,
			UISkin.INK if (now_done or had) else Color(UISkin.INK, 0.6))
		row.add_child(st)
		var tx := Label.new()
		tx.text = String(c.text)
		tx.label_settings = UISkin.ls(24, UISkin.INK)
		row.add_child(tx)

var _list_rows: VBoxContainer
var _ui2: CanvasLayer              # 我自己加的介面（達成提示、開始鈕、重來）
var _star_box: PanelContainer
var _star_until := -1.0
var _start_box: Control
var _retry_box: Control
var _hint_rows: Array = []

## 做到一個條件：下面跳一條「金色星星＋條件」
func _star_toast(text: String) -> void:
	if silent or _ui2 == null:
		return
	if _star_box == null:
		_star_box = PanelContainer.new()
		var sb := UISkin._box(Color(1, 0.98, 0.93, 0.96), UISkin.INK, 22, 3)
		sb.content_margin_top = 6
		sb.content_margin_bottom = 8
		_star_box.add_theme_stylebox_override("panel", sb)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		_star_box.add_child(h)
		var st := Label.new()
		st.text = "★"
		st.label_settings = UISkin.ls(30, Color("f6c445"), 8, UISkin.INK)
		h.add_child(st)
		var tx := Label.new()
		tx.name = "T"
		tx.label_settings = UISkin.ls(28, UISkin.INK)
		h.add_child(tx)
		_ui2.add_child(_star_box)
		_star_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		_star_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_star_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_star_box.offset_bottom = -150
	(_star_box.find_child("T", true, false) as Label).text = text
	_star_box.offset_bottom = -34.0 if hero_view != null and hero_view.following else -150.0      # 跟著家豪看的時候，他就站在原本的位置
	_star_box.offset_top = _star_box.offset_bottom
	_star_box.visible = true
	_star_box.reset_size()
	_star_until = _clock + 1.5

## 右下角「開始 ▶ [Enter]」、右上角「[R] 重來」：按鍵一律畫成鍵帽
func _update_buttons(cut: bool) -> void:
	if _ui2 == null:
		return
	if _start_box == null:
		var sbx := _go_button("開始 ▶", "Enter", 30)
		_ui2.add_child(sbx)
		sbx.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		sbx.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		sbx.grow_vertical = Control.GROW_DIRECTION_BEGIN
		sbx.offset_right = -36
		sbx.offset_bottom = -46
		_start_box = sbx
		var rbx := HBoxContainer.new()
		rbx.add_theme_constant_override("separation", 8)
		rbx.add_child(_keycap("R"))
		var rt := Label.new()
		rt.text = "重來"
		rt.label_settings = UISkin.ls(20, Color(1, 1, 1), 8, UISkin.INK)
		rbx.add_child(rt)
		_ui2.add_child(rbx)
		rbx.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		rbx.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		# 排在右上角暫停鈕的左邊（原本疊在暫停鈕下面，評審說「Esc 暫停和 R 鍵重疊」）
		rbx.offset_right = -26 - ((_pause_btn.size.x + 12.0) if _pause_btn else 0.0)
		rbx.offset_top = 22
		_retry_box = rbx
	_start_box.visible = phase == Phase.PREPARE and not cut and not _demo_playing and not defeat_shown
	_retry_box.visible = phase == Phase.RUNNING and not cut
	if _star_box and (_clock >= _star_until or cut and phase == Phase.ENDED or defeat_shown):
		_star_box.visible = false
	# 結算卡上 H 是「按住看沒拿到的星星的提示」：這時候不要同時打開共用的教學彈窗（兩個都用 H 會撞在一起）
	if help_popup and not _help_gated:
		_help_gated = true
		var base_ok: Callable = help_popup.can_open
		help_popup.can_open = func() -> bool: return phase != Phase.ENDED and (not base_ok.is_valid() or base_ok.call())
	var hint_on := Input.is_physical_key_pressed(KEY_H)
	for l in _hint_rows:
		if is_instance_valid(l):
			(l as Control).visible = hint_on

func fall_in(f: Fighter) -> void:
	# 同一個洞已經有人：並排露頭（左右各讓開一點），兩顆頭一起入鏡
	var grp := _hole_group(f)
	if grp.size() >= 3 or (grp.size() == 2 and flat_dist(grp[0].pos, grp[1].pos) < 0.9):
		var first: Fighter = grp[0] if grp[0] != f else grp[1]
		var keep_y: float = first.pos.y
		grp.erase(f)
		grp.append(f)          # 先掉下去的排前面
		_seat_group(grp, (camera.global_position - f.pos) if camera else Vector3.BACK)
		for e in grp:
			e.pos.y = keep_y
	super(f)
	# 臉朝鏡頭，凍得發抖、吐泡泡
	var cp: Vector3 = camera.global_position if camera else f.pos + Vector3(0, 0, 10)
	f.yaw = atan2(cp.x - f.pos.x, cp.z - f.pos.z)
	f.data.sunk_yaw = f.yaw
	f.data.blub = false
	_set_frost(f, true)
	var first_in := true
	for o in enemies:
		if o != f and o.data.get("sunk", false) and flat_dist(o.pos, f.pos) < 2.4 and float(o.data.get("sink_t", 9.0)) < 0.8:
			first_in = false       # 兩個人一起掉進同一個洞：只跳一個「撲通！」
	if first_in:
		pop_label("撲通！", f.pos + Vector3(0, 2.4, 0), Color(0.62, 0.9, 1.0), 900, f)
	if f.data.get("snow_hat") != null:
		mark("snow_hole")
	falls += 1
	mark("fall1")
	if falls >= 2:
		mark("fall2")
	if f.data.get("guard", false) and f.data.get("was_hit", false):
		mark("guard_carom")
	_face_cut(f, 1.7 if f.data.get("snow_hat") != null else 1.15)

func _on_carom(_a: Fighter, b: Fighter) -> void:
	caroms += 1
	b.data.was_hit = true
	mark("carom")

# ---------------------------------------------------------------- 輸贏

func _check_end() -> String:
	if bird.alive() and bird_near(world.cage, CAGE_REACH):
		mark("rescue")
		var bananas := casts.filter(func(c): return c.id == "banana").size()
		if bananas <= 1:
			mark("one_banana")
		if bananas <= 2:
			mark("two_banana")
		if attempts.is_empty():
			mark("first_try")
		if falls >= 2 and not enemies.any(func(e): return e.data.get("snow_hat") != null):
			mark("clean_fall2")
		# 薄冰、飼料的星星
		if not world.thin.is_empty() and world.thin.all(func(th): return th.state == "solid"):
			mark("thin_intact")
		if not casts.any(func(c): return c.id == "bait"):
			mark("no_feed")
		if not enemies.is_empty() and enemies.all(func(e): return e.data.get("sunk", false)):
			mark("all_sunk")
		var per_hole := {}
		for e in enemies:
			if e.data.get("sunk", false):
				var h := _hole_id(e.pos)
				per_hole[h] = int(per_hole.get(h, 0)) + 1
				if h >= 0 and int(per_hole[h]) >= 2:
					mark("pair_hole")
		return "win"
	if not bird.alive():
		return "lose"
	if time >= time_limit:
		log_event("天黑了")
		return "lose"
	return ""

func _end(result: String) -> void:
	if result == "win":
		for id in _done:
			_best()[id] = true
		win_count[_stage_key()] = int(win_count.get(_stage_key(), 0)) + 1
	else:
		hint_fails[_stage_key()] = help_fails() + 1     # 按 H 的提示：輸了幾次就多打開幾張
	_record_try(result)
	super(result)
	_ended_t = 0.0
	for c in _chip_list:
		if is_instance_valid(c.node):
			c.node.queue_free()
	_chip_list.clear()
	toast("", 0.0)
	# 跳字清掉，但對白泡泡（例如被抓時的「……完了」）留著
	for i in range(_labels.size() - 1, -1, -1):
		var l: Dictionary = _labels[i]
		if l.get("fixed", false):
			continue
		if is_instance_valid(l.node):
			l.node.queue_free()
		_labels.remove_at(i)
	if result == "win":
		# 特寫一開始就把小道具、招牌字收起來，水花也清掉（不然會蓋住受害者）
		if world.has_method("set_clutter"):
			world.set_clutter(false)
		for c in fx_root.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).mesh is SphereMesh:
				(c as Node3D).visible = false
		# 先演：籠門打開、企鵝衝出來圍著家豪，家豪轉向鏡頭；WIN_SHOW 秒後才從右邊跳結算
		_summary_panel.visible = false
		_summary_pending = true
		_phase_label.text = ""
		var v := _best_victim()
		if not v.is_empty():
			# 先回顧今天最好笑的受害者（1.4 秒），再演企鵝出籠
			_recap_t = RECAP
			var tgt: Vector3 = v.target
			var away: Vector3 = (camera.global_position - tgt) if camera else Vector3(0, 0, 1)
			away.y = 0.0
			away = away.normalized() if away.length() > 0.1 else Vector3.BACK
			away = away.rotated(Vector3.UP, 0.32)    # 偏一點角度：頭後面不要剛好是一棵樹
			if v.get("low", false):
				# 泡在洞裡的人：鏡頭貼著水面從正前方拍，帽簷才不會擋住臉
				var grp: Array = _hole_group(v.f)
				if grp.size() >= 3:
					# 三個人：對準三個人的中間，鏡頭拉高（後面那個才看得到），照這個鏡頭重新排位置
					var ctr := Vector3.ZERO
					for e in grp:
						ctr += e.pos
					ctr /= float(grp.size())
					_cut_smart(ctr + Vector3(0, 1.0, 0), away * 5.6 + Vector3(0, TRIO_CAM_H, 0), 99.0)
					_seat_group(grp, _cut_cam.global_position - ctr)
				else:
					_cut_smart(tgt + Vector3(0, -0.45, 0), away * 4.4 + Vector3(0, 0.15, 0), 99.0)
				for e in enemies:
					if e.data.get("sunk", false) and flat_dist(e.pos, tgt) < 3.0:
						e.data.sunk_yaw = atan2(_cut_cam.global_position.x - e.pos.x, _cut_cam.global_position.z - e.pos.z)
						e.yaw = e.data.sunk_yaw
			elif (v.f as Fighter).data.get("pile") != null:
				_cut_smart(tgt + Vector3(0, 0.35, 0), away * 3.3 + Vector3(0, 0.3, 0), 99.0)
			else:
				_cut_smart(tgt + Vector3(0, -0.4, 0), away * 4.6 + Vector3(0, 0.6, 0), 99.0)
			toast(String(v.text), RECAP)
		else:
			_start_win_show()

const RECAP := 1.3
const WIN_FOV := 38.0          # 過關出籠鏡頭的視角（收窄：邊緣的樹不會被拉大）
const STD_FOV := 40.0          # 結算時的正面構圖

## 有沒有哪個角色被畫面邊緣切一半（要嘛整個在畫面裡，要嘛整個在畫面外）；skip＝不檢查的人
func _someone_half_cut(skip: Array, vsize: Vector2) -> bool:
	var rx := _cut_cam.global_basis.x
	for e in enemies:
		if skip.has(e):
			continue
		var base: Vector3 = e.pos
		var top := 2.7
		if e.data.get("pile") != null:
			base = e.data.pile
			top = 1.6
		elif e.data.get("sunk", false):
			top = 2.2
		var all_in := _in_frame([base + Vector3(0, top, 0) + rx * 1.1, base + Vector3(0, 0.3, 0) - rx * 1.1], vsize, 16.0)
		var any_in := _in_frame([base + Vector3(0, top * 0.6, 0) + rx], vsize, -40.0) or _in_frame([base + Vector3(0, top * 0.6, 0) - rx], vsize, -40.0)
		if any_in and not all_in:
			return true
	return false

## 這幾個點在螢幕上是不是都在畫面裡（用特寫鏡頭現在的位置算；margin＝離邊緣至少幾個像素）
func _in_frame(pts: Array, vsize: Vector2, margin: float) -> bool:
	for p in pts:
		if _cut_cam.is_position_behind(p):
			return false
		var s := _cut_cam.unproject_position(p)
		if s.x < margin or s.x > vsize.x - margin or s.y < margin or s.y > vsize.y - margin:
			return false
	return true

## 今天最好笑的那一幕：雪人頭泡在洞裡 > 雪堆裡的腿 > 同一個洞兩個人 > 冰棒工人 > 坐著喘的人
func _best_victim() -> Dictionary:
	var best := {}
	var rank := 0
	for f in enemies:
		var r := 0
		var text := ""
		var tgt: Vector3 = head_pos(f)
		if f.data.get("sunk", false) and f.data.get("snow_hat") != null:
			r = 5
			text = "今日最佳：雪人頭先生"
		elif f.data.get("pile") != null:
			r = 4
			text = "今日最佳：雪堆裡的兩條腿"
			tgt = (f.data.pile as Vector3) + Vector3(0, 1.1, 0)
		elif f.data.get("sunk", false) and _hole_group(f).size() >= 3:
			r = 3
			text = "今日最佳：一個洞泡三個"
		elif f.data.get("sunk", false) and f.data.get("pair", false):
			r = 3
			text = "今日最佳：一個洞泡兩個"
		elif f.data.get("sunk", false):
			r = 2
			text = "今日最佳：冰棒%s" % f.name
		elif f.alive() and f.state == "giveup":
			r = 1
			text = "今日最佳：追不上的%s" % f.name
		if r > rank:
			rank = r
			best = {"f": f, "text": text, "target": tgt, "low": f.data.get("sunk", false)}
	return best

## 企鵝出籠：側面鏡頭，企鵝排在家豪兩旁，家豪說一句（依這局做到的事換台詞）
func _start_win_show() -> void:
	_boxes_ready = false      # 擺設有的已經收起來了：重新量一次
	_ended_t = 0.0
	toast("", 0.0)
	var to_cage: Vector3 = world.cage - bird.pos
	to_cage.y = 0.0
	to_cage = to_cage.normalized() if to_cage.length() > 0.1 else Vector3.FORWARD
	# 家豪站在籠門外 1.5 公尺左右（不要看起來像自己站進籠子裡）
	bird.pos = ground(world.cage - to_cage * 3.6)
	var side := to_cage.cross(Vector3.UP)
	# 鏡頭在家豪正前方偏一點：打開的籠門在他身後入鏡，企鵝跑出來站到他左右兩邊
	# 結算會從右邊出來：鏡頭往右偏，家豪和企鵝站在畫面左半邊
	var focus: Vector3 = bird.pos + to_cage * 0.9 + side * 1.6 + Vector3(0, 1.7, 0)
	var offset: Vector3 = -to_cage * 8.2 + side * 0.8 + Vector3(0, 0.9, 0)
	# 家豪前面有雪人、受害者的帽子擋著：鏡頭拉高或往旁邊挪，直到看得到他
	var std_ok := false
	var vsize0 := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1600, 900)
	for ang in [0.0, 0.45, -0.45, 0.9, -0.9, 1.35, -1.35]:
		for back in [8.2, 6.8, 9.8]:
			for h in [0.2, 0.9, 1.8]:
				if std_ok:
					break
				var dirc: Vector3 = (-to_cage).rotated(Vector3.UP, float(ang))
				var rgt: Vector3 = (-dirc).cross(Vector3.UP)
				var try_focus: Vector3 = bird.pos - dirc * 0.9 + rgt * 2.1 + Vector3(0, 1.9, 0)
				var try_off: Vector3 = dirc * float(back) + rgt * 0.8 + Vector3(0, float(h), 0)
				if not (_sees_bird(try_focus + try_off) and _cam_clear(try_focus + try_off, try_focus, 6.0)):
					continue
				if _cut_cam and is_inside_tree():
					# 家豪和左右的企鵝都要完整入鏡
					_cut_cam.fov = STD_FOV
					_cut_cam.global_position = try_focus + try_off
					_cut_cam.look_at(try_focus, Vector3.UP)
					if not _in_frame([bird.pos + rgt * 3.0, bird.pos - rgt * 3.0 + Vector3(0, 2.2, 0), bird.pos + Vector3(0, 2.4, 0)], vsize0, 30.0):
						continue
					if _someone_half_cut([], vsize0):
						continue
				focus = try_focus
				offset = try_off
				std_ok = true
	# 結算出來時切回這個正面構圖（家豪、企鵝在左半邊，結算在右邊）
	_std_focus = focus
	_std_offset = offset
	var std_cam: Vector3 = focus + offset
	# 有受害者而且不太遠：鏡頭擺在受害者後面，讓他在右前景、家豪和企鵝在中景左邊（家豪的吐槽才有對象）
	var v := _best_victim()
	if not v.is_empty():
		var vp: Vector3 = v.target
		var bv: Vector3 = vp - bird.pos
		bv.y = 0.0
		var dist := bv.length()
		_victim_in_shot = dist > 2.5 and dist < 16.0
		var dirv := bv / maxf(dist, 0.01)
		var left := Vector3.UP.cross(dirv)          # 從受害者看向家豪時的左手邊
		var cam := Vector3.ZERO
		var look_at_p := Vector3.ZERO
		if _victim_in_shot:
			# 鏡頭在受害者這一邊、偏一個角度：受害者在前景的一邊三分線，家豪和企鵝在另一邊。
			# 每個候選機位都實際擺一次算螢幕位置，挑構圖最好的（兩邊隔得夠開、沒有人被畫面邊切掉、看得到家豪）
			_victim_in_shot = false
			var best_score := 1e9
			var vsize := get_viewport().get_visible_rect().size
			var group: Array = enemies.filter(func(e): return flat_dist(e.pos, vp) < 3.0)
			for soft in [false, true]:
				if _victim_in_shot:
					break
				_soft_cam = soft
				for h in [1.7, 2.5, 3.4]:
					for back in [5.6, 7.2]:
						for deg in [28.0, -28.0, 42.0, -42.0, 56.0, -56.0, 70.0, -70.0]:
							var d: Vector3 = dirv.rotated(Vector3.UP, deg_to_rad(float(deg)))
							var c: Vector3 = Vector3(vp.x, bird.pos.y, vp.z) + d * float(back) + Vector3(0, float(h), 0)
							var vh: Vector3 = Vector3(vp.x, bird.pos.y + 1.1, vp.z)
							var bh: Vector3 = bird.pos + Vector3(0, 1.1, 0)
							# 對準兩邊的正中間（角度上的中間）
							var l: Vector3 = c + ((vh - c).normalized() + (bh - c).normalized()) * 0.5 * 8.0
							if not (_sees_bird(c) and _cam_clear(c, bird.pos, 3.0)):
								continue
							_cut_cam.fov = WIN_FOV
							_cut_cam.global_position = c
							_cut_cam.look_at(l, Vector3.UP)
							var sv := _cut_cam.unproject_position(vh)
							var sbd := _cut_cam.unproject_position(bh)
							if absf(sv.x - sbd.x) < 260.0:
								continue
							var pts: Array = [bh + Vector3(0, 1.0, 0), bird.pos, bird.pos + _cut_cam.global_basis.x * 1.4, bird.pos - _cut_cam.global_basis.x * 1.4]
							for e in group:
								pts.append(e.pos + Vector3(0, 2.6, 0) + _cut_cam.global_basis.x * 1.1)
								pts.append(e.pos + Vector3(0, 0.3, 0) - _cut_cam.global_basis.x * 1.1)
							if not _in_frame(pts, vsize, 40.0):
								continue
							# 其他還站著的人：要嘛整個在畫面裡，要嘛整個在畫面外（不要被邊緣切一半）
							if _someone_half_cut(group, vsize):
								continue
							var score := absf(absf(sv.x - sbd.x) - vsize.x * 0.36) + float(h) * 30.0 + absf(float(deg)) * 0.5
							if score < best_score:
								best_score = score
								cam = c
								look_at_p = l
								_victim_in_shot = true
			_soft_cam = false
		if _victim_in_shot:
			focus = look_at_p
			offset = cam - focus
			# 洞裡的受害者轉向鏡頭（看得到臉），家豪在他們後面吐槽
			var near: Array = enemies.filter(func(e): return e.data.get("sunk", false) and flat_dist(e.pos, vp) < 3.0)
			if near.size() >= 2:
				# 並排或三角站位（以這個鏡頭的左右排開），每張臉都入鏡
				_seat_group(near, cam - near[0].pos)
			for e in near:
				e.data.sunk_yaw = atan2(cam.x - e.pos.x, cam.z - e.pos.z)
				e.yaw = e.data.sunk_yaw   # 戰局已經停了，直接轉（不等下一步）
	if world.has_method("set_clutter"):
		world.set_clutter(false)       # 過關演出時收起釣竿、水桶、招牌字（不搶畫面）
	for sn in world.get("snowman_nodes"):
		if absf((sn.node as Node3D).rotation.z) > 0.5:
			(sn.node as Node3D).visible = false   # 倒下的雪人身體（正面看像棒棒糖）收起來
	if world.has_method("open_cage"):
		world.open_cage(bird.pos, std_cam)
	bird.yaw = atan2(offset.x, offset.z)
	bird.air = 0.0
	_cut_to(focus, offset, 99.0, WIN_FOV)
	var line := "……可以回家了嗎"
	if _done.has("snow_hole"):
		line = "……他頭上那個是什麼"
	elif _done.has("pile") or enemies.any(func(f): return f.data.get("pile") != null):
		line = "……那是腿嗎" if _victim_in_shot else "……我什麼都沒看到"
	elif _done.has("guard_carom") or _done.has("carom") or _done.has("clean_fall2"):
		line = "……一次兩個"
	# 企鵝先說「謝謝家豪！」，家豪 0.8 秒後才吐槽（一來一往）
	_pending_line = win_line if win_line != "" else "唉" + line

func _level_step_ended(dt: float) -> void:
	super(dt)
	_tick_chips(dt)
	if _finale_t >= 0.0:
		_finale_t += dt
		if world.has_method("tick_cage"):
			world.tick_cage(dt)
		return
	if _recap_t > 0.0:
		_recap_t -= dt
		if _recap_t <= 0.0:
			_start_win_show()
		return
	_ended_t += dt
	if world.has_method("tick_cage"):
		world.tick_cage(dt)
	if _pending_line != "" and _ended_t >= 1.9:
		bubble(_pending_line, bird, 1.7, int((WIN_SHOW + 3.0) * 1000))
		_pending_line = ""
	if _summary_pending and _ended_t >= WIN_SHOW:
		_summary_pending = false
		# 結算卡放右上角（那裡是樹林，不會擋到角色和洞裡的受害者）
		_summary_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_summary_panel.offset_right = -36
		_summary_panel.offset_top = 36
		_summary_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_summary_panel.grow_vertical = Control.GROW_DIRECTION_END
		_summary_panel.visible = true
		_skin_summary()
		_update_phase_label()
		_cut_to(_std_focus, _std_offset, 99.0, STD_FOV)
		bird.yaw = atan2(_std_offset.x, _std_offset.z)
		var std_cam2: Vector3 = _std_focus + _std_offset
		for e in enemies:
			if e.data.get("sunk", false):
				e.data.sunk_yaw = atan2(std_cam2.x - e.pos.x, std_cam2.z - e.pos.z)
				e.yaw = e.data.sunk_yaw

func _win_line() -> String:
	var best := _best()
	var list := _checklist()
	var n := list.filter(func(c): return best.has(c.id)).size()
	var stars_s := "★".repeat(n) + "☆".repeat(list.size() - n)
	var lines: PackedStringArray = ["企鵝救出來了！　%s（%d/%d）" % [stars_s, n, list.size()]]
	for c in list:
		var tag := "☑ " if best.has(c.id) else "☐ "
		lines.append(tag + String(c.text) + ("　新！" if _new_stars.has(c.id) else ""))
		if not best.has(c.id) and String(c.get("hint", "")) != "":
			lines.append("　　（%s）" % c.hint)
	lines.append("按 Enter 下一關")
	return "\n".join(lines)

func _lose_line(_left: int) -> String:
	if time >= time_limit:
		return "天黑了，企鵝還關在籠子裡…"
	return "家豪被%s抓住了…" % (_caught_by if _caught_by != "" else "工人")

func _defeat_title() -> String:
	return "今晚加菜：烤家豪……"

func _defeat_tip() -> String:
	return "把香蕉皮丟在紅線上"

## 照抓到家豪的人給不同的提示（關卡覆寫；回傳空字串就用 _defeat_tip()）
func _defeat_tip_for(_who: String) -> String:
	return ""

## 輸了的晚餐畫面：不要寫「還剩幾個敵人」，改成誰抓到的
func _show_defeat() -> void:
	super()
	_list_layer.visible = false
	# 共用的深色字條收起來，換成跟結算同一種筆記紙卡片：標題、一行提示、按鈕
	var band := _defeat_label.get_parent().get_parent() as Control
	if band:
		band.visible = false
	if _defeat_card and is_instance_valid(_defeat_card):
		_defeat_card.queue_free()
	_recast_dinner()
	var tip := _defeat_tip()
	if _caught_by != "" and _defeat_tip_for(_caught_by) != "":
		tip = _defeat_tip_for(_caught_by)
	if _miss_text != "":
		# 時機差一點：直接說香蕉皮該往哪邊挪
		var late := _miss_text.contains("晚")
		var who := _miss_text.substr(0, _miss_text.find("晚") if late else _miss_text.find("早"))
		tip = ("香蕉皮往%s那邊挪一點" % who) if late else ("香蕉皮離%s遠一點" % who)
	_last_tip = tip                  # 提示裡提到的人和東西：下一局準備的時候掛著名牌
	var panel := PanelContainer.new()
	UISkin.paper(panel, -0.01)
	var s := UISkin._box(UISkin.PAPER, UISkin.PAPER_EDGE, 6, 3)
	s.content_margin_left = 54
	s.content_margin_right = 42
	s.content_margin_top = 26
	s.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", s)
	_defeat_layer.add_child(panel)
	_defeat_card = panel
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var title := Label.new()
	title.text = "天黑了，企鵝還在籠子裡……" if time >= time_limit else _defeat_title()
	title.label_settings = UISkin.ls(34, UISkin.INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var tl := Label.new()
	tl.text = tip
	tl.label_settings = UISkin.ls(22, Color(UISkin.INK, 0.72))
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tl)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 4)
	v.add_child(gap)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 10)
	v.add_child(btns)
	btns.add_child(_go_button("重來 ▶", "R"))
	if not Booth.on():
		_key_hint(btns, "M", "地圖")      # 攤位模式按 M 沒作用（鎖住地圖），卡片上就不寫
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_bottom = -46

# ---------------------------------------------------------------- 過關後按 Enter 到下一關

func _unhandled_input(event: InputEvent) -> void:
	if phase == Phase.ENDED and outcome == "win" and event.is_action_pressed("battle_start"):
		get_viewport().set_input_as_handled()   # 先標記：換場景之後這個節點就不在樹上了
		_go_next()
		return
	super(event)

func _go_next() -> void:
	if Booth.on() and Booth.is_last(stage_id) and has_node("Booth"):
		get_node("Booth").thanks_and_restart()   # 攤位路線（冰羽踏雪 1～3）走完：謝謝試玩、換下一位
		return
	if _finale_t >= 0.0:
		# 收尾播放中：第一次按 Enter 直接跳到最後的卡片，卡片出來之後再按就回地圖
		if _finale_t < FINALE_CARD:
			_finale_t = FINALE_CARD
		else:
			_finale_leave()
		return
	var nxt := _next_stage()
	if nxt.is_empty():
		_start_finale()      # 這一章的最後一關：先播收尾
		return
	Engine.set_meta("stage_id", nxt.id)
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(nxt.scene)

## 這一章的小關清單（chapter.gd 的 STAGES）：[{scene 完整路徑, id}]
func _chapter_stages() -> Array:
	var cpath: String = get_script().resource_path.get_base_dir().get_base_dir() + "/chapter.gd"
	if not ResourceLoader.exists(cpath):
		return []          # 不在大關資料夾底下的場景（測試用的臨時關卡）
	var chapter := load(cpath) as Script
	if chapter == null:
		return []
	var stages: Array = chapter.get_script_constant_map().get("STAGES", [])
	var base := chapter.resource_path.get_base_dir()
	var out: Array = []
	for i in stages.size():
		out.append({"scene": base.path_join(String(stages[i].scene)), "id": "%s/%d" % [base.get_file(), i + 1]})
	return out

func _next_stage() -> Dictionary:
	var list := _chapter_stages()
	var here := _stage_key()
	for i in list.size():
		if list[i].scene == here and i + 1 < list.size():
			return list[i + 1]
	return {}

func _is_last_stage() -> bool:
	var list := _chapter_stages()
	return not list.is_empty() and list.back().scene == _stage_key()

# ---------------------------------------------------------------- 全章收尾（「冰雪島　完成！」）

const FINALE_A := 1.5          # 先看洞裡發抖的人幾秒
const FINALE_B := 3.9          # 拉高看整張地圖（極光、煙火、肚滑的企鵝）到第幾秒
const FINALE_LINE := 4.3       # 家豪說話
const FINALE_CARD := 5.4       # 卡片出現
var _finale_t := -1.0          # 收尾播到第幾秒（-1＝沒在播）
var _finale_card: Control
var _finale_said := false
var _finale_bird := Vector3.ZERO
var _finale_shots := {}

func _start_finale() -> void:
	_finale_t = 0.0
	_finale_said = false
	_summary_panel.visible = false
	if _list_layer:
		_list_layer.visible = false
	for i in range(_labels.size() - 1, -1, -1):
		if is_instance_valid(_labels[i].node):
			_labels[i].node.queue_free()
		_labels.remove_at(i)
	toast("", 0.0)
	if world.has_method("finale_show"):
		world.finale_show(true)
	_plan_bumps()
	# 三個鏡頭：洞裡的人 → 整張地圖 → 家豪在前景
	var look: Vector3 = world.get("camera_look") if world.get("camera_look") != null else Vector3.ZERO
	var south: Vector3 = (camera.global_position - look) if camera else Vector3(0, 0, 1)
	south.y = 0.0
	south = south.normalized() if south.length() > 0.1 else Vector3(0, 0, 1)
	var east := Vector3.UP.cross(south)             # 鏡頭的右手邊
	var b_pos := look + south * 26.0 + Vector3(0, 15.0, 0)
	var b_look := Vector3(look.x, 0.0, look.z)
	var fp = world.get("finale_cam_pos")
	var fl = world.get("finale_cam_look")
	if fp is Vector3 and fl is Vector3 and (fp as Vector3) != Vector3.ZERO:
		b_pos = fp
		b_look = fl
	_finale_shots = {"b_pos": b_pos, "b_look": b_look, "a_on": false}
	var sunk: Array = enemies.filter(func(e): return e.data.get("sunk", false))
	if not sunk.is_empty():
		var ctr := Vector3.ZERO
		for e in sunk:
			ctr += e.pos
		ctr /= float(sunk.size())
		var tgt: Vector3 = ctr + Vector3(0, 0.95, 0)
		var pick := south
		_soft_cam = true
		for a in [0.0, 0.4, -0.4, 0.8, -0.8, 1.3, -1.3]:
			var d: Vector3 = south.rotated(Vector3.UP, float(a))
			if not _blocked(ctr + d * 5.6 + Vector3(0, 1.1, 0), tgt, true):
				pick = d
				break
		_soft_cam = false
		_finale_shots.a_on = true
		_finale_shots.a_pos = ctr + pick * 5.6 + Vector3(0, 1.1, 0)
		_finale_shots.a_look = tgt
		for e in sunk:
			e.data.sunk_yaw = atan2(pick.x, pick.z)
			e.yaw = e.data.sunk_yaw
	# 家豪回到出發的地方（前景），背後是整個冰湖和天空；只挪外觀
	_finale_bird = ground(bird.start_pos)
	_finale_shots.c_pos = _finale_bird + south * 5.4 - east * 1.3 + Vector3(0, 1.45, 0)
	_finale_shots.c_look = _finale_bird + east * 1.7 - south * 5.0 + Vector3(0, 2.6, 0)
	_finale_update()

func _finale_leave() -> void:
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(LEVEL_SELECT_SCENE)

func _finale_stop() -> void:
	if _finale_t < 0.0 and _finale_card == null:
		return
	_finale_t = -1.0
	for f in enemies:
		f.data.erase("fin")
	if _finale_card and is_instance_valid(_finale_card):
		_finale_card.queue_free()
	_finale_card = null
	if world.has_method("finale_show"):
		world.finale_show(false)

## 收尾的每一格（照播到第幾秒決定鏡頭、台詞、卡片）
func _finale_update() -> void:
	if _finale_t < 0.0 or _cut_cam == null or not is_inside_tree():
		return
	var sh := _finale_shots
	var t := _finale_t
	var a_end := FINALE_A if sh.get("a_on", false) else 0.0
	_cut_cam.make_current()
	_cut_t = 99.0
	if t < a_end:
		_cut_cam.fov = 46.0
		_cut_cam.global_position = (sh.a_pos as Vector3) + ((sh.a_pos as Vector3) - (sh.a_look as Vector3)).normalized() * (t * 0.35)
		_cut_cam.look_at(sh.a_look, Vector3.UP)
		_cut_look = sh.a_look
	elif t < FINALE_B:
		# 整張地圖的夜景：慢慢往前推
		var k := (t - a_end) / maxf(FINALE_B - a_end, 0.1)
		_cut_cam.fov = 50.0
		var dirb: Vector3 = ((sh.b_look as Vector3) - (sh.b_pos as Vector3)).normalized()
		_cut_cam.global_position = (sh.b_pos as Vector3) + dirb * (k * 2.5)
		_cut_cam.look_at((sh.b_pos as Vector3) + dirb * 60.0, Vector3.UP)
		_cut_look = sh.b_look
	else:
		_cut_cam.fov = 46.0
		_cut_cam.global_position = sh.c_pos
		_cut_cam.look_at(sh.c_look, Vector3.UP)
		_cut_look = _finale_bird + Vector3(0, 1.2, 0)
	if t >= FINALE_LINE and not _finale_said:
		_finale_said = true
		bubble("……可以回家了吧", bird, 1.7, 60000)
	if t >= FINALE_CARD and (_finale_card == null or not is_instance_valid(_finale_card)):
		_finale_card = _make_finale_card()

func _make_finale_card() -> Control:
	var got := 0
	var total := 0
	for st in _chapter_stages():
		total += 3
		got += mini((best_stars.get(st.scene, {}) as Dictionary).size(), 3)
	var panel := PanelContainer.new()
	UISkin.paper(panel, -0.012)
	var s := UISkin._box(UISkin.PAPER, UISkin.PAPER_EDGE, 6, 3)
	s.content_margin_left = 56
	s.content_margin_right = 46
	s.content_margin_top = 30
	s.content_margin_bottom = 28
	panel.add_theme_stylebox_override("panel", s)
	_ui2.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	var title := Label.new()
	title.text = "冰羽踏雪　完成！"
	title.label_settings = UISkin.ls(44, UISkin.INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var st := Label.new()
	st.text = "★"
	st.label_settings = UISkin.ls(56, Color("f6c445"), 10, UISkin.INK)
	row.add_child(st)
	var n := Label.new()
	n.text = "%d／%d" % [got, total]
	n.label_settings = UISkin.ls(40, UISkin.INK)
	row.add_child(n)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(btns)
	btns.add_child(_go_button("回地圖 ▶", "Enter"))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.offset_right = -90
	return panel

# ---------------------------------------------------------------- 家豪：沿路線走、聞到飼料先去吃

func _tick_bird(dt: float) -> void:
	var b := bird
	b.t += dt
	match b.state:
		"dead", "cheer":
			if b.data.get("held", false):
				_hold_bird(b)
			return
		"lifted":
			# 被工人拎在胸前、臉朝鏡頭：腳懸空亂踢（一直拎著到輸了的畫面，不會趴回地上）
			_hold_bird(b)
			if b.t >= LIFT_TIME:
				b.hp = 0.0
				b.set_state("dead")
				b.data.held = true
			return
		"fly":
			var k := clampf(b.t / b.fly_dur, 0.0, 1.0)
			b.pos = ground(b.fly_from.lerp(b.fly_to, k))
			b.air = sin(k * PI) * b.fly_peak
			b.yaw = atan2(b.fly_to.x - b.fly_from.x, b.fly_to.z - b.fly_from.z)
			if k >= 1.0:
				b.air = 0.0
				b.set_state(b.after_fly)
		"slip":
			if b.t >= 2.0:
				b.set_state("charge")
		"feed":
			if b.feed_target < 0 or b.feed_target >= feeds.size():
				b.set_state("charge")
			else:
				var fp: Vector3 = feeds[b.feed_target].pos
				_bird_walk(fp, BIRD_WALK, dt, "feed")
				if flat_dist(b.pos, fp) < 0.35:
					b.set_state("eat")
		"eat":
			if b.t >= FEED_EAT_TIME:
				var fi := _nearest_feed(b.pos, 0.8)
				if fi >= 0:
					(feeds[fi].node as Node3D).queue_free()
					feeds.remove_at(fi)
					log_event("家豪吃掉一把飼料")
				b.set_state("linger")
		"linger":
			if b.t >= 1.0:
				b.set_state("charge")
		_:
			var fi := _nearest_feed(b.pos, FEED_SENSE)
			if fi >= 0:
				b.feed_target = fi
				b.set_state("feed")
				log_event("家豪看到飼料，先去吃")
				return
			# 擋路的人都解決了（掉進洞或追不上）：家豪衝向籠子（不用乾等）
			var spd := BIRD_WALK
			if not enemies.any(func(f): return f.alive() and f.state != "giveup"):
				spd = BIRD_RUN
				if not _ran:
					_ran = true
					pass
			# 轉折點掉進洞裡了（飼料放在薄冰上、那塊冰後來被踩破）：那個點不用去了，直接走下一個
			# （不跳過的話，家豪會在洞的兩邊來回飛，永遠到不了）
			while path_i < path.size() and world.in_water((path[path_i] as Vector3).x, (path[path_i] as Vector3).z):
				path_i += 1
				log_event("家豪的轉折點變成洞了，直接往下一個點走")
			if path_i < path.size():
				var tgt: Vector3 = ground(path[path_i])
				# 這一段是從哪裡出發的（用來判斷「已經越過轉折點」：飛過洞落地時常常越過 0.3 公尺的範圍）
				if int(b.data.get("leg_i", -1)) != path_i:
					b.data.leg_i = path_i
					b.data.leg_from = b.pos
				var lf: Vector3 = b.data.leg_from
				var leg := Vector2(tgt.x - lf.x, tgt.z - lf.z)
				var passed: bool = leg.length() > 0.01 and Vector2(b.pos.x - lf.x, b.pos.z - lf.z).dot(leg) >= leg.length_squared()
				if flat_dist(b.pos, tgt) < 0.3 or passed:
					path_i += 1
				else:
					_bird_walk(tgt, spd, dt, "charge")
			else:
				_bird_walk(world.cage, spd, dt, "charge")

# ---------------------------------------------------------------- 工人：照畫好的路線衝；守衛沿箭頭撲

func _tick_enemy(f: Fighter, dt: float) -> void:
	# 已經在滑的人不會再踩到香蕉皮（不然會被第二片從半路彈回來，預告就不準了）
	f.can_slip = f.state not in ["kslide", "stunned", "crack"]
	if f.state == "crack":
		f.t += dt          # 踩在裂開的薄冰上：定住，等冰破
		return
	if bird.state == "lifted" or bird.data.get("held", false):
		return
	if f.data.get("pile") != null:
		return
	if f.state == "slip" and f.alive():
		# 雪地上踩到香蕉皮：只跌一下就爬起來繼續追（冰上才會滑出去）
		f.t += dt
		if f.t >= 1.2:
			f.set_state("chase")
		return
	if f.data.get("sunk", false) or not f.alive() or f.state in ["kslide", "stunned", "getup"]:
		super(f, dt)
		return
	if phase != Phase.RUNNING:
		return
	f.t += dt
	if world.in_water(f.pos.x, f.pos.z):
		fall_in(f)
		return
	match f.state:
		"rush":
			var rush: Array = f.data.rush
			var ri: int = f.data.ri
			if ri >= rush.size():
				f.set_state("chase")
				return
			var tgt: Vector3 = ground(rush[ri])
			if flat_dist(f.pos, tgt) < 0.25:
				f.data.ri = ri + 1
			else:
				_walk(f, tgt, RUSH_SPEED, dt)
				anim(f, "Run")
		"guard":
			_face(f, bird.pos)
			anim(f, "Idle")
			if bird.alive() and flat_dist(f.pos, bird.pos) < LUNGE_R:
				log_event("%s撲過來了" % f.name)
				f.data.lunge_to = lunge_point(f)
				f.set_state("lunge")
		"lunge":
			var lt: Vector3 = f.data.get("lunge_to", bird.pos)
			if flat_dist(f.pos, lt) < 0.3:
				f.set_state("chase")
			else:
				_walk(f, lt, RUSH_SPEED * 1.2, dt)
				anim(f, "Run")
		"giveup":
			# 追不上了：坐在原地喘氣
			anim(f, "Idle")
		_:
			# chase（或被撞停下來之後）：跑到家豪前面去攔；追不上就放棄
			if f.state != "chase":
				f.set_state("chase")
				f.data.erase("chase_to")
			# 爬起來就認定一個攔截點直直跑過去（跟準備時預告的新紅線一樣），到了再重新看
			var ip = f.data.get("chase_to")
			if ip == null or flat_dist(f.pos, ip) < 0.3:
				ip = intercept_point(f)
				f.data.chase_to = ip
				if ip != null:
					log_event("%s改追攔截點 (%.2f, %.2f)，從 (%.2f, %.2f)" % [f.name, ip.x, ip.z, f.pos.x, f.pos.z])
			if ip == null:
				f.set_state("giveup")
				log_event("%s追不上了" % f.name)
				pop_label("追不上了…", f.pos + Vector3(0, 3.0, 0), Color(0.85, 0.85, 0.85), 1500, f)
				if not _told_giveup:
					_told_giveup = true
					toast("被甩到後面就追不上了", 1.8)
				return
			_walk(f, ip, RUSH_SPEED, dt)
			anim(f, "Run")
	if world.in_water(f.pos.x, f.pos.z):
		fall_in(f)

func _level_step(dt: float) -> void:
	super(dt)
	_step_thin(dt)
	if _feed_node != null and is_instance_valid(_feed_node) and feed_pos != null and flat_dist(bird.pos, feed_pos) < 0.7:
		# 家豪路過飼料：邊走邊啄，不停
		_feed_node.queue_free()
		_feed_node = null
		log_event("家豪邊走邊啄掉飼料")
		pop_label("啄", bird.pos + Vector3(0, 2.0, 0), Color(1, 1, 1), 600, bird)
	_tick_chips(dt)
	if _cut_t > 0.0:
		_cut_t -= dt
		if _cut_t <= 0.0:
			if _cut_cam.current:
				camera.make_current()
			if _inset:
				_inset.finish()
	if not bird.alive() or bird.air > 0.5 or bird.state == "lifted":
		return
	for f in enemies:
		if f.alive() and f.state in ["rush", "chase", "guard", "lunge"] and flat_dist(f.pos, bird.pos) < CATCH:
			_caught_by = f.name
			_catcher = f
			bird.set_state("lifted")
			_face(f, bird.pos)
			# 旁邊有雪人或樹：轉身背對它，家豪拎在另一邊，不會嵌進去
			for ob in world.obstacles:
				var c2: Vector2 = ob[0]
				var away := Vector2(f.pos.x - c2.x, f.pos.z - c2.y)
				if float(ob[1]) > 0.0 and away.length() < float(ob[1]) + 2.0 and away.length() > 0.01:
					f.yaw = atan2(away.x, away.y)
					break
			anim(f, "Idle")
			log_event("%s抓住了家豪" % f.name)
			var fw := Vector3(sin(f.yaw), 0, cos(f.yaw))
			var sd := fw.cross(Vector3.UP)          # 工人的右手邊：家豪拎在這一邊（畫面上是左邊）
			var hold_miss: bool = Time.get_ticks_msec() < _miss_hold_until and not silent
			for li in range(_labels.size() - 1, -1, -1):   # 只留「……完了」，其他跳字清掉（剛跳出來的「差一點！」先留著）
				if not _labels[li].get("fixed", false) and not hold_miss:
					if is_instance_valid(_labels[li].node):
						_labels[li].node.queue_free()
					_labels.remove_at(li)
			# 泡泡放在家豪外側上方：不蓋住工人的臉
			_pop_keep = hold_miss
			bubble(caught_line if caught_line != "" else "……完了", bird, 2.15, 4000, sd * 0.7)
			_pop_keep = false
			if hold_miss:
				_catch_cut = [f]         # 等「差一點！」的特寫演完再切到被抓的鏡頭
				_catch_time = time
			else:
				_catch_stage(f)
			return

var _pop_keep := false

## 被抓的鏡頭：別人站開、鏡頭在工人正前方偏家豪那一邊（工人和被拎著的家豪都完整入鏡）
func _catch_stage(f: Fighter) -> void:
	var fw := Vector3(sin(f.yaw), 0, cos(f.yaw))
	var sd := fw.cross(Vector3.UP)
	var others := 0
	for o in enemies:
		if o != f and o.alive() and flat_dist(o.pos, f.pos) < 3.4:
			# 別人往畫面的另一邊站開（至少 2.5 公尺），不要跟抓到家豪的人疊成一團
			others += 1
			o.pos = ground(f.pos - sd * (2.5 + 1.9 * (others - 1)) - fw * 0.5)
			o.yaw = f.yaw + 0.35
	var c_tgt: Vector3 = f.pos + sd * 0.75 + Vector3(0, 1.5, 0)
	var c_off: Vector3 = fw * (5.0 + 1.0 * others) + sd * (0.9 - 0.9 * others) + Vector3(0, -0.2, 0)
	_cut_smart(c_tgt, c_off, LIFT_TIME + 3.0, false, [0.0, 0.3, -0.3, 0.6, -0.6])

## 守衛撲過去的點：家豪的路線上，第一個走進紅圈的位置
func lunge_point(f: Fighter) -> Vector3:
	var pts: Array = [bird.start_pos]
	for p in path:
		pts.append(ground(p))
	pts.append(world.cage)
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var n := maxi(int(flat_dist(a, b) / 0.2), 1)
		for k in range(0, n + 1):
			var q := a.lerp(b, float(k) / n)
			if flat_dist(q, f.pos) < LUNGE_R:
				return q
	return f.pos

## 香蕉皮：在冰上衝刺的工人踩到，沿這一步的方向直線滑出去（並切特寫）
func make_slip(f: Fighter, what := "香蕉皮") -> void:
	if not f.is_bird and world.on_ice(f.pos.x, f.pos.z):
		var dir := Vector3(sin(f.yaw), 0.0, cos(f.yaw))
		log_event("%s踩到%s，在冰上一路滑出去" % [f.name, what])
		if f.state == "lunge":
			mark("guard_slip")
		var pr: Array = predict_slide(f, dir)
		start_slide(f, dir)
		# 特寫：同時拍到起滑點和預計停下的地方
		var end_p: Vector3 = f.pos
		if not pr.is_empty():
			end_p = pr.back().end
		var mid: Vector3 = (f.pos + end_p) * 0.5
		var span := maxf(flat_dist(f.pos, end_p), 3.0)
		var side := (end_p - f.pos)
		side.y = 0.0
		side = side.normalized().cross(Vector3.UP) if side.length() > 0.1 else Vector3.RIGHT
		# 特寫跟著滑的人走（近、低），鏡頭在靠玩家的那一側
		if camera and side.dot(camera.global_position - f.pos) < 0.0:
			side = -side
		# 挑機位：這一側 → 另一側，先正對、再左右偏 20°、40°，都不行再拉高一點。挑第一個
		#   沒被樹、籠子、冰晶擋住，家豪不在鏡頭旁邊（會擋在鏡頭前面、被畫面邊切一半），接下來這幾秒也不會有人走到鏡頭前面的。
		# 找不到就放寬擺設的判定（在畫面邊上沒關係）；每個角度都會被人擋到一陣子（例如滑過站著的守衛旁邊），
		# 就挑被擋最短的那個；連擺設都過不了才用正對這一側。
		var t0: Vector3 = f.pos + dir * 0.9 + Vector3(0, 1.2, 0)
		var t1: Vector3 = end_p + dir * 0.9 + Vector3(0, 1.2, 0)
		var dur := minf(span / SLIDE_SPEED + 1.0, 2.6)
		var track: Array = _slip_track(f, pr)
		var cands: Array = []
		for lift in [0.0, 1.8]:
			for a in [0.0, 0.35, -0.35, 0.7, -0.7]:
				for sgn in [1.0, -1.0]:
					cands.append([(side * 5.2 * float(sgn) + dir * 1.2).rotated(Vector3.UP, float(a)) + Vector3(0, 2.3 + float(lift), 0), float(lift) > 0.0])
		var pick: Vector3 = cands[0][0]
		var least := 1 << 30           # 目前找到被人擋最短的（幾個取樣點被擋）
		for soft in [false, true]:
			for c in cands:
				var off_t: Vector3 = c[0]
				if not c[1]:          # 拉高的鏡頭從家豪頭上越過去，不怕他在旁邊
					var near := 99.0
					for k in 3:
						near = minf(near, flat_dist(f.pos.lerp(end_p, k * 0.5) + Vector3(off_t.x, 0, off_t.z), bird.pos))
					if near < 4.6:
						continue
				_soft_cam = soft
				var bad := _blocked(t0 + off_t, t0, true) or _blocked(t1 + off_t, t1, true)
				_soft_cam = false
				if bad:
					continue
				var hid := _slip_cam_hidden(f, track, dir, off_t, dur)
				if hid < least:
					least = hid
					pick = off_t
				if hid == 0:
					break
			if least == 0:
				break         # 已經有整段都拍得清楚的：不用放寬（一樣短的時候，嚴格那一輪先找到的優先）
		# 他是腳朝前滑：鏡頭在側面偏前一點，拍得到嚇壞的臉和亂揮的手
		_follow_off = pick
		_shot_word = "%s滑倒了！" % f.name
		_cut_to(t0, _follow_off, dur)
		_follow = f
		_slowmo_until = Time.get_ticks_msec() + 300
		return
	toast("跌倒了…（雪地上不會滑）", 1.0)
	super(f, what)

const SLIP_CAM_NEAR := 3.6     # 滑倒特寫：別人的頭離鏡頭比這個近、又在畫面裡，就算擋住（大頭會佔掉半個畫面）

## 滑的人接下來的路：滑行預測的第一段（穿過畫門的話只取門前那段，出了門鏡頭本來就要跟過去）
func _slip_track(f: Fighter, pr: Array) -> Array:
	if pr.is_empty():
		return [f.pos]
	var one: Dictionary = pr[0]
	if one.has("segs"):
		return (one.segs as Array)[0]
	return one.get("pts", [f.pos])

## 滑倒特寫的機位 off 會被人擋住多久。切過去之後鏡頭會跟著滑的人走 dur 秒：
## 照別人的紅線和速度預測他們這段時間會走到哪，每 0.2 秒看一次：鏡頭前面有別人的大頭、或有人擋在鏡頭和滑的人中間，就算這一次被擋。
## 回傳被擋的次數（0＝整段都拍得清楚）。
## （原本只看切過去那一瞬間：丹穴山第 1 關阿土那時候還在旁邊，一秒後就走到鏡頭正前面，帽子蓋掉半個畫面）
## 只讀資料，不動戰局。
func _slip_cam_hidden(f: Fighter, track: Array, dir: Vector3, off: Vector3, dur: float) -> int:
	var others: Array = []        # [路線, 速度, 頭的高度]
	for o in enemies:
		if o == f:
			continue
		var pts: Array = [o.pos]
		var spd := 0.0
		if o.data.get("pile") != null:
			pts = [o.data.pile]
		elif not o.alive() or o.data.get("sunk", false):
			pass
		elif o.state == "kslide":
			pts = [o.pos, o.pos + (o.data.get("sdir", Vector3.ZERO) as Vector3) * SLIDE_SPEED * dur]
			spd = SLIDE_SPEED
		elif o.state == "chase":
			pts = _chase_line(o)
			spd = RUSH_SPEED
		elif o.state == "lunge":
			pts = _raw_route(o)
			spd = RUSH_SPEED * 1.2
		elif o.state in ["rush", "idle", "patrol", "look", "alert"] and not o.data.get("guard", o.get_meta("guard", false)):
			pts = _raw_route(o)
			spd = RUSH_SPEED
		others.append([pts, spd, 1.0 if o.data.get("sunk", false) else 1.9])
	var hidden := 0
	var t := 0.0
	while t <= dur + 0.001:
		var look: Vector3 = _along(track, t * SLIDE_SPEED) + dir * 0.9 + Vector3(0, 1.2, 0)
		var cam: Vector3 = look + off
		var dist := off.length()
		var fwd := -off / maxf(dist, 0.001)
		for oo in others:
			var head: Vector3 = _along(oo[0], t * float(oo[1])) + Vector3(0, float(oo[2]), 0)
			var v := head - cam
			var depth := v.dot(fwd)
			if depth < 0.3:
				continue                                  # 在鏡頭後面
			var lateral := (v - fwd * depth).length()
			if (lateral - 1.4) / depth > 1.05:
				continue                                  # 在畫面外（頭的半徑也算進去）
			if v.length() < SLIP_CAM_NEAR or (depth < dist - 1.4 and lateral < 1.2):
				hidden += 1                               # 一顆大頭佔掉半個畫面／擋在鏡頭和滑的人中間
				break
		t += 0.2
	return hidden

## 工人接下來要走的折線（包含他現在的位置）
func planned_route(f: Fighter) -> Array:
	var pts := _raw_route(f)
	f.data.erase("thin_stop")
	if world.thin.is_empty() or pts.size() < 2:
		return pts
	# 路上有薄冰：走到邊緣就會踩破，後面的路走不到 → 在薄冰邊緣截斷（預告、畫線都用截斷後的）
	var out: Array = [pts[0]]
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var n := maxi(int(flat_dist(a, b) / 0.05), 1)
		for k in range(1, n + 1):
			var q := a.lerp(b, float(k) / n)
			var ti: int = world.thin_at(q.x, q.z)
			if ti >= 0:
				out.append(ground(q))
				f.data.thin_stop = ti
				return out
		out.append(b)
	return out

func _raw_route(f: Fighter) -> Array:
	var pts: Array = [f.pos]
	if f.data.get("guard", f.get_meta("guard", false)):
		if f.state in ["guard", "idle", "patrol"]:
			pts.append(lunge_point(f))
		elif f.state == "lunge":
			pts.append(f.data.get("lunge_to", f.pos))
		return pts
	var rush: Array = f.data.get("rush", f.get_meta("rush", []))
	var ri: int = f.data.get("ri", 0)
	if f.state in ["rush", "idle", "patrol", "look", "alert"]:
		for i in range(ri, rush.size()):
			pts.append(ground(rush[i]))
	return pts

## 攔截點：沿著家豪接下來要走的路往前看，找第一個工人能比家豪先到（或同時到）的點；追不上回傳 null
func intercept_point(f: Fighter):
	var pts: Array = [bird.pos]
	for i in range(path_i, path.size()):
		pts.append(ground(path[i]))
	pts.append(world.cage)
	var walked := 0.0
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var seg := flat_dist(a, b)
		var n := maxi(int(seg / 0.5), 1)
		for k in range(0, n + 1):
			var q := a.lerp(b, float(k) / n)
			if flat_dist(f.pos, q) / RUSH_SPEED <= (walked + seg * float(k) / n) / BIRD_WALK:
				if chase_avoids_holes and _crosses_hole(f.pos, q):
					continue        # 直線過去會掉進開著的洞：換下一個點
				return q
		walked += seg
	return null

func _chase_line(f: Fighter) -> Array:
	var ip = f.data.get("chase_to")
	if ip == null:
		ip = intercept_point(f)
	return [f.pos, ip] if ip != null else [f.pos]

## 滑行時撞到別人：兩個人一起往前滑（一片香蕉皮可以帶走兩個人）
## 定在裂開的薄冰上的人：滑過來的人不會再把他撞走（他馬上就要掉下去了），自己滑進那塊冰也一起定住
func _slide_skip(_f: Fighter) -> Array:
	return enemies.filter(func(e): return e.state == "crack")

func _tick_slide(f: Fighter, dt: float) -> void:
	var r := slide_step(f, f.pos, f.data.sdir, f.data.snow, dt, _slide_skip(f))
	if r.kind == "wall":
		# 撞到雪人：雪人的頭掉下來扣在他頭上
		for sn in world.get("snowman_nodes"):
			if flat_dist(sn.pos, f.pos) < 1.6 and (sn.head as Node3D).get_parent() == sn.node:
				var h := sn.head as Node3D
				sn.node.remove_child(h)
				world.add_child(h)
				f.data.snow_hat = h
				# 雪人剩下的身體也倒了（一眼看得出「雪人被撞爛、頭跑到他頭上」）
				(sn.node as Node3D).rotation.z = 1.35
				for nm in ["Scarf", "ScarfTail"]:
					var sc := (sn.node as Node3D).find_child(nm, true, false) as Node3D
					if sc:
						sc.visible = false   # 倒下時不露出圍巾（正面看像救生圈）
				(sn.node as Node3D).position = (sn.pos as Vector3) + Vector3(0, 0.25, 0)
				# 倒掉的雪人不再擋路（等他停下來才拿掉，不然這一步會直接穿過去）
				f.data.knock_at = Vector2(sn.pos.x, sn.pos.z)
				log_event("雪人的頭掉下來扣在%s頭上" % f.name)
				pop_label("咚！", f.pos + Vector3(0, 3.4, 0), Color(1, 1, 1), 900, f)
				sfx("bonk")
				# 雪人頭扣上去的那一下：停格、慢動作、正面近拍（不然發生得太快，容易漏看）
				f.data.hat_off_t = _clock
				_hitstop_until = Time.get_ticks_msec() + 120
				_slowmo_until = Time.get_ticks_msec() + 120 + 450
				_snow_cut(f)
				break
	if r.kind == "thin":
		f.pos = r.pos
		_crack(f, int(r.thin))       # 滑上薄冰：定住 0.3 秒，冰破了才掉下去
		return
	if r.kind != "hit":
		super(f, dt)
		# 差一點：從別人身邊滑過去沒撞到 → 那個人嚇一跳回頭看
		# （只在對方已經落到滑行方向的後面、這一趟又沒撞到任何人時才算）
		if f.state == "kslide" and not f.data.get("missed", false) and not f.data.get("hit_any", false):
			var sdir: Vector3 = f.data.sdir
			for o in enemies:
				if o == f or not o.alive() or o.state in ["kslide", "stunned", "giveup", "crack"]:
					continue
				if o.data.get("guard", false) and o.state == "guard":
					continue      # 站著的守衛不算「差一點」
				if not (f.data.get("ahead", []) as Array).has(o):
					continue      # 起滑的時候就在後面的人（排隊走同一條線的下一個）不算
				if show_timing or timing_slider != "" or timing_crosser != "":
					var tp := _timing_pair()
					if tp.size() == 2 and (f != tp[0] or o != tp[1]):
						continue  # 這一關指定了誰滑誰穿越：只有那一組才有「時機差一點」
				var rel: Vector3 = o.pos - f.pos
				rel.y = 0.0
				if flat_dist(o.pos, f.pos) < 3.0 and rel.dot(sdir) < 0.0:
					f.data.missed = true
					o.yaw = _yaw_to(o.pos, f.pos)
					pop_label("差一點！", f.pos + Vector3(0, 3.2, 0), Color(1, 1, 1), 1300, f)
					_miss_text = _late_by(f, o)
					log_event("%s從%s身邊滑過去，差一點（%s）" % [f.name, o.name, _miss_text])
					# 擦身而過：慢動作＋近拍，兩個人都入鏡
					var mid: Vector3 = (f.pos + o.pos) * 0.5
					var side := sdir.cross(Vector3.UP)
					if camera and side.dot(camera.global_position - mid) < 0.0:
						side = -side
					_shot_word = "差一點！"
					_cut_smart(mid + Vector3(0, 1.5, 0), side * 5.8 + Vector3(0, 1.1, 0) + sdir * 0.8, 1.3, false, [0.0, 0.3, -0.3, 0.6, -0.6])
					_slowmo_until = Time.get_ticks_msec() + 800
					_miss_hold_until = Time.get_ticks_msec() + 950
					break
		return
	var o: Fighter = r.other
	f.data.hit_any = true
	log_event("%s撞到%s，連環撞！" % [f.name, o.name])
	pop_label("連環撞！", o.pos + Vector3(0, 3.6, 0), Color(1.0, 0.97, 0.9), 900, o)
	_star_burst((f.pos + o.pos) * 0.5 + Vector3(0, 1.7, 0))
	f.data.vis_snap = true
	o.data.vis_snap = true
	start_slide(o, f.data.sdir)
	o.data.hit_by = f
	_on_carom(f, o)
	# 撞上的那一下：停格 0.14 秒 → 慢動作半秒（只是畫面推進變慢，戰局一步都沒少）→ 跟著兩個人滑出去
	f.data.pop_t = _clock
	o.data.pop_t = _clock
	_hitstop_until = Time.get_ticks_msec() + 140
	_slowmo_until = Time.get_ticks_msec() + 140 + 520
	_shake_until = Time.get_ticks_msec() + 300
	_impact_cut(f, o)

# ---------------------------------------------------------------- 鏡頭特寫

var _hitstop_until := 0
var _miss_hold_until := 0          # 「差一點！」的特寫至少演到這個時間（真實時間，毫秒）
var _catch_cut: Array = []         # 等著切過去的「被抓」鏡頭 [對準哪, 鏡頭位移]
var _catch_time := 0.0
var _cut_look := Vector3.ZERO      # 特寫鏡頭對準的地方（主體）

## 撞上的近拍：鏡頭在兩個人的斜前方、低機位（兩張臉都看得到），之後跟著被撞的人滑
func _impact_cut(f: Fighter, o: Fighter) -> void:
	if silent or _cut_cam == null or not is_inside_tree():
		return
	var sd: Vector3 = f.data.sdir
	var side := sd.cross(Vector3.UP)
	if camera and side.dot(camera.global_position - f.pos) < 0.0:
		side = -side
	var tgt: Vector3 = (f.pos + o.pos) * 0.5 + sd * 0.6 + Vector3(0, 1.5, 0)
	var off: Vector3 = side * 4.8 + sd * 2.4 + Vector3(0, 0.7, 0)
	var other: Vector3 = -side * 4.8 + sd * 2.4 + Vector3(0, 0.7, 0)
	_soft_cam = true
	if _blocked(tgt + off, tgt, true) and not _blocked(tgt + other, tgt, true):
		off = other
	_soft_cam = false
	var left := 3.0
	var pr: Array = predict_slide(o, sd)
	if not pr.is_empty():
		left = flat_dist(o.pos, pr.back().end) / SLIDE_SPEED + 1.2
	_shot_word = "連環撞！"
	_cut_to(tgt, off, maxf(left, 1.6), 52.0)
	_follow = o
	_follow_off = off * 1.25

## 雪人頭扣上去的近拍：正面、看得到整顆雪人頭
func _snow_cut(f: Fighter) -> void:
	if silent or _cut_cam == null or not is_inside_tree():
		return
	var base: Vector3 = (camera.global_position - f.pos) if camera else Vector3.BACK
	base.y = 0.0
	base = base.normalized() if base.length() > 0.1 else Vector3.BACK
	var tgt: Vector3 = f.pos + Vector3(0, 2.0, 0)
	var pick := base
	_soft_cam = true
	for a in [0.0, 0.5, -0.5, 1.0, -1.0]:
		var d: Vector3 = base.rotated(Vector3.UP, float(a))
		if not _blocked(f.pos + d * 5.2 + Vector3(0, 1.5, 0), tgt, true):
			pick = d
			break
	_soft_cam = false
	f.data.vis_yaw = atan2(pick.x, pick.z)       # 坐下來的時候臉朝鏡頭（只是外觀）
	_shot_word = "雪人頭扣上去了！"
	_cut_to(tgt, pick * 5.2 + Vector3(0, -0.5, 0), 1.5, 50.0)

## 特寫鏡頭被場景的東西擋住時往前推（丹穴山的小吃攤會覆寫）
func _clear_off(_target: Vector3, off: Vector3) -> Vector3:
	return off

func _cut_to(target: Vector3, offset: Vector3, sec: float, fov := 60.0) -> void:
	_follow = null
	if silent or _cut_cam == null or not is_inside_tree():
		return
	_cut_cam.fov = fov
	_cut_cam.global_position = target + _clear_off(target, offset)
	_cut_cam.look_at(target, Vector3.UP)
	_cut_t = sec
	_cut_look = target
	if _use_inset():
		_inset_sort()
		_inset.shoot(_cut_cam, _shot_word)
		return
	if _inset:
		_inset.clear()
	_cut_cam.make_current()

# ---------------------------------------------------------------- 每一畫面

func _process(dt: float) -> void:
	super(dt)
	if Time.get_ticks_msec() < _hitstop_until:
		Engine.time_scale = 0.03       # 停格（只是畫面推進變慢）
	if defeat_shown:
		_catch_cut = []
	if not _catch_cut.is_empty() and (Time.get_ticks_msec() >= _miss_hold_until or time - _catch_time > 0.5 or phase == Phase.ENDED):
		_miss_hold_until = 0
		for li in range(_labels.size() - 1, -1, -1):
			if not _labels[li].get("fixed", false):
				if is_instance_valid(_labels[li].node):
					_labels[li].node.queue_free()
				_labels.remove_at(li)
		var who: Fighter = _catch_cut[0]
		_catch_cut = []
		_catch_stage(who)
	var cut := _cut_cam != null and _cut_cam.current
	if (cut or _inset_on()) and _follow != null and phase == Phase.RUNNING and _follow.state == "kslide":
		var sd3: Vector3 = _follow.data.get("sdir", Vector3.ZERO)
		var tgt3: Vector3 = _follow.pos + sd3 * 0.9 + Vector3(0, 1.2, 0)
		var pusher = _follow.data.get("hit_by")
		if pusher != null and (pusher as Fighter).state == "kslide":
			tgt3 = (_follow.pos + (pusher as Fighter).pos) * 0.5 + sd3 * 0.3 + Vector3(0, 1.3, 0)
		_cut_cam.global_position = _cut_cam.global_position.lerp(tgt3 + _clear_off(tgt3, _follow_off), 0.25)
		_cut_cam.look_at(tgt3, Vector3.UP)
		_cut_look = tgt3
	if _inset_on():
		_inset.track(_cut_cam, _bird_in_lens())
		for e in _labels:                  # 照片開著的時候才跳出來的字
			if is_instance_valid(e.node):
				(e.node as VisualInstance3D).layers = PhotoInset.MAIN_ONLY
				if e.get("burst") != null and is_instance_valid(e.burst):
					(e.burst as VisualInstance3D).layers = PhotoInset.MAIN_ONLY
	if phase == Phase.PREPARE:
		# 瞄準飼料時黃線當場彎過準星（守衛的紅箭頭、攔截虛線都跟著重算）；沒在瞄就是放好的那一條
		var prev = feed_pos
		if _aiming_feed() and aim_point != null and aim_error == "":
			prev = aim_point
		path = _build_path(prev)
	_update_mini_light()
	_turn_heads()
	_style_peels()
	# 特寫時收起場上的小道具和招牌字（結束後的演出由 _end 控制）
	if phase != Phase.ENDED and world.has_method("set_clutter"):
		world.set_clutter(not cut)
	# 救企鵝模式不用血條、不用右上角敵人欄
	for f in all_fighters():
		if f.bar:
			f.bar.visible = false
	if _enemy_col:
		_enemy_col.visible = false
	var hint := get_node_or_null("../HUD/Hint") as Label
	if hint:
		hint.visible = false   # 操作說明改在 H 說明卡的最後一頁（H 現在是「這一關的提示」）
	if crosshair:
		crosshair.visible = not cut and (phase == Phase.PREPARE or (phase == Phase.RUNNING and not items.is_empty() and charges[selected] != 0))
	if _phase_label:
		_phase_label.visible = not cut and _phase_label.text != ""   # 特寫時連計時器一起收起來；沒字時收起膠囊
	# 準備時按住 Tab：從正上方看整個場地（方便算距離和時間）
	if _top_cam == null:
		_top_cam = Camera3D.new()
		_top_cam.fov = 55.0
		world.add_child(_top_cam)
	var want_top: bool = phase == Phase.PREPARE and not cut and (Input.is_physical_key_pressed(KEY_TAB) or force_top)
	if want_top and not _top_cam.current:
		var c: Vector3 = world.get("camera_look") if world.get("camera_look") != null else Vector3.ZERO
		_top_cam.global_position = Vector3(c.x, 26.0, c.z + 0.01)
		_top_cam.look_at(Vector3(c.x, 0, c.z), Vector3.FORWARD)
		_top_cam.make_current()
	elif not want_top and _top_cam.current:
		camera.make_current()
	var top_now := _top_cam.current
	if _list_layer and phase == Phase.PREPARE:
		for ch in _list_layer.get_children():
			(ch as CanvasItem).visible = not top_now   # 俯視時收起左邊面板和大標題
	if world.has_method("set_snow"):
		world.set_snow(not top_now)
	if _hotbar:
		# 道具格在左下角（原本在正下方會擋住家豪的起點）；不浮出「香蕉皮」三個字；開打後用完就收起來
		_hotbar.name_t = 0.0
		var left := phase == Phase.PREPARE
		for c in charges:
			if c != 0:
				left = true
		_hotbar.visible = not cut and phase != Phase.ENDED and left and not _demo_playing
	if cut and _preview:
		_preview.visible = false
		for d in _dots:
			d.visible = false
	_update_aim_marker(cut)
	_update_buttons(cut)
	_update_view_hint(cut)
	_update_tries(cut)
	_finale_update()
	if _toast_label and _toast_label.visible:
		var top := -200.0
		var vc := get_viewport().get_camera_3d()
		if vc and not vc.is_position_behind(bird.pos):
			var vs := get_viewport().get_visible_rect().size
			var bs := vc.unproject_position(bird.pos + Vector3(0, 0.9, 0))
			if absf(bs.x - vs.x * 0.5) < 300.0 and bs.y > vs.y - 290.0 and bs.y < vs.y - 90.0:
				top = -(vs.y - bs.y) - 190.0
		_toast_label.offset_top = top
		_toast_label.offset_bottom = top + 40.0
	_bird_tag.visible = false   # 家豪不掛名牌：腳下的光圈就夠了
	_bird_tag.position = bird.pos + Vector3(0, 2.4 + bird.air, 0)
	_bird_ring.position = bird.pos + Vector3(0, 0.04, 0)
	_bird_ring.rotation.y = _clock * 0.6
	_bird_ring.visible = bird.alive() and phase != Phase.ENDED and not cut
	for f in enemies:
		(_intents[f] as Label3D).visible = (_intents[f] as Label3D).visible and not cut
	if _how_label and cut:
		_how_panel.visible = false
	# 畫面上少放字：「怎麼玩」幾秒後收成左上角的「? 提示 H」（按 H 打開說明卡，第一頁就是這一關的提示）；大標題 4 秒後收起
	if phase == Phase.PREPARE and not cut and _how_label:
		var t_in := _clock - _prep_t0
		var first_time: bool = attempts.is_empty()     # 說明、大標題、示範都只在第一次進這一關時出現
		# 示範播放時先不貼說明（畫面上只留示範的一行字）；示範播完再貼幾秒
		var show_how: bool = first_time and not _demo_playing and t_in < (15.0 if _aid("demo") else 5.0)
		show_how = show_how and not tut_on()      # 新手教學進行中：畫面上只留教學的便利貼
		_how_panel.visible = show_how and not (_top_cam != null and _top_cam.current)
		if _goal_label:
			# 紅色大標題只在第一關、第一次進來時出現一下
			_goal_label.visible = false
		if _how_tab:
			_how_tab.visible = not show_how and not _demo_playing and not tut_on()
			if _how_new:
				_how_new.visible = _hint_fresh()
				_how_new.scale = Vector2.ONE * (1.0 + 0.18 * sin(_clock * 6.0))
	elif _how_tab:
		_how_tab.visible = false
	if _list_label:
		(_list_label.get_parent() as Control).visible = not cut and not defeat_shown
	var cl = world.get("_cage_label")
	if cl:
		var peeking: bool = enemies.any(func(e): return _clock - float(e.data.get("peek_t", -9.0)) < 1.4)
		(cl as Label3D).visible = world.get("_freed") or (phase == Phase.PREPARE and not cut and not peeking)   # 特寫時籠子的「救我！」不要蓋到人臉
	_path_line.visible = not cut
	_route_line.visible = not cut
	_peel_line.visible = not cut
	for f in _guard_labels:
		var gl: Label3D = _guard_labels[f]
		var show_g: bool = not cut and f.alive() and f.state in ["guard", "idle", "patrol"] and phase != Phase.ENDED
		gl.visible = false and show_g   # 箭頭本身就夠，不寫「撲」字
		if show_g:
			gl.position = lunge_point(f) + Vector3(0, 0.9, 0)
	for f in enemies:
		var hat = f.data.get("snow_hat")
		if hat and is_instance_valid(hat):
			_wear_snow_head(f, hat as Node3D)
	if _line_turn(0):
		_draw_path()
		_draw_placed_peels()
	if _line_turn(1):
		_draw_routes()
	_late_tags()
	_refresh_plates()
	_direct_bubbles()        # 最後由總管統一收：同一時間最多幾個對話框、疊在一起只留重要的

## 畫質「中」「低」、準備階段：地上的線（黃線、紅線、滑行預告）分兩組輪流，一格只重算一組，沒輪到的那組留著上一格畫好的。
## 每一格全部重算要幾千個頂點，弱的筆電（CPU 6 倍降速）光這些就佔掉三分之一到一半的時間；準備時人都站著不動，晚一格看不出來。
## 開打後、特寫、畫質高以上照舊每格都畫。which：0 黃線、放下的香蕉皮、瞄準的預告；1 敵人的紅線
func _line_turn(which: int) -> bool:
	if phase != Phase.PREPARE or WebPerf.level(get_tree()) < 2:
		return true
	return Engine.get_process_frames() % 2 == which

func _draw_path() -> void:
	var im := _path_line.mesh as ImmediateMesh
	im.clear_surfaces()
	if phase == Phase.ENDED:
		return
	var pts: Array = [bird.pos]
	for i in range(path_i, path.size()):
		pts.append(ground(path[i]))
	pts.append(world.cage)
	_vb.clear()
	var k := _px(bird.pos) * 1.35
	var w := maxf(0.07, 1.7 * k)
	if phase == Phase.PREPARE and _aiming_feed() and path.size() != (world.bird_path as Array).size():
		# 瞄準飼料：原本的黃線留一條淡影
		var old: Array = [bird.pos]
		for p in world.bird_path:
			old.append(ground(p))
		old.append(world.cage)
		_dashes(im, old, Color(1.0, 0.93, 0.7, 0.4), w * 0.8, 0.08)
	# 家豪的路線：飽和黃＋深色細框，但比紅線細（畫面上最搶眼的要是紅色的敵人路線）
	_dashes(im, pts, Color("5a3a10"), w + 0.9 * k, 0.085, 0.9 * k)
	_dashes(im, pts, Color("ffc93c"), w, 0.1)
	_flush(im)

## 工人的路線（紅色虛線、終點紅叉）、守衛的撲擊圈和撲過去的箭頭
func _draw_routes() -> void:
	var im := _route_line.mesh as ImmediateMesh
	im.clear_surfaces()
	if phase == Phase.ENDED:
		return
	_vb.clear()
	_ghost_used.clear()
	var flow := _clock * 1.3          # 虛線往工人要去的方向流動（只是畫面效果）
	for f in enemies:
		if not f.alive() or f.state in ["kslide", "stunned", "slip", "crack"]:
			continue
		var waiting: bool = f.data.get("guard", false) and f.state in ["guard", "idle", "patrol"]
		if waiting:
			# 守衛的撲擊圈：淡淡的紅色圓盤＋虛線邊
			var ring: Array = []
			for k in 49:
				var a := k * TAU / 48.0
				ring.append(ground(f.pos + Vector3(cos(a), 0, sin(a)) * LUNGE_R))
			var c0 := ground(f.pos) + Vector3(0, 0.07, 0)
			for k in 48:
				for v in [c0, (ring[k] as Vector3) + Vector3(0, 0.07, 0), (ring[k + 1] as Vector3) + Vector3(0, 0.07, 0)]:
					_v(Color(ROUTE_RED, 0.2), v)
			var kg := _px(f.pos) * 1.35
			_flow(ring, Color(1, 1, 1, 1), maxf(0.085, 2.6 * kg), 0.09, 0.5, 0.4, _clock * 0.35)
			_flow(ring, ROUTE_RED, maxf(0.05, 1.5 * kg), 0.11, 0.5, 0.4, _clock * 0.35)
		var er := effective_route(f) if f.state != "chase" else {"main": _chase_line(f), "ghost": [], "ended": false}
		var route: Array = er.main
		var ghost: Array = er.ghost
		if ghost.size() >= 2:
			# 撞停爬起來之後改追的新路線（粉紅）
			_route(ghost, Color("ff4fb0"), flow, true)
		if route.size() < 2:
			continue
		if waiting:
			# 守衛：實心的紅色粗箭頭（家豪走進圈裡，他就沿這個方向撲過去）
			var a0: Vector3 = route[0]
			var a1: Vector3 = route[1]
			var dirv := (a1 - a0)
			dirv.y = 0
			if dirv.length() > 0.3:
				dirv = dirv.normalized()
				_solid(im, a0 + dirv * 0.9, a1 - dirv * 0.3, Color(1, 1, 1, 0.95), 0.2, 0.09)
				_solid(im, a0 + dirv * 0.95, a1 - dirv * 0.3, ROUTE_RED, 0.14, 0.11)
				_arrow_head(a1 - dirv * 0.35, dirv, ROUTE_RED, 1.25)
			continue
		_route(route, ROUTE_RED, flow, not (er.ended or not ghost.is_empty()))
		if phase == Phase.PREPARE and _has_feed_item() and not er.ended and ghost.is_empty() and f.state != "chase" and not f.data.has("thin_stop"):
			# 有飼料的關卡：紅線跑完之後他會去哪裡攔家豪（細虛線）；攔不到就只有箭頭
			var total := 0.0
			for i in range(1, route.size()):
				total += flat_dist(route[i - 1], route[i])
			var ip = _intercept_from(route.back(), total / RUSH_SPEED)
			if ip != null and flat_dist(ip, route.back()) > 0.6:
				var kq := _px(route.back()) * 1.35
				_flow([route.back(), ip], Color(1, 1, 1, 0.9), maxf(0.06, 1.9 * kq), 0.09, 0.3, 0.3, flow)
				_flow([route.back(), ip], ROUTE_RED, maxf(0.035, 1.1 * kq), 0.1, 0.3, 0.3, flow)
	if not _reroute_used and _reroute_label:
		_reroute_label.visible = false
	_reroute_used = false
	_mark_thin_stops()
	_draw_demo(im)
	_draw_time_dots()
	_cross_lead = []
	_draw_timing_ghosts(im)
	if _cross_lead.size() == 2:
		_solid(im, _cross_lead[0], _cross_lead[1], Color(1.0, 0.95, 0.6, 0.9), 0.04)
	_flush(im)
	for f in _ghosts:
		if not _ghost_used.has(f):
			(_ghosts[f].node as Node3D).visible = false

func _cross(b: Vector3, c: Color) -> void:
	for v in [b + Vector3(-0.4, 0.12, -0.4), b + Vector3(-0.28, 0.12, -0.52), b + Vector3(0.52, 0.12, 0.28),
			b + Vector3(-0.4, 0.12, -0.4), b + Vector3(0.52, 0.12, 0.28), b + Vector3(0.4, 0.12, 0.4),
			b + Vector3(0.4, 0.12, -0.4), b + Vector3(0.52, 0.12, -0.28), b + Vector3(-0.28, 0.12, 0.52),
			b + Vector3(0.4, 0.12, -0.4), b + Vector3(-0.28, 0.12, 0.52), b + Vector3(-0.4, 0.12, 0.4)]:
		_v(c, v)

const ROUTE_RED := Color("dc1f2c")       # 比 #E5484D 深一點：經過畫面色調之後看起來才是飽和的紅
const ROUTE_W := 0.19             # 紅線的半寬（比家豪的黃線粗一倍）

## 一條敵人路線：白邊＋飽和紅的粗虛線，往前流動；head＝終點畫箭頭
func _route(pts: Array, col: Color, flow: float, head: bool) -> void:
	var k := _px(pts[pts.size() / 2]) * 1.35       # 地上的線是斜著看的：多給一點
	var w := maxf(ROUTE_W, 4.8 * k)                # 紅色本體：橫著走的線被鏡頭壓扁之後，螢幕上還有 7 px 以上
	var dash := maxf(0.7, w * 4.0)
	var gap := maxf(0.4, w * 2.2)
	var cut := (w * 3.2) if head else 0.0           # 箭頭佔掉的長度
	_flow(pts, Color("5a1218"), w + 2.6 * k, 0.08, dash, gap, flow, 2.6 * k, cut)      # 最外面一圈深色（雪地上白邊看不到，靠這圈）
	_flow(pts, Color(1, 1, 1, 1), w + 1.6 * k, 0.095, dash, gap, flow, 1.6 * k, cut)
	_flow(pts, col, w, 0.11, dash, gap, flow, 0.0, cut)
	if head and pts.size() >= 2:
		var b: Vector3 = pts.back()
		var d: Vector3 = b - (pts[pts.size() - 2] as Vector3)
		d.y = 0.0
		if d.length() > 0.05:
			_arrow_head(b, d.normalized(), col, maxf(1.0, w / ROUTE_W))

## 這個位置上，螢幕的 1 個像素大約是幾公尺（線的粗細、圓盤的大小用螢幕像素算）
func _px(p: Vector3) -> float:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return 0.02
	var h := maxf(get_viewport().get_visible_rect().size.y, 1.0)
	return 2.0 * cam.global_position.distance_to(p) * tan(deg_to_rad(cam.fov) * 0.5) / h

## 貼在地上的實心圓（守衛的範圍、香蕉皮底下的圓盤）
func _disc(c: Vector3, r: float, col: Color, y: float) -> void:
	var o := c + Vector3(0, y, 0)
	for i in 28:
		var a0 := i * TAU / 28.0
		var a1 := (i + 1) * TAU / 28.0
		for v in [o, o + Vector3(cos(a0), 0, sin(a0)) * r, o + Vector3(cos(a1), 0, sin(a1)) * r]:
			_v(col, v)

## 箭頭：白邊的三角形，尖端在 tip
func _arrow_head(tip: Vector3, dir: Vector3, col: Color, k: float) -> void:
	var side := dir.cross(Vector3.UP)
	var g := ground(tip)
	var base := g - dir * 0.62 * k
	for pass_i in 2:
		var grow := 0.09 if pass_i == 0 else 0.0
		var y := 0.1 if pass_i == 0 else 0.12
		var c := Color(1, 1, 1, 0.95) if pass_i == 0 else col
		var t0 := g + dir * grow * 1.6 + Vector3(0, y, 0)
		var b0 := base - dir * grow + Vector3(0, y, 0)
		for v in [t0, b0 + side * (0.42 * k + grow), b0 - side * (0.42 * k + grow)]:
			_v(c, v)

## 流動的虛線：沿著折線每 dash 公尺一段、空 gap 公尺，整條往前移 phase 公尺。
## y＝離地高度，pad＝每段前後多畫一點（白邊用），trim＝終點前留白（給箭頭）
func _flow(pts: Array, c: Color, w: float, y: float, dash: float, gap: float, phase_m: float, pad := 0.0, trim := 0.0) -> void:
	var total := 0.0
	for i in range(1, pts.size()):
		total += flat_dist(pts[i - 1], pts[i])
	total -= trim
	if total <= 0.05:
		return
	var period := dash + gap
	var s0 := fposmod(phase_m, period) - period
	var acc := 0.0
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var seg := flat_dist(a, b)
		if seg < 0.01:
			continue
		var dir := (b - a)
		dir.y = 0
		dir = dir.normalized()
		var side := dir.cross(Vector3.UP) * w
		# 這一段線上有哪些虛線格
		var k0 := int(floor((acc - s0) / period)) - 1
		var d0 := s0 + k0 * period
		while d0 < acc + seg:
			var lo := maxf(maxf(d0 - pad, acc), 0.0)
			var hi := minf(minf(d0 + dash + pad, acc + seg), total)
			if hi - lo > 0.02:
				var p0 := ground(a.lerp(b, (lo - acc) / seg)) + Vector3(0, y, 0)
				var p1 := ground(a.lerp(b, (hi - acc) / seg)) + Vector3(0, y, 0)
				for v in [p0 - side, p0 + side, p1 + side, p0 - side, p1 + side, p1 - side]:
					_v(c, v)
			d0 += period
		acc += seg

func _dashes(im: ImmediateMesh, pts: Array, c: Color, w: float, y := 0.1, pad := 0.0) -> void:
	var dash := 0
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var side := (b - a)
		side.y = 0
		if side.length() < 0.01:
			continue
		var fwd := side.normalized()
		side = fwd.cross(Vector3.UP) * w
		var n := maxi(int(flat_dist(a, b) / 0.35), 1)
		for k in n:
			dash += 1
			if dash % 2 == 0:
				continue
			var p0 := ground(a.lerp(b, float(k) / n)) + Vector3(0, y, 0) - fwd * pad
			var p1 := ground(a.lerp(b, float(k + 1) / n)) + Vector3(0, y, 0) + fwd * pad
			for v in [p0 - side, p0 + side, p1 + side, p0 - side, p1 + side, p1 - side]:
				_v(c, v)

## 頭上只放一個小圖示，不放長字
func _update_intents() -> void:
	# 名牌：準備階段才有、開打後收掉。不是每個人都掛（見下面「名牌：平常收著」）：
	# 清單、提示提到的人常駐，其他人準心指到才出現。
	_update_hover()
	var cut := _cut_cam != null and _cut_cam.current
	var show_names: bool = (show_timing or show_names_always) and phase == Phase.PREPARE and not cut
	for f in enemies:
		var l: Label3D = _intents[f]
		l.visible = show_names and f.alive() and tag_shown(f.name) and _clock - float(f.data.get("peek_t", -9.0)) >= 1.4      # 冒「？」的時候名牌先收起來
		if l.visible:
			l.text = f.name
			l.position = top_pos(f) + Vector3(0, 0.75, 0)

const TURN_R := 0.25           # 工人離轉折點這麼近就轉向下一點（見 "rush"），所以會切過轉角

## p 離工人「實際走的路」多遠：跟紅線一樣，只是每個轉角提早 TURN_R 就轉彎
func _walk_dist(pts: Array, p: Vector3) -> float:
	var best := INF
	var prev: Vector3 = pts[0]
	for i in range(1, pts.size()):
		var to: Vector3 = pts[i]
		var d := flat_dist(prev, to)
		if i < pts.size() - 1:
			to = prev.lerp(to, maxf(d - TURN_R, 0.0) / maxf(d, 0.001))
		var ab := Vector2(to.x - prev.x, to.z - prev.z)
		var t := clampf(Vector2(p.x - prev.x, p.z - prev.z).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
		best = minf(best, flat_dist(prev.lerp(to, t), p))
		prev = to
	return best

## 一片香蕉皮放在 p，誰會踩到、會滑去哪（只預告到第一次撞到東西）。
## 每一筆的 works＝真的踩得到、而且會滑出去；準心只有 works 才給綠圈
func peel_outcome(p: Vector3, skip = null) -> Array:
	var out: Array = []
	for f in enemies:
		if not f.alive() or f.state in ["kslide", "slip", "stunned"]:
			continue
		if f.get_meta("boss", false):
			continue                     # 丹穴山海的大老闆穿金釘鞋，踩到也不會滑
		var er := effective_route(f, skip) if f.state != "chase" else {"main": _chase_line(f), "ghost": []}
		# 檢查的線段：還會走的紅線＋撞停之後的新紅線（不檢查他滑過去的那一段）
		var segs: Array = []
		var m: Array = er.main
		for i in range(1, m.size()):
			segs.append([m[i - 1], m[i], false])
		var gh: Array = er.ghost
		for i in range(1, gh.size()):
			segs.append([gh[i - 1], gh[i], true])
		for sg in segs:
			var a: Vector3 = sg[0]
			var b: Vector3 = sg[1]
			var on_ghost: bool = sg[2]
			var ab := Vector2(b.x - a.x, b.z - a.z)
			var l := ab.length()
			if l < 0.01:
				continue
			var t := clampf(Vector2(p.x - a.x, p.z - a.z).dot(ab) / (l * l), 0.0, 1.0)
			var q := a.lerp(b, t)
			if flat_dist(q, p) > ON_ROUTE:
				continue
			var dir := Vector3(ab.x, 0, ab.y) / l
			if not world.on_ice(p.x, p.z):
				out.append({"pts": [], "end": p, "text": "雪地", "color": Color(0.9, 0.9, 0.9), "works": false})
			else:
				var start_p: Vector3 = ground(q - dir * minf(PEEL_STEP, flat_dist(a, q)))
				if on_ghost:
					# 新紅線上：他走到這裡時家豪在哪？已經被抓到就來不及了
					var t_at: float = float(er.get("t0", 0.0)) + flat_dist(a, start_p) / RUSH_SPEED
					var bp: Vector3 = _bird_route_at(t_at)[0]
					if flat_dist(bp, start_p) < CATCH + 0.25:
						out.append({"pts": [], "end": p, "text": "太晚", "color": Color(1.0, 0.4, 0.3), "works": false})
						break
				var knock: int = er.get("knock", -1) if on_ghost else -1
				var keep_r := 0.0
				if knock >= 0:
					keep_r = world.obstacles[knock][1]
					world.obstacles[knock][1] = -1.0
				# 只畫場地的預告（preview_full＝false）：已經放下的香蕉皮會撞倒的雪人，不再當成擋路
				var down: Array = [] if preview_full else _knocked_by_placed(p if skip == null else skip)
				var keep_down: Array = []
				for k in down:
					keep_down.append(world.obstacles[k][1])
					world.obstacles[k][1] = -1.0
				var pr: Array = predict_slide(f, dir, start_p) if preview_full else [_terrain_slide(f, dir, start_p)]
				for k in down.size():
					world.obstacles[down[k]][1] = keep_down[k]
				if knock >= 0:
					world.obstacles[knock][1] = keep_r
				if not pr.is_empty():
					var r: Dictionary = pr[0]
					var tx := String(r.text)
					if tx.begins_with("薄冰"):
						r.text = "薄冰"
						r.color = Color(0.4, 0.8, 1.0)
					elif tx.begins_with("✕"):
						r.text = "冰洞"
						r.color = Color(0.4, 0.8, 1.0)
					elif tx.begins_with("撞到雪") or tx.begins_with("撞牆"):
						r.text = "咚"
						r.color = Color(0.9, 0.9, 0.9)
					elif tx.begins_with("撞到"):
						r.text = tx.trim_prefix("撞到")      # 撞到誰就寫誰的名字
						r.color = Color(1.0, 0.85, 0.2)
					else:
						r.text = "停"
						r.color = Color(0.9, 0.9, 0.9)
					# 踩到的那一刻腳還在雪地上：只會跌一下，不會滑
					r["works"] = world.on_ice(start_p.x, start_p.z) and _walk_dist(gh if on_ghost else m, p) <= ON_ROUTE
					out.append(r)
			break
	return out

## 預告只在「準備階段、手上拿香蕉皮、準心在紅線上」才出現；開打後不畫
func _update_slide_preview() -> void:
	if not _line_turn(0):
		return
	var im := _lines.mesh as ImmediateMesh
	im.clear_surfaces()
	var results: Array = []
	var aiming: bool = phase == Phase.PREPARE and aim_point != null and aim_error == "" \
		and not items.is_empty() and items[selected].id == "banana" and charges[selected] != 0
	if aiming:
		results = _tier(peel_outcome(aim_point))
	_aim_on_route = results.any(func(r): return r.get("works", true))   # 丟了也沒用的地方不給綠圈
	_aim_results = results
	_aim_ends.clear()
	_draw_slides(im, results, Color(1, 1, 1, 1), 0.1, Color(0.2, 0.14, 0.1, 0.95), true)
	for r in results:
		_aim_ends.append(r.end)
	_place_end_tags(results)

var _aim_results: Array = []

## 預告終點的小對話框：放在目標旁邊空的地方（不蓋住它指的人、籠子上的字、別的框）
func _place_end_tags(results: Array) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var taken: Array = []          # 已經被佔掉的螢幕範圍
	if cam:
		for e in enemies:
			if e.alive() and not cam.is_position_behind(e.pos):
				var c := cam.unproject_position(e.pos + Vector3(0, 1.5, 0))
				var half := 1.7 / maxf(_px(e.pos), 0.001)
				taken.append(Rect2(c - Vector2(half * 0.55, half), Vector2(half * 1.1, half * 2.0)))
		var cl = world.get("_cage_label")
		if cl and (cl as Node3D).visible and not cam.is_position_behind((cl as Node3D).global_position):
			taken.append(Rect2(cam.unproject_position((cl as Node3D).global_position) - Vector2(70, 34), Vector2(140, 68)))
	for i in _ends.size():
		var lb: Label3D = _ends[i]
		if i >= results.size():
			lb.visible = false
			continue
		lb.visible = true
		lb.text = results[i].text
		var end: Vector3 = results[i].end
		if cam == null or cam.is_position_behind(end):
			lb.position = end + Vector3(0, 1.7, 0)
			continue
		var who: bool = enemies.any(func(e): return e.name == String(results[i].text))
		var base := cam.unproject_position(end + Vector3(0, 1.5 if who else 0.0, 0))
		var up := (1.9 / maxf(_px(end), 0.001)) if who else 46.0
		var best := base + Vector2(0, -up - 34.0)
		for off in [Vector2(0, -up - 34.0), Vector2(up * 0.75 + 62.0, -20.0), Vector2(-up * 0.75 - 62.0, -20.0), Vector2(0, up + 44.0)]:
			var rc := Rect2(base + off - Vector2(48, 26), Vector2(96, 52))
			var hit := false
			for t in taken:
				if (t as Rect2).intersects(rc):
					hit = true
			if not hit:
				best = base + off
				break
		taken.append(Rect2(best - Vector2(48, 26), Vector2(96, 52)))
		lb.position = cam.project_position(best, (end - cam.global_position).dot(-cam.global_basis.z))

## 已經放下的香蕉皮：淡淡畫出它真正的結果（準備階段）
func _draw_placed_peels() -> void:
	var im := _peel_line.mesh as ImmediateMesh
	im.clear_surfaces()
	var bi := skill_index("banana")
	if bi < 0 or phase == Phase.ENDED:
		return
	# 放下去的香蕉皮：底下墊一個黃色圓盤＋深咖啡框（螢幕上至少 38 px），壓在紅線上也看得到
	_vb.clear()
	for pl in items[bi].peels:
		var c: Vector3 = ground(pl.pos)
		var k := _px(c)
		var r := maxf(0.85, 27.0 * k)
		_disc(c, r + maxf(0.08, 2.6 * k), Color("4a2a16"), 0.125)
		_disc(c, r, Color("ffd23f"), 0.14)
	_flush(im)
	if phase != Phase.PREPARE:
		return
	var results: Array = []
	for pl in items[bi].peels:
		results.append_array(_tier(peel_outcome(pl.pos, pl.pos)))
	_draw_slides(im, results, Color(1.0, 1.0, 1.0, 0.45), 0.07)

func _draw_slides(im: ImmediateMesh, results: Array, col: Color, w: float, edge := Color(0, 0, 0, 0), arrow := false) -> void:
	var drew := false
	var top_on: bool = _top_cam != null and _top_cam.current
	# 先畫深色的邊（寬一點），再畫上面的顏色：同一批三角形，後畫的蓋在上面
	var passes: Array = [[edge, w + 0.06], [col, w]] if edge.a > 0.0 else [[col, w]]
	for ps in passes:
		var c: Color = ps[0]
		var hw: float = ps[1]
		for r in results:
			var pts: Array = r.pts
			if pts.size() < 2:
				continue
			if not drew:
				_vb.clear()
				drew = true
			var last_dir := Vector3.ZERO
			for i in range(1, pts.size()):
				var a: Vector3 = pts[i - 1] + Vector3(0, 0.12, 0)
				var b: Vector3 = pts[i] + Vector3(0, 0.12, 0)
				var side := (b - a)
				side.y = 0
				if side.length() < 0.001:
					continue
				last_dir = side.normalized()
				side = last_dir.cross(Vector3.UP) * hw
				for v in [a - side, a + side, b + side, a - side, b + side, b - side]:
					_v(c, v)
			if arrow and last_dir != Vector3.ZERO:
				# 終點的箭頭
				var e: Vector3 = (pts.back() as Vector3) + Vector3(0, 0.12, 0)
				var sd0 := last_dir.cross(Vector3.UP)
				var grow := hw - w
				for v in [e + last_dir * (w * 5.5 + grow * 1.6), e - last_dir * grow + sd0 * (w * 3.0 + grow), e - last_dir * grow - sd0 * (w * 3.0 + grow)]:
					_v(c, v)
			if r.get("ticks", false) and _aid("tab") and top_on:      # 每半秒一道橫線：只有看時機的關卡、俯視時才畫
				var d := 0.0
				var next := SLIDE_SPEED * 0.5
				for i in range(1, pts.size()):
					var a2: Vector3 = pts[i - 1]
					var b2: Vector3 = pts[i]
					var seg := flat_dist(a2, b2)
					while seg > 0.001 and d + seg >= next:
						var q: Vector3 = a2.lerp(b2, (next - d) / seg) + Vector3(0, 0.13, 0)
						var dv := (b2 - a2)
						dv.y = 0
						var sd := dv.normalized().cross(Vector3.UP) * (w * 3.4 + (hw - w))
						var fw2 := dv.normalized() * (0.07 + (hw - w))
						for v in [q - sd - fw2, q + sd - fw2, q + sd + fw2, q - sd - fw2, q + sd + fw2, q - sd + fw2]:
							_v(c, v)
						next += SLIDE_SPEED * 0.5
					d += seg
	if drew:
		_flush(im)

# ---------------------------------------------------------------- 第五輪：演出細節

## 鏡頭的「右手邊」（平放在地上），用來把兩顆頭左右排開
func _cam_side() -> Vector3:
	if camera == null:
		return Vector3.RIGHT
	var x := camera.global_basis.x
	x.y = 0.0
	return x.normalized() if x.length() > 0.01 else Vector3.RIGHT

## 被拎著：在工人胸前、臉朝跟工人同一邊（也就是朝鏡頭），一直亂扭
func _hold_bird(b: Fighter) -> void:
	if _catcher == null:
		return
	var fw := Vector3(sin(_catcher.yaw), 0, cos(_catcher.yaw))
	var hand = hand_pos(_catcher)
	# 戰局裡的位置：手的正下方、腳離地 0.6（跟原本一樣超過半公尺：被拎著不會被算成「走到籠子」）。
	# 畫面上實際掛在手上的樣子在 _bird_visuals() 擺。
	b.pos = ground((hand as Vector3) if hand != null else _catcher.pos + fw * 0.6)
	b.air = minf(b.air + 0.12, 0.6)
	b.yaw = _catcher.yaw

## 被拎著的家豪：身體左右扭、翅膀狂拍
func _bird_pose() -> void:
	var b := bird
	if phase == Phase.ENDED and outcome == "win" and b.body != null and _recap_t <= 0.0 and _ended_t > 2.7 and _ended_t < 4.2:
		# 收尾：家豪嘆一口氣、聳聳肩（身體先縮再挺，翅膀往上一抬）
		var k := clampf((_ended_t - 2.7) / 1.5, 0.0, 1.0)
		var shrug := sin(k * PI)
		b.body.rotation = Vector3(-0.15 * shrug, 0, 0)
		b.body.scale = Vector3(1.0 + 0.08 * shrug, 1.0 - 0.12 * shrug, 1.0 + 0.08 * shrug)
		b.body.set_meta("posed", false)
		for w in b.wings:
			var sx := -1.0 if w.name == "WingL" else 1.0
			w.rotation = Vector3(0, 0, sx * (0.2 + 1.1 * shrug))
		return
	if b.body != null and (b.state == "lifted" or b.data.get("held", false)):
		# 每 0.3 秒左右用力扭一下（掙扎）
		var jerk := 1.0 if fmod(_clock, 0.3) < 0.12 else 0.35
		b.body.rotation = Vector3(0.08 + 0.14 * jerk * sin(_clock * 17.0), 0, sin(_clock * 23.0) * 0.2 * jerk)
		b.body.scale = Vector3.ONE
		b.body.set_meta("posed", false)
		for w in b.wings:
			var sx := -1.0 if w.name == "WingL" else 1.0
			w.rotation = Vector3(0, 0, sx * (0.4 + 0.9 * absf(sin(_clock * 30.0))))
		return
	super()

## 對白泡泡：固定在頭上（不會往上飄），白字粗黑邊
func bubble(text: String, who: Fighter, dy: float, ms: int, off := Vector3.ZERO) -> void:
	if silent:
		return
	pop_label(text, who.pos + Vector3(0, dy, 0), Color(1, 1, 1), ms, who)
	if _labels.is_empty():
		return
	var e: Dictionary = _labels.back()
	e.fixed = true
	e.sfx = false
	e.tilt = 0.0
	e.off = off
	e.dy = dy
	var l: Label3D = e.node
	if e.has("burst") and is_instance_valid(e.burst):
		(e.burst as Node).queue_free()
	e.erase("burst")
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.fixed_size = true
	l.pixel_size = 0.00055
	l.global_basis = Basis.IDENTITY
	l.font_size = 56
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_plate(l, "bubble")

## 同一個人頭上同一個字 0.5 秒內只跳一次（不會「咚！咚！」疊在一起）
func pop_label(text: String, pos: Vector3, _color: Color, ms: int, follow: Fighter = null) -> void:
	var key := "%s|%s" % [text, str(follow.get_instance_id()) if follow else "-"]
	if _pop_seen.has(key) and _clock - float(_pop_seen[key]) < 0.5:
		return
	_pop_seen[key] = _clock
	# 同一時間畫面上只留一個狀聲字（新的蓋掉舊的）；對白泡泡不算
	for i in range(_labels.size() - 1, -1, -1):
		var e: Dictionary = _labels[i]
		if not e.get("fixed", false) and not _pop_keep:
			if is_instance_valid(e.node):
				e.node.queue_free()
			_labels.remove_at(i)
	super(text, pos, Color(1, 1, 1), ms, follow)
	if _labels.is_empty():
		return
	# 只有一種樣式：米色字＋深咖啡粗框（水聲淡藍），後面墊一塊淺色的爆炸框，微微歪一邊
	var e2: Dictionary = _labels.back()
	var pl := e2.node as Label3D
	if UISkin.font():
		pl.font = UISkin.font()
	pl.font_size = 96
	pl.outline_size = 26
	pl.outline_modulate = UISkin.INK
	pl.modulate = Color("d6f1ff") if text in ["撲通！", "喀喀喀…"] else Color("fff1cf")
	pl.billboard = BaseMaterial3D.BILLBOARD_DISABLED     # 自己對著鏡頭轉（才歪得了）
	pl.fixed_size = false
	pl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	pl.render_priority = 3
	pl.outline_render_priority = 2
	var sp := Sprite3D.new()
	sp.texture = _burst_tex()
	sp.no_depth_test = true
	sp.shaded = false
	sp.render_priority = 1
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	pl.add_child(sp)
	_pop_n += 1
	e2.tilt = 0.1 if _pop_n % 2 == 0 else -0.08
	e2.sfx = true
	e2.burst = sp
	e2.anchor = pos
	_layout_sfx(e2)

static var _burst: ImageTexture

## 狀聲字後面的爆炸框（漫畫的鋸齒框）：程式畫一次，之後重複用
static func _burst_tex() -> Texture2D:
	if _burst == null:
		var w := 384
		var h := 192
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color(1, 1, 1, 0))
		var fill := Color("fff8e4")
		var edge := Color("3b2a20")
		for y in h:
			for x in w:
				var nx := (x + 0.5 - w * 0.5) / (w * 0.5)
				var ny := (y + 0.5 - h * 0.5) / (h * 0.5)
				var r := sqrt(nx * nx + ny * ny)
				var k := fposmod(atan2(ny, nx * 1.25) / TAU * 16.0, 1.0)
				var lim := 0.7 + 0.27 * absf(k * 2.0 - 1.0)
				if r > lim:
					continue
				var c := edge if r > lim - 0.055 else fill
				img.set_pixel(x, y, Color(c.r, c.g, c.b, 0.96))
		_burst = ImageTexture.create_from_image(img)
	return _burst

## 角色身上幾個看得到的點（頭頂、帽頂、手、腳）：找螢幕上最高的那一點當錨點
func _body_points(f: Fighter) -> Array:
	var rig = _rigs.get(f)
	if rig == null:
		return [f.pos + Vector3(0, 2.0 + f.air, 0)]
	var top := 0.52
	if f.data.get("snow_hat") != null:
		top = 0.72
	var pts: Array = [mini_point(rig, "head", Vector3(0, top, 0)), mini_point(rig, "head", Vector3(0, 0.33, 0)),
		mini_point(rig, "arm-left", Vector3(0.3, 0, 0)), mini_point(rig, "arm-right", Vector3(-0.3, 0, 0))]
	if not f.data.get("sunk", false):
		pts.append(mini_point(rig, "leg-left", Vector3(0, -0.18, 0)))
		pts.append(mini_point(rig, "leg-right", Vector3(0, -0.18, 0)))
	return pts

## 狀聲字的位置和大小：錨點＝發聲的人在螢幕上的頂端往上 20 px；特寫時字高約 84 px、平常約 54 px；剛出現時從 1.3 倍彈回來
func _layout_sfx(e: Dictionary) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or not is_instance_valid(e.node):
		return
	var l := e.node as Label3D
	var size := get_viewport().get_visible_rect().size
	var fwd := -cam.global_basis.z
	var anchor := Vector2(size.x * 0.5, size.y * 0.4)
	var depth := 8.0
	var f: Fighter = e.follow
	if f != null:
		var best := INF
		for p in _body_points(f):
			if cam.is_position_behind(p):
				continue
			var s := cam.unproject_position(p)
			if s.y < best:
				best = s.y
				anchor = Vector2(s.x, s.y - 20.0)
		depth = maxf((f.pos + Vector3(0, 1.5, 0) - cam.global_position).dot(fwd), 1.0)
	else:
		var wp: Vector3 = e.anchor
		if not cam.is_position_behind(wp):
			anchor = cam.unproject_position(wp)
		depth = maxf((wp - cam.global_position).dot(fwd), 1.0)
	var cutv := _cut_cam != null and _cut_cam.current
	var pop := 1.0 + 0.3 * clampf(1.0 - (_clock - float(e.start)) / 0.12, 0.0, 1.0)
	var h_px := (84.0 if cutv else 54.0) * pop
	var px_world := 2.0 * depth * tan(deg_to_rad(cam.fov) * 0.5) / maxf(size.y, 1.0)
	l.pixel_size = h_px * px_world / float(l.font_size)
	var w_px := h_px * float(l.text.length())
	if l.font:
		w_px = l.font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size).x / float(l.font_size) * h_px
	# 碰到螢幕邊：往內推（還是貼著角色）
	anchor.x = clampf(anchor.x, w_px * 0.62 + 24.0, size.x - w_px * 0.62 - 24.0)
	anchor.y = clampf(anchor.y, h_px * 1.5 + 16.0, size.y - 60.0)
	l.global_position = cam.project_position(anchor, depth)
	l.global_basis = cam.global_basis * Basis(Vector3.BACK, float(e.tilt))
	var sp: Sprite3D = e.burst
	if sp and is_instance_valid(sp):
		sp.pixel_size = px_world
		sp.position = Vector3(0, h_px * 0.56 * px_world, 0)
		sp.scale = Vector3((w_px * 1.22 + h_px * 1.0) / 384.0, h_px * 1.95 / 192.0, 1.0)

func _update_labels(now: int) -> void:
	super(now)
	for e in _labels:
		if not is_instance_valid(e.node):
			continue
		var l := e.node as Label3D
		if e.get("sfx", false):
			_layout_sfx(e)
			continue
		if e.get("fixed", false) and e.follow:
			var f: Fighter = e.follow
			if f == bird and _bird_head != null:
				l.global_position = _bird_head.global_position + Vector3(0, 0.62, 0)      # 泡泡貼著家豪的頭（被拎著也跟著）
			else:
				l.global_position = f.pos + Vector3(0, float(e.dy) + f.air, 0) + (e.get("off", Vector3.ZERO) as Vector3)
		_face_label(e)
	_separate_bubbles()

## 對白泡泡在畫面上疊在一起（兩個人站得近、鏡頭剛好從側面拍）：後面那個往上挪，最多挪 4 格。
## 評審第 4 輪：攤位示範結尾「唉……可以回家了嗎」和「謝謝家豪！」字壓字（示範一直重播，很多人會看到）
func _separate_bubbles() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	var vs := get_viewport().get_visible_rect().size
	var fwd := -cam.global_basis.z
	var placed: Array = []
	# 企鵝的「謝謝家豪！」是場地那邊畫的（rescue_world.gd 的 _cage_label），不在 _labels 裡：先把它的位置佔住
	var cl = world.get("_cage_label") if world else null
	if cl is Label3D and (cl as Label3D).visible and (cl as Label3D).text != "" and not cam.is_position_behind((cl as Label3D).global_position):
		var cw := vs.x * 0.028 * float((cl as Label3D).text.length()) + 40.0
		var ch := vs.y * 0.075
		placed.append(Rect2(cam.unproject_position((cl as Label3D).global_position) - Vector2(cw, ch) * 0.5, Vector2(cw, ch)))
	for e in _labels:
		if not e.get("fixed", false) or not is_instance_valid(e.node):
			continue
		var l := e.node as Label3D
		if not l.visible or cam.is_position_behind(l.global_position):
			continue
		var w := vs.x * 0.028 * float(l.text.length()) + 40.0      # 泡泡大約多寬、多高（fixed_size 的字，畫面上大小固定）
		var h := vs.y * 0.075
		var r := Rect2(cam.unproject_position(l.global_position) - Vector2(w, h) * 0.5, Vector2(w, h))
		var lift := 0
		while lift < 4 and placed.any(func(o): return (o as Rect2).intersects(r)):
			r.position.y -= h + 6.0
			lift += 1
		if lift > 0:
			l.global_position = cam.project_position(r.get_center(), maxf((l.global_position - cam.global_position).dot(fwd), 0.5))
		placed.append(r)

var _pop_n := 0

## 跳字、對白泡泡自己面向鏡頭（跳字再歪一點）
func _face_label(e: Dictionary) -> void:
	if not e.has("tilt") or not is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d()
	if cam:
		(e.node as Node3D).global_basis = cam.global_basis * Basis(Vector3.BACK, float(e.tilt))

## 滑停的時候旁邊有雪堆：倒栽進雪堆，只露出兩條腿在空中亂踢（出局）
func _stop_slide(f: Fighter, msg: String) -> void:
	var ka = f.data.get("knock_at")
	if ka != null:
		f.data.erase("knock_at")
		for ob in world.obstacles:
			if (ob[0] as Vector2).distance_to(ka) < 0.05:
				ob[1] = -1.0      # 倒掉的雪人不再擋路（半徑 0 還是會擋 0.2 公尺，要給負的）
	if f.hp > 0.0:
		for p in world.get("snow_piles"):
			if flat_dist(p, f.pos) < PILE_R:
				f.hp = 0.0
				f.set_state("dead")
				f.data.pile = ground(p)
				f.pos = ground(p)
				log_event("%s倒栽進雪堆，只剩兩條腿在外面" % f.name)
				pop_label("噗！", f.pos + Vector3(0, 3.1, 0), Color(1, 1, 1), 900, f)
				sfx("poof")
				mark("pile")
				_shake_until = Time.get_ticks_msec() + 300
				anim(f, "Run")
				var away: Vector3 = (camera.global_position - f.pos) if camera else Vector3(0, 0, 1)
				away.y = 0.0
				away = away.normalized() if away.length() > 0.1 else Vector3.BACK
				_shot_word = "倒栽進雪堆！"
				_cut_smart(f.pos + Vector3(0, 1.45, 0), away * 3.5 + Vector3(0, 0.4, 0), 1.6)
				return
	super(f, msg)

## 泡在冰洞裡：一直發抖，過一下吐泡泡「噗嚕…」
func _tick_sunk(f: Fighter, dt: float) -> void:
	super(f, dt)
	var rig = _rigs.get(f)
	if rig != null:
		f.air = f.air / SINK_DEPTH * (SINK_SHOW * float(rig.unit))   # 小人比較矮：水面剛好到肩膀
	f.yaw = float(f.data.get("sunk_yaw", f.yaw)) + sin(f.data.sink_t * 45.0) * 0.06
	if f.data.sink_t > 1.0 and not f.data.get("blub", false):
		f.data.blub = true
		for o in enemies:
			if o != f and o.data.get("blub", false) and flat_dist(o.pos, f.pos) < 1.5:
				return   # 同一個洞只冒一次「喀喀喀…」
		pop_label("喀喀喀…", f.pos + Vector3(0, 0.0, 0), Color(0.62, 0.88, 1.0), 2400, f)

func _update_stars(f: Fighter, on: bool) -> void:
	if not _stars.has(f):
		if not on:
			return
		var arr: Array = []
		for k in 3:
			var mi := MeshInstance3D.new()
			mi.mesh = prop_mesh("fx_star")
			mi.material_override = _fx_mat("star")
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			world.add_child(mi)
			arr.append(mi)
		_stars[f] = arr
	for k in 3:
		var l: Node3D = _stars[f][k]
		l.visible = on
		if on:
			var a := _clock * 5.0 + k * TAU / 3.0
			var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
			l.position = top_pos(f) + Vector3(cos(a) * 1.0, (-0.9 if f.data.get("snow_hat") != null else -0.35) + sin(a * 2.0) * 0.08, sin(a) * 1.0)
			var b := cam.global_basis if cam else Basis.IDENTITY
			l.global_basis = (b * Basis(Vector3.BACK, _clock * 3.0 + k)).scaled(Vector3.ONE * 1.35)

## 實心粗線（守衛撲過去的箭頭用）
func _solid(im: ImmediateMesh, a: Vector3, b: Vector3, c: Color, w: float, y := 0.12) -> void:
	var side := (b - a)
	side.y = 0
	if side.length() < 0.01:
		return
	side = side.normalized().cross(Vector3.UP) * w
	var p0 := ground(a) + Vector3(0, y, 0)
	var p1 := ground(b) + Vector3(0, y, 0)
	for v in [p0 - side, p0 + side, p1 + side, p0 - side, p1 + side, p1 - side]:
		_v(c, v)

## 預告分級：preview_full＝false 的關卡只給 1.5 公尺的方向箭頭（瞄準中和已經放下的都一樣）
func _tier(results: Array) -> Array:
	if preview_full:
		return results
	for r in results:
		if r.get("terrain", false):
			r.text = r.terrain_text
			r.color = Color(1.0, 0.92, 0.25)
	return results

# ---------------------------------------------------------------- 第六輪：畫線緩衝、改道預告、時機

func _v(c: Color, v: Vector3) -> void:
	_vb.append(c)
	_vb.append(v)

## 有頂點才開 surface（不然 Godot 會一直噴「No vertices were added」）
func _flush(im: ImmediateMesh) -> void:
	if _vb.is_empty():
		return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, _vb.size(), 2):
		im.surface_set_color(_vb[i])
		im.surface_add_vertex(_vb[i + 1])
	im.surface_end()
	_vb.clear()

## 準備階段：已經放下的香蕉皮會改變工人的路線。
##   {"main": 還會走的紅線, "ghost": 撞停爬起來之後改追的新紅線（可能是空的）, "ended": 他在那片香蕉皮之後就出局了}
## skip：算某一片香蕉皮自己的結果時，不要把它自己算進去
func effective_route(f: Fighter, skip = null) -> Dictionary:
	var route := planned_route(f)
	var out := {"main": route, "ghost": [], "ended": false}
	if phase != Phase.PREPARE or not preview_full or f.data.get("guard", f.get_meta("guard", false)):
		return out
	var bi := skill_index("banana")
	if bi < 0:
		return out
	var walked := 0.0
	for i in range(1, route.size()):
		var a: Vector3 = route[i - 1]
		var b: Vector3 = route[i]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var l := ab.length()
		if l < 0.01:
			continue
		var best_t := 2.0
		var best_q = null
		for pl in items[bi].peels:
			var pp: Vector3 = pl.pos
			if skip != null and flat_dist(pp, skip) < 0.05:
				continue
			var t := clampf(Vector2(pp.x - a.x, pp.z - a.z).dot(ab) / (l * l), 0.0, 1.0)
			var q := a.lerp(b, t)
			if flat_dist(q, pp) <= ON_ROUTE and t < best_t:
				best_t = t
				best_q = q
		if best_q != null and world.on_ice((best_q as Vector3).x, (best_q as Vector3).z):
			var dir := Vector3(ab.x, 0, ab.y) / l
			var pre: Array = route.slice(0, i)
			pre.append(best_q)
			out.main = pre
			# 走到離香蕉皮 PEEL_R 公尺就踩到了：從那裡開始滑
			var step_on: Vector3 = (best_q as Vector3) - dir * minf(PEEL_STEP, flat_dist(a, best_q))
			var pr: Array = predict_slide(f, dir, ground(step_on))
			if pr.is_empty():
				return out
			var r: Dictionary = pr[0]
			var tx := String(r.text)
			if not (tx.begins_with("撞到雪") or tx.begins_with("撞牆") or tx.begins_with("停")):
				out.ended = true    # 掉洞、撞人：之後的事就不預告了
				return out
			var stop: Vector3 = r.end
			for pile in world.get("snow_piles"):
				if flat_dist(pile, stop) < PILE_R:
					out.ended = true
					return out
			var slide_len := 0.0
			var pts: Array = r.pts
			for k in range(1, pts.size()):
				slide_len += flat_dist(pts[k - 1], pts[k])
			var t_stop: float = (walked + flat_dist(a, best_q) - PEEL_STEP) / RUSH_SPEED + slide_len / SLIDE_SPEED + STUN_TIME
			var q2 = _intercept_from(stop, t_stop)
			out.ghost = [stop, q2] if q2 != null else [stop]
			out.t0 = t_stop
			# 撞到的雪人到時候已經倒了：之後的預告不要再把它當牆
			if tx.begins_with("撞到雪") or tx.begins_with("撞牆"):
				for k in world.obstacles.size():
					var ob: Array = world.obstacles[k]
					if (ob[0] as Vector2).distance_to(Vector2(stop.x, stop.z)) < 1.6 and float(ob[1]) > 0.0:
						out.knock = k
						break
			return out
		walked += l
	return out

## 家豪在 t 秒時的位置和接下來的路（照黃線走，準備階段用）
func _bird_route_at(t: float) -> Array:
	var pts: Array = [bird.start_pos]
	for p in path:
		pts.append(ground(p))
	pts.append(world.cage)
	var d := t * BIRD_WALK
	for i in range(1, pts.size()):
		var seg := flat_dist(pts[i - 1], pts[i])
		if d <= seg:
			var out: Array = [(pts[i - 1] as Vector3).lerp(pts[i], d / maxf(seg, 0.001))]
			out.append_array(pts.slice(i))
			return out
		d -= seg
	return [world.cage]

## 從 from 出發、t0 秒後開始追：攔得到家豪的第一個點（攔不到就 null）
func _intercept_from(from: Vector3, t0: float):
	var pts := _bird_route_at(t0)
	var walked := 0.0
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var seg := flat_dist(a, b)
		var n := maxi(int(seg / 0.5), 1)
		for k in range(0, n + 1):
			var q := a.lerp(b, float(k) / n)
			if flat_dist(from, q) / RUSH_SPEED <= (walked + seg * float(k) / n) / BIRD_WALK:
				if chase_avoids_holes and _crosses_hole(from, q):
					continue
				return q
		walked += seg
	return null

## 沿著折線走 d 公尺的位置
func _along(pts: Array, d: float) -> Vector3:
	for i in range(1, pts.size()):
		var seg := flat_dist(pts[i - 1], pts[i])
		if d <= seg:
			return (pts[i - 1] as Vector3).lerp(pts[i], d / maxf(seg, 0.001))
		d -= seg
	return pts.back()

## 第 3 關：紅線上每 1 秒一個點＋秒數
func _draw_time_dots() -> void:
	var used := 0
	if _aid("tab") and phase == Phase.PREPARE:
		var top_on: bool = _top_cam != null and _top_cam.current
		for f in enemies:
			if not f.alive() or f.data.get("guard", false):
				continue
			var route := planned_route(f)
			var total := 0.0
			for i in range(1, route.size()):
				total += flat_dist(route[i - 1], route[i])
			var sec := 1
			while sec * RUSH_SPEED <= total and used < 40:
				var p := _along(route, sec * RUSH_SPEED)
				var w := 0.22
				for v in [p + Vector3(-w, 0.13, -w), p + Vector3(w, 0.13, -w), p + Vector3(w, 0.13, w),
						p + Vector3(-w, 0.13, -w), p + Vector3(w, 0.13, w), p + Vector3(-w, 0.13, w)]:
					_v(Color(1, 1, 1, 0.95), v)
				if used >= _time_labels.size():
					var l := Label3D.new()
					l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
					l.no_depth_test = true
					l.pixel_size = 0.0005
					l.fixed_size = true
					l.font_size = 84
					l.outline_size = 22
					l.outline_modulate = UISkin.INK
					world.add_child(l)
					_time_labels.append(l)
				var tl: Label3D = _time_labels[used]
				tl.text = "%d" % sec
				# 數字放在線的外側（離線 28 px 左右），不會被準星的圈和線蓋住；俯視才顯示
				var dv := _along(route, sec * RUSH_SPEED + 0.3) - _along(route, sec * RUSH_SPEED - 0.3)
				dv.y = 0.0
				var perp := dv.normalized().cross(Vector3.UP) if dv.length() > 0.01 else Vector3(0, 0, 1)
				if perp.z < -0.01 or (absf(perp.z) <= 0.01 and perp.x < 0.0):
					perp = -perp
				tl.position = p + perp * (0.35 + 28.0 * _px(p)) + Vector3(0, 0.3, 0)
				tl.visible = top_on
				used += 1
				sec += 1
	for i in range(used, _time_labels.size()):
		(_time_labels[i] as Label3D).visible = false

## 第 3 關：瞄準某人的紅線時，標出「他踩到的那一刻，其他人在哪」（白圈＋名字）
func _draw_timing_ghosts(_im: ImmediateMesh) -> void:
	_cross_q = null
	if _cross_label:
		_cross_label.visible = false
	if not (_aid("cross") or _aid("ghost")) or phase != Phase.PREPARE:
		return
	var pair := _timing_pair()
	var aiming: bool = _aid("ghost") and aim_point != null and aim_error == "" \
		and not items.is_empty() and items[selected].id == "banana" and charges[selected] != 0
	if aiming and not _demo_playing:
		var p: Vector3 = aim_point
		for f in enemies:
			if f.data.get("guard", false) or _cross_q != null or (pair.size() == 2 and f != pair[0]):
				continue          # 只有瞄「滑的人」的紅線才畫
			var route := planned_route(f)
			var walked := 0.0
			for i in range(1, route.size()):
				var a: Vector3 = route[i - 1]
				var b: Vector3 = route[i]
				var ab := Vector2(b.x - a.x, b.z - a.z)
				var l := ab.length()
				if l < 0.01:
					continue
				var t := clampf(Vector2(p.x - a.x, p.z - a.z).dot(ab) / (l * l), 0.0, 1.0)
				if flat_dist(a.lerp(b, t), p) <= ON_ROUTE:
					# 走到離香蕉皮 PEEL_STEP 就踩到了：用踩到的那一刻算
					var t_hit := maxf(walked + l * t - PEEL_STEP, 0.0) / RUSH_SPEED
					var dir := Vector3(ab.x, 0, ab.y) / l
					# 滑行道：跟身體一樣寬的半透明帶子（他整個人會掃過的地方）
					for r in _aim_results:
						_lane(r.pts)
					for o in enemies:
						if o == f or o.data.get("guard", false) or (pair.size() == 2 and o != pair[1]):
							continue      # 只畫「會穿過這條滑行線的那個人」
						var cr := _crossing(f, o, p, dir, t_hit)
						if cr.is_empty():
							continue
						# 他滑到交叉點的那一瞬間：他自己在交叉點、另一個人走到哪。兩個剪影腳下各一個圓盤（碰到的範圍）。
						# 只畫場地，不替玩家判斷撞不撞得到。
						var ro := planned_route(o)
						var d_o: float = float(cr.arrive) * RUSH_SPEED
						var gp := _along(ro, d_o)
						var gp2 := _along(ro, d_o + 0.5)
						var back := _along(ro, maxf(d_o - 0.5, 0.0))
						_body_disc(gp)
						_body_disc(cr.q)
						_show_ghost(o, gp, _yaw_to(back, gp2) if flat_dist(back, gp2) > 0.05 else o.yaw, "run")
						_show_ghost(f, cr.q, atan2(dir.x, dir.z), "slide")
						_cross_q = cr.q
					break
				walked += l
	# 交叉點的記號（示範播完也留著：「就是這裡」）
	var mark = _cross_q
	if not _aid("cross"):
		return
	if mark == null:
		var rc := _route_cross()
		if not rc.is_empty():
			mark = rc.cross
	if mark != null:
		_cross_mark(mark)

## 滑行道：寬度＝碰撞距離（兩個人中心距離小於這個寬度就會撞到）
func _lane(pts: Array) -> void:
	var hw := HIT_R * 0.5
	for i in range(1, pts.size()):
		var a: Vector3 = (pts[i - 1] as Vector3) + Vector3(0, 0.085, 0)
		var b: Vector3 = (pts[i] as Vector3) + Vector3(0, 0.085, 0)
		var d := b - a
		d.y = 0
		if d.length() < 0.001:
			continue
		var side := d.normalized().cross(Vector3.UP)
		for v in [a - side * hw, a + side * hw, b + side * hw, a - side * hw, b + side * hw, b - side * hw]:
			_v(Color(1, 1, 1, 0.24), v)
		for sgn in [-1.0, 1.0]:
			var e0: Vector3 = a + side * hw * sgn
			var e1: Vector3 = b + side * hw * sgn
			for v in [e0 - side * 0.035, e0 + side * 0.035, e1 + side * 0.035, e0 - side * 0.035, e1 + side * 0.035, e1 - side * 0.035]:
				_v(Color(0.16, 0.2, 0.36, 0.6), v)

## 剪影腳下的圓盤：半徑＝碰撞距離的一半（兩個圓盤疊到＝撞得到）
func _body_disc(c: Vector3) -> void:
	var g := ground(c)
	_disc(g, HIT_R * 0.5 + 0.05, Color(1, 1, 1, 0.9), 0.1)
	_disc(g, HIT_R * 0.5, Color(0.13, 0.16, 0.33, 0.78), 0.105)

## 交叉點：地上一個淡色的圈＋十字
func _cross_mark(c: Vector3) -> void:
	var g := ground(c)
	var pts: Array = []
	for k in 33:
		var a := k * TAU / 32.0
		pts.append(g + Vector3(cos(a), 0, sin(a)) * 0.95)
	_flow(pts, Color(0.12, 0.16, 0.34, 0.8), 0.075, 0.09, 0.34, 0.26, _clock * 0.5)
	_flow(pts, Color(1, 1, 1, 0.95), 0.045, 0.1, 0.34, 0.26, _clock * 0.5)
	for d in [Vector3(1, 0, 0), Vector3(0, 0, 1)]:
		var a0: Vector3 = g - d * 0.22 + Vector3(0, 0.1, 0)
		var a1: Vector3 = g + d * 0.22 + Vector3(0, 0.1, 0)
		var sd: Vector3 = (d as Vector3).cross(Vector3.UP) * 0.04
		for v in [a0 - sd, a0 + sd, a1 + sd, a0 - sd, a1 + sd, a1 - sd]:
			_v(Color(1, 1, 1, 0.95), v)

## 第 3 關的交叉點：第一個人的滑行線（第一段紅線的方向）和第二個人的路線交會的地方
func _route_cross() -> Dictionary:
	if enemies.size() < 2:
		return {}
	var pr := _timing_pair()
	if pr.size() < 2:
		return {}
	var ra := planned_route(pr[0])
	var rb := planned_route(pr[1])
	if ra.size() < 2 or rb.size() < 2:
		return {}
	var dir: Vector3 = (ra[1] as Vector3) - (ra[0] as Vector3)
	dir.y = 0.0
	var la := dir.length()
	if la < 0.01:
		return {}
	dir = dir / la
	var best_d := 1e9
	var cross := Vector3.ZERO
	for i in range(1, rb.size()):
		var p0: Vector3 = rb[i - 1]
		var p1: Vector3 = rb[i]
		for k in 41:
			var q := p0.lerp(p1, k / 40.0)
			var rel := q - (ra[0] as Vector3)
			rel.y = 0.0
			var perp := (rel - dir * rel.dot(dir)).length()
			if perp < best_d:
				best_d = perp
				cross = (ra[0] as Vector3) + dir * rel.dot(dir)
	return {"cross": ground(cross), "dir": dir, "la": la, "ra": ra, "rb": rb}

## 改追的新紅線起點：寫「撞停爬起來，改追這裡」
func _reroute_tag(at: Vector3) -> void:
	if _reroute_label == null:
		_reroute_label = Label3D.new()
		_reroute_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_reroute_label.no_depth_test = true
		_reroute_label.font_size = 56
		_reroute_label.pixel_size = 0.0005
		_reroute_label.fixed_size = true
		_reroute_label.outline_size = 14
		_reroute_label.modulate = Color(1.0, 0.65, 0.75)
		_reroute_label.text = "撞停→爬起來→改走粉紅線"
		world.add_child(_reroute_label)
		_plate(_reroute_label, "yellow")
		bubble_role(_reroute_label, "aid")
	_reroute_used = true
	_reroute_label.position = at + Vector3(0, 1.4, 0)
	_reroute_label.visible = phase == Phase.PREPARE and not (_cut_cam != null and _cut_cam.current)

## 「場地照實畫、人不畫」：只看冰洞、牆、雪地，不管會不會撞到人（第 2 關以後用）
func _terrain_slide(f: Fighter, dir: Vector3, start: Vector3) -> Dictionary:
	var pos := start
	var snow := 0.0
	var pts: Array = [pos]
	var res := {}
	for i in 600:
		var r := slide_step(f, pos, dir, snow, SIM_DT, enemies)
		snow = r.snow
		if r.kind == "move":
			# 站著不動的人（守衛）會擋住：線畫到他為止，後面留給玩家想
			var blocker = null
			for o in enemies:
				if o != f and o.alive() and o.state in ["guard", "idle", "patrol"] and o.data.get("guard", o.get_meta("guard", false)) \
						and flat_dist(r.pos, o.pos) < HIT_R:
					blocker = o
			if blocker != null:
				res = {"kind": "person", "pos": pos, "who": blocker}
				break
			pos = r.pos
			if i % 6 == 0:
				pts.append(pos)
			continue
		res = r
		break
	pts.append(res.get("pos", pos))
	var kind: String = res.get("kind", "stop")
	var t := "停"
	if kind == "person":
		t = (res.who as Fighter).name
	elif kind == "thin":
		t = "薄冰"
	elif kind == "hole":
		t = "冰洞"
	elif kind == "wall":
		t = "咚"
	return {"pts": pts, "end": pts.back(), "text": t, "color": Color(1.0, 0.92, 0.25),
		"terrain": true, "terrain_text": t, "ticks": true}

## 擦身而過時：滑行的人晚（或早）了幾秒——他經過對方路線時，對方已經過去多久了
func _late_by(f: Fighter, o: Fighter) -> String:
	var rush: Array = o.get_meta("rush", [])
	if rush.is_empty():
		return ""
	var sdir: Vector3 = f.data.sdir
	# 對方路線上離「滑行線」最近的點，就是交叉點
	var best_d := 1e9
	var best_along := 0.0
	var along := 0.0
	var pts: Array = [ground(o.start_pos)]
	for p in rush:
		pts.append(ground(p))
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var seg := flat_dist(a, b)
		var n := maxi(int(seg / 0.1), 1)
		for k in n + 1:
			var q := a.lerp(b, float(k) / n)
			var rel := q - f.pos
			rel.y = 0.0
			var perp := (rel - sdir * rel.dot(sdir)).length()
			if perp < best_d:
				best_d = perp
				best_along = along + seg * float(k) / n
		along += seg
	var t_o := best_along / RUSH_SPEED
	var dt := time - t_o
	if absf(dt) < 0.05:
		return ""
	return "%s晚了 %.1f 秒" % [f.name, dt] if dt > 0.0 else "%s早了 %.1f 秒" % [f.name, -dt]

## 第 3 關：瞄準時在交叉點寫「阿水 3.3 秒經過」
func _crossing(f: Fighter, o: Fighter, p: Vector3, dir: Vector3, t_hit: float) -> Dictionary:
	# 交叉點：o 的路線上，剛好落在 f 滑行線上的那一點。回傳 {q 交叉點, arrive f 幾秒滑到, pass o 幾秒走到}
	var route := planned_route(o)
	var along := 0.0
	for i in range(1, route.size()):
		var a: Vector3 = route[i - 1]
		var b: Vector3 = route[i]
		var seg := flat_dist(a, b)
		var n := maxi(int(seg / 0.1), 1)
		for k in n + 1:
			var q := a.lerp(b, float(k) / n)
			var rel := q - p
			rel.y = 0.0
			if rel.dot(dir) > 0.0 and (rel - dir * rel.dot(dir)).length() < 0.06:
				var start := p - dir * PEEL_STEP
				return {"q": q, "arrive": t_hit + flat_dist(start, q) / SLIDE_SPEED, "pass": (along + seg * float(k) / n) / RUSH_SPEED}
		along += seg
	return {}

var _cross_q = null      # 瞄準時滑行線和另一個人路線的交叉點（俯視的秒數刻度避開它）

# ---------------------------------------------------------------- 第 3 關開場示範（一個「太早」的例子，教怎麼看時間，不洩漏答案）

const DEMO_SPEED := 1.1
const DEMO_HOLD := 3.0

## 在準備階段一開始自動播一次：虛影香蕉皮→阿土虛影走過去、滑出去（黃線格子一格一格亮）→阿水虛影同步走→在交叉點比時間
func _draw_demo(_im: ImmediateMesh) -> void:
	_demo_playing = false
	if _demo_peel:
		_demo_peel.visible = false
	if not _aid("demo") or phase != Phase.PREPARE or not attempts.is_empty():
		return
	var rc := _route_cross()
	if rc.is_empty():
		return
	var a_f: Fighter = _timing_pair()[0]
	var b_f: Fighter = _timing_pair()[1]
	var ra: Array = rc.ra
	var rb: Array = rc.rb
	var dir: Vector3 = rc.dir
	var la: float = rc.la
	var cross: Vector3 = rc.cross
	var peel_d := la * 0.2                       # 示範：香蕉皮放在紅線前 20%（太早的例子）
	var step_d := maxf(peel_d - PEEL_STEP, 0.0)
	var t_step := step_d / RUSH_SPEED
	var slide_to_cross := flat_dist(cross, (ra[0] as Vector3) + dir * step_d)
	var t_a := t_step + slide_to_cross / SLIDE_SPEED
	var tau := (_clock - _prep_t0) * DEMO_SPEED
	var t_end := t_a            # 停在「第一個人滑到交叉點」的那一瞬間：另一個人還差一大段
	if Input.is_physical_key_pressed(KEY_SPACE) and tau < t_end + DEMO_HOLD * DEMO_SPEED:
		_prep_t0 -= 100.0      # 空白鍵跳過示範
		tau = 1e9
	if tau > t_end + DEMO_HOLD * DEMO_SPEED or tau < 0.0:
		if _demo_caption_text != "" and _demo_caption_text != "換你了！":
			_demo_caption_text = "換你了！"
			toast(_demo_caption_text, 2.0)
		return
	_demo_playing = true
	var tt := minf(tau, t_end)
	# 畫面上只有：兩個剪影（腳下各一個圓盤）、示範用的香蕉皮、交叉點的圈、下面一行字
	var pa: Vector3
	if tt < t_step:
		pa = (ra[0] as Vector3) + dir * (tt * RUSH_SPEED)
	else:
		pa = (ra[0] as Vector3) + dir * (step_d + (tt - t_step) * SLIDE_SPEED)
	var pb := _along(rb, tt * RUSH_SPEED)
	var pb2 := _along(rb, tt * RUSH_SPEED + 0.5)
	_body_disc(pa)
	_body_disc(pb)
	_show_ghost(a_f, pa, atan2(dir.x, dir.z), "run" if tt < t_step else "slide")
	_show_ghost(b_f, pb, _yaw_to(pb, pb2) if flat_dist(pb, pb2) > 0.05 else b_f.yaw, "run")
	if _demo_peel == null:
		_demo_peel = MeshInstance3D.new()
		_demo_peel.mesh = prop_mesh("banana_peel")
		_demo_peel.scale = Vector3.ONE * PEEL_K
		_demo_peel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(_demo_peel)
	_demo_peel.visible = tt < t_step + 0.15
	_demo_peel.global_position = ground((ra[0] as Vector3) + dir * peel_d)
	_demo_caption("%s太早！" % a_f.name)

# ---------------------------------------------------------------- 美術：介面和 3D 字的底板（ui_skin.gd）

var _plated: Array = []

## 共用介面（字卡、上方提示、結算、失敗說明）在這一關換成冰釣手帳風格（只改執行時的外觀，不改共用檔案）
func _skin_hud() -> void:
	UISkin.use_theme("ice")
	if _toast_label:
		UISkin.pill(_toast_label)
	if _phase_label:
		UISkin.pill(_phase_label, Color(0.1, 0.13, 0.2, 0.78), Color(1, 1, 1, 0.4), Color(1, 1, 1))
	_skin_summary()
	if _defeat_detail:
		UISkin.use_font(_defeat_detail, -1, Color(1, 0.97, 0.9))
	for f in enemies:
		var l: Label3D = _intents.get(f)
		if l:
			l.font_size = 26                 # 名牌只有第 3 關用：小小的對話框（跟預告的框同一套）
			_plate(l, "bubble")
			_beige(l)
			bubble_role(l, "tag", f.name)
	for l in _ends:
		l.font_size = 30
		_plate(l, "bubble")
		_beige(l)
		bubble_role(l, "aim")
	if _bird_tag:
		_plate(_bird_tag, "yellow")
	var cl = world.get("_cage_label")
	if cl:
		_plate(cl, "red")

## 對話框的底換成米色（跟字幕膠囊同一套：米色底、咖啡框）
func _beige(l: Label3D) -> void:
	var sp := l.get_node_or_null("Plate") as Sprite3D
	if sp:
		sp.modulate = Color("fff1cf")

func _plate(l: Label3D, kind: String) -> void:
	if l == null or l.has_meta("plate_kind"):
		return
	UISkin.plate(l, kind)
	_plated.append(l)

func _refresh_plates() -> void:
	for i in range(_plated.size() - 1, -1, -1):
		var l = _plated[i]
		if not is_instance_valid(l):
			_plated.remove_at(i)
			continue
		UISkin.refresh(l)

## 結算面板換成筆記紙（共用程式每次打開會重設樣式，所以打開時再套一次）
func _skin_summary() -> void:
	if _summary_panel == null:
		return
	var s := UISkin._box(UISkin.PAPER, UISkin.PAPER_EDGE, 6, 3)
	s.content_margin_left = 50
	s.content_margin_right = 38
	s.content_margin_top = 30
	s.content_margin_bottom = 28
	_summary_panel.add_theme_stylebox_override("panel", s)
	_summary_panel.rotation = 0.012
	for l in _summary_panel.find_children("*", "Label", true, false):
		UISkin.use_font(l as Label, -1, UISkin.INK)
		(l as Label).add_theme_constant_override("outline_size", 0)
	for r in _summary_panel.find_children("*", "RichTextLabel", true, false):
		var f := UISkin.font()
		if f:
			(r as RichTextLabel).add_theme_font_override("normal_font", f)
		(r as RichTextLabel).add_theme_color_override("default_color", UISkin.INK)

var _demo_done_t := -1.0
var _demo_caption_text := ""

## 示範的字卡放在畫面下方（不壓在路線上）
func _demo_caption(t: String) -> void:
	if t != _demo_caption_text:
		_demo_caption_text = t
		toast(t, 0.6)
	elif _toast_until - _clock < 0.3:
		toast(t, 0.6)

# ---------------------------------------------------------------- 美術第二輪：結算卡

## 結算卡：三顆大星、三行條件、按鈕（不放除錯資訊）
func _show_summary() -> void:
	if outcome != "win":
		super()
		return
	if _card and is_instance_valid(_card):
		_card.queue_free()
	_summary_label.visible = false
	_hint_rows.clear()
	var best := _best()
	var list := _checklist()
	var got_n: int = list.filter(func(c): return best.has(c.id)).size()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_card = v
	_summary_panel.add_child(v)
	# 最上面一行標題（森林、霧山、要塞的過關卡都有，評審：冰雪、丹穴山的沒有）
	var title := Label.new()
	title.text = _card_title()
	title.label_settings = UISkin.ls(34, UISkin.INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	# 三顆大星：拿到幾顆就從左邊亮幾顆（沒拿到的＝同樣的外框、紙色的底）
	var stars := HBoxContainer.new()
	stars.alignment = BoxContainer.ALIGNMENT_CENTER
	stars.add_theme_constant_override("separation", 16)
	v.add_child(stars)
	for i in list.size():
		var st := Label.new()
		st.text = "★"
		st.label_settings = UISkin.ls(78, Color("f6c445") if i < got_n else Color("f4ebd3"), 10, UISkin.INK)
		stars.add_child(st)
	# 每個條件一行，前面一顆小星星；沒拿到的提示要過關兩次以後才給（先讓玩家自己想）
	for c in list:
		var got: bool = best.has(c.id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		v.add_child(row)
		var mk := Label.new()
		mk.text = "★"
		mk.label_settings = UISkin.ls(24, Color("f6c445") if got else Color("f4ebd3"), 6, UISkin.INK if got else Color(UISkin.INK, 0.4))
		row.add_child(mk)
		var txt := Label.new()
		txt.text = String(c.text)
		txt.label_settings = UISkin.ls(24, UISkin.INK if got else UISkin.PAPER.lerp(UISkin.INK, 0.62))
		row.add_child(txt)
		if not got and String(c.get("hint", "")) != "":
			# 沒拿到的那一行後面一個小小的 H：按住看提示
			var hk := _keycap("H")
			hk.label_settings = UISkin.ls(14, UISkin.INK)
			hk.modulate = Color(1, 1, 1, 0.75)
			row.add_child(hk)
		if not got and String(c.get("hint", "")) != "":
			var hint_l := Label.new()
			hint_l.text = "　　 " + String(c.hint)
			hint_l.label_settings = UISkin.ls(17, UISkin.PAPER.lerp(UISkin.INK, 0.72))
			hint_l.visible = false           # 提示不直接攤開：按住 H 才看
			v.add_child(hint_l)
			_hint_rows.append(hint_l)
	var note := _card_note()
	if note != "":
		var nl := Label.new()
		nl.text = note
		nl.label_settings = UISkin.ls(20, UISkin.accent())
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(nl)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	v.add_child(gap)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 10)
	v.add_child(btns)
	btns.add_child(_go_button("完成 ▶" if _is_last_stage() else "下一關 ▶", "Enter"))
	_key_hint(btns, "R", "重來")
	if not Booth.on():
		_key_hint(btns, "M", "地圖")      # 攤位模式按 M 沒作用（鎖住地圖），卡片上就不寫
	_summary_panel.visible = true

## 過關卡上多一行說明（例如「這兩顆星要分兩局拿」）；空字串＝不寫
func _card_note() -> String:
	return ""

## 過關卡的標題（丹穴山可以覆寫）
func _card_title() -> String:
	return "企鵝救出來了！"

## 鍵帽：白底、深色邊、底邊厚一點的小方塊
func _keycap(key: String) -> Label:
	var l := Label.new()
	l.text = key
	l.label_settings = UISkin.ls(18, UISkin.INK)
	var s := StyleBoxFlat.new()
	s.bg_color = Color(1, 1, 1)
	s.border_color = UISkin.INK
	s.set_border_width_all(2)
	s.border_width_bottom = 5
	s.set_corner_radius_all(7)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 3
	s.content_margin_bottom = 4
	l.add_theme_stylebox_override("normal", s)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l

## 綠色的主要按鈕：字＋鍵帽放在同一顆按鈕裡
func _go_button(text: String, key: String, size := 26) -> Control:
	var p := PanelContainer.new()
	var sb := UISkin._box(Color("58b85a"), Color("2f7a33"), 22, 3)
	sb.content_margin_left = 20
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	var t := Label.new()
	t.text = text
	t.label_settings = UISkin.ls(size, Color(1, 1, 1))
	h.add_child(t)
	h.add_child(_keycap(key))
	return p

func _key_hint(parent: Control, key: String, text: String) -> void:
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(12, 0)
	parent.add_child(sp)
	parent.add_child(_keycap(key))
	var t := Label.new()
	t.text = text
	t.label_settings = UISkin.ls(20, UISkin.INK)
	parent.add_child(t)

var _defeat_card: Control
## 每一關過關幾次（這次開遊戲期間）：過關兩次以後，結算卡才給沒拿到的星星的提示
static var win_count := {}

# ---------------------------------------------------------------- 美術第三輪：工人換成 Q 版大頭小人（Kenney Mini Characters，CC0）
#
# 模型只有 7 個零件（root、兩條腿、身體、兩隻手、頭），原本的臉是兩個小黑點。這裡在載入時改造一次：
#   換配色（安全帽、工作服一人一色）→ 拿掉小黑點臉 → 貼上大眼睛的表情 → 帽子拆成獨立零件（往後斜戴、可以被雪人頭換掉）
# 跑、站用模型自己的動畫；滑倒、坐著、泡冰洞、倒栽、拎家豪這些姿勢用程式直接擺骨頭（mini_pose）。

const MINI_DIR := "res://levels/ice/assets/kenney_mini/"
const MODEL_WORKER := MINI_DIR + "character-worker.glb"
const MODEL_GUARD := MINI_DIR + "character-male-c.glb"
const COLORMAP := MINI_DIR + "Textures/colormap.png"

## 每個人的造型（帽子是從上面看最顯眼的地方：一人一色；阿水不用藍色，藍色黃昏關才看得到）
const LOOKS := {
	"工人": {"hat": Color("ffcf33"), "hat2": Color("ffe27a"), "suit": Color("f07f2b"), "skin": Color("f6c7a0"), "hair": Color("5b3a29")},
	"阿土": {"hat": Color("ff8a1f"), "hat2": Color("ffb45e"), "suit": Color("7a9a3a"), "skin": Color("e8a878"), "hair": Color("6a4630")},
	"阿水": {"hat": Color("ff5fa2"), "hat2": Color("ff9cc6"), "suit": Color("8a5bd1"), "skin": Color("f8d2b0"), "hair": Color("7a4a2a")},
	"阿火": {"hat": Color("e2362b"), "hat2": Color("ff7a5c"), "suit": Color("2f8f83"), "skin": Color("f1bf98"), "hair": Color("4a2f22")},
	"阿木": {"hat": Color("43b047"), "hat2": Color("8ad98c"), "suit": Color("a0673a"), "skin": Color("e9b386"), "hair": Color("3f2a1e")},
	"守衛甲": {"hat": Color("27406b"), "visor": Color("16223d"), "badge": Color("ffd23f"), "suit": Color("d63b3b"), "dark": Color("2c3350"),
		"glove": Color("2c3350"), "scarf": Color("ffd23f"), "skin": Color("f2bb93"), "hair": Color("4a3024")},
	"守衛乙": {"hat": Color("27406b"), "visor": Color("16223d"), "badge": Color("ffd23f"), "suit": Color("d63b3b"), "dark": Color("2c3350"),
		"glove": Color("2c3350"), "scarf": Color("35c9dc"), "skin": Color("e6ad84"), "hair": Color("2e2019")},
	"守衛": {"hat": Color("27406b"), "visor": Color("16223d"), "badge": Color("ffd23f"), "suit": Color("d63b3b"), "dark": Color("2c3350"),
		"glove": Color("2c3350"), "scarf": Color("ffd23f"),
		"skin": Color("f2bb93"), "hair": Color("4a3024")},
}
const LOOK_SHARED := {"belt": Color("6b4a35"), "boot": Color("5a4638"), "button": Color("fff4d6")}

## 調色盤上哪一格是什麼（欄, 列）：模型名稱 → 零件 → 格子 → 角色
const MINI_ROLES := {
	"character-worker": {
		"body-mesh": {"1,1": "suit", "1,2": "belt", "1,3": "boot", "3,2": "skin", "5,3": "button"},
		"head-mesh": {"0,3": "hat2", "1,3": "hat", "3,2": "skin", "7,3": "hair"},
	},
	"character-male-c": {
		"body-mesh": {"1,1": "suit", "1,3": "badge", "5,2": "skin", "7,3": "dark"},
		"head-mesh": {"1,1": "hat", "1,3": "badge", "1,2": "hair", "5,2": "skin", "7,3": "dark"},
	},
}
const HAT_PIVOT := Vector3(0, 0.6, 0.0)     # 帽子往後斜戴時繞著轉的點（模型自己的座標）
const HAT_TILT := 0.2                       # 往後斜多少（露出眼睛：鏡頭從上面往下看，帽簷才不會把臉蓋住）
const FACE_INK := Color("2e1c16")           # 模型自己的眼睛、嘴巴的顏色（跟手繪表情的線條同一個深咖啡色）
const FACE_SIZE := 0.39                     # 表情貼片的邊長（模型自己的座標；頭寬 0.32）
const FACE_AT := Vector3(0, 0.137, 0.1752)  # 貼片中心（相對於頭骨）：貼在臉的正前方
const HAND_AT := Vector3(-0.27, -0.02, 0.02) # 右手掌心（相對於右手骨）
const SINK_SHOW := 0.27                      # 泡在冰洞裡：水面在模型的這個高度（肩膀；只剩頭和肩膀露出來）

## 手繪的表情（Codex 生成的 PNG）只有三張：嚇到、暈、凍僵。其他時候用模型自己的臉。
const FACES := {
	"eyes": "res://levels/ice/assets/faces/face_eyes.png",       # 平常：只有眼睛（從 face_frozen.png 裁出來的），嘴巴用模型自己的
	"shock": "res://levels/ice/assets/faces/face_shock.png",
	"dizzy": "res://levels/ice/assets/faces/face_dizzy.png",
	"frozen": "res://levels/ice/assets/faces/face_frozen.png",
}

static var _mini_cache := {}        # 改造好的網格（同一種造型共用）
static var _mini_shader: Shader
static var _mini_pal: Image
static var _face_tex := {}

var _rigs := {}                     # 工人 -> {skel, bones, hat, mat, face, face_mat}
var _ghosts := {}                   # 工人 -> 半透明的分身（第 3 關看時機用）
var _ghost_used := {}
var _chips := {}                    # 工人 -> 滑行時腳邊噴的冰屑

## 卡通材質：頂點色、柔和的兩階光影；frost＝結霜（只蓋在朝上的面：帽頂、肩膀，衣服顏色還看得出來）
## 不吃場景的環境光（藍色的環境光會把膚色、橘色洗成灰色）：暗面用 amb 補，只帶一點點場景的色調
static func _mini_toon() -> Shader:
	if _mini_shader == null:
		_mini_shader = Shader.new()
		_mini_shader.code = """
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled;
uniform float frost = 0.0;
uniform vec3 frost_color : source_color = vec3(0.86, 0.95, 1.0);
uniform vec3 amb = vec3(0.42, 0.44, 0.48);
uniform vec3 tint : source_color = vec3(1.0);
uniform float use_tint = 0.0;
varying float up;
void vertex() {
	up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}
void fragment() {
	vec3 c = COLOR.rgb;
	c = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
	c = mix(c, tint, use_tint);
	float f = frost * (0.04 + 0.96 * smoothstep(0.3, 0.85, up));
	c = mix(c, frost_color, f);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	EMISSION = c * amb;
}
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float t = smoothstep(-0.12, 0.18, ndl) * 0.8 + clamp(ndl, 0.0, 1.0) * 0.2;
	DIFFUSE_LIGHT += t * ATTENUATION * LIGHT_COLOR / PI;
}
"""
	return _mini_shader

static func _mini_palette() -> Image:
	if _mini_pal == null:
		var tex := load(COLORMAP) as Texture2D
		_mini_pal = tex.get_image() if tex else null
		if _mini_pal == null or _mini_pal.is_empty():
			_mini_pal = Image.create(16, 4, false, Image.FORMAT_RGBA8)     # 拿不到調色盤（沒有畫面的測試模式）：用空白的頂著
			_mini_pal.fill(Color(0.8, 0.8, 0.8))
		elif _mini_pal.is_compressed():
			_mini_pal.decompress()
	return _mini_pal

## 表情貼圖（縮成 512、加 mipmap：遠看不閃）
static func face_texture(kind: String) -> Texture2D:
	if not _face_tex.has(kind):
		var src := load(FACES[kind]) as Texture2D
		var img := src.get_image() if src else null
		if img == null or img.is_empty():
			_face_tex[kind] = src
			return src
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		img.resize(512, 512, Image.INTERPOLATE_LANCZOS)
		img.generate_mipmaps()
		_face_tex[kind] = ImageTexture.create_from_image(img)
	return _face_tex[kind]

## 把剛載入的 Kenney 小人改造成這一關的角色。回傳之後擺姿勢、換表情要用的東西。
static func style_mini(wrapper: Node3D, look: Dictionary, look_id: String) -> Dictionary:
	var sk := wrapper.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk == null:
		return {}
	var model_key := String(wrapper.get_meta("source", "")).get_file().get_basename()
	var roles: Dictionary = MINI_ROLES.get(model_key, {})
	var mat := ShaderMaterial.new()
	mat.shader = _mini_toon()
	var rig := {"skel": sk, "bones": {}, "hat": null, "face0": null, "mat": mat, "mats": [mat]}
	for b in sk.get_bone_count():
		rig.bones[sk.get_bone_name(b)] = b
	# 掛在頭骨上的東西（帽子、手繪表情）：跟著頭轉、低頭
	var ba := BoneAttachment3D.new()
	ba.name = "FaceAt"
	sk.add_child(ba)
	ba.bone_name = "head"
	for n in sk.find_children("*", "MeshInstance3D", false, false):
		var mi := n as MeshInstance3D
		var part := String(mi.name)
		var key := "%s|%s|%s" % [model_key, part, look_id]
		if not _mini_cache.has(key):
			_mini_cache[key] = _restyle_mesh(mi.mesh, roles.get(part, {}), look, part.begins_with("head"))
		var built: Dictionary = _mini_cache[key]
		mi.mesh = built.main
		if part.begins_with("head"):
			rig.head_main = built.main
		mi.material_override = mat
		rig.skin = mi.skin
		if built.hat != null:
			# 帽子是獨立的零件（不跟骨架綁死）：撞到的時候可以彈起來、被雪人頭撞飛
			var hat := MeshInstance3D.new()
			hat.name = "Hat"
			hat.mesh = built.hat
			hat.material_override = mat
			ba.add_child(hat)
			hat.position = -sk.get_bone_global_rest(int(rig.bones["head"])).origin
			rig.hat = hat
			rig.hat_home = hat.position
		if built.face0 != null:
			# 模型自己的眼睛、嘴巴：獨立一個零件，貼手繪表情時收起來
			var f0 := MeshInstance3D.new()
			f0.name = "Face0"
			f0.mesh = built.face0
			f0.skin = mi.skin
			f0.skeleton = NodePath("..")      # 新建的零件預設沒有指到骨架：不指就不會跟著骨頭動（停在站姿的位置）
			f0.material_override = mat
			f0.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sk.add_child(f0)
			rig.face0 = f0
	# 連指手套（套在手臂末端）、圍巾（掛在脖子上）：Blender 做的小模型，顏色配帽子
	var cream := Color("fff4d6")
	var glove: Color = look.get("glove", look.get("hat", Color(0.8, 0.3, 0.2)))
	var mitten := prop_mesh("rescue/mitten")
	if mitten:
		for side in ["arm-left", "arm-right"]:
			if not rig.bones.has(side):
				continue
			var at := BoneAttachment3D.new()
			at.name = "MittenAt"
			sk.add_child(at)
			at.bone_name = side
			var m := MeshInstance3D.new()
			m.mesh = mitten
			m.position = Vector3(0.24 if side == "arm-left" else -0.24, 0.0, 0.035)
			m.rotation.z = 0.0 if side == "arm-left" else PI
			m.scale = Vector3(0.13, 0.15, 0.2)
			_tint_surfaces(rig, m, glove, cream)
			at.add_child(m)
	var scarf := prop_mesh("rescue/scarf")
	if scarf and rig.bones.has("torso"):
		var at2 := BoneAttachment3D.new()
		at2.name = "ScarfAt"
		sk.add_child(at2)
		at2.bone_name = "torso"
		var sm := MeshInstance3D.new()
		sm.mesh = scarf
		sm.position = Vector3(0, 0.142, 0.028)
		sm.scale = Vector3(0.8, 0.62, 0.8)
		_tint_surfaces(rig, sm, look.get("scarf", look.get("hat", Color(0.8, 0.3, 0.2))), cream)
		at2.add_child(sm)
	# 手繪表情：一片照著臉的表面起伏做的薄皮（緊貼臉，只高出一點點），跟頭的網格用同一根骨頭、同一套蒙皮
	var face := MeshInstance3D.new()
	var hb: int = rig.bones["head"]
	var pkey := "patch|%s" % model_key
	if not _mini_cache.has(pkey):
		_mini_cache[pkey] = face_patch(rig.get("head_main"), sk.get_bone_global_rest(hb).origin, hb)
	var fmesh: ArrayMesh = _mini_cache[pkey]
	face.mesh = fmesh
	face.skin = rig.get("skin")
	face.skeleton = NodePath("..")        # 一定要指到骨架，不然貼片停在站姿的位置、頭一動就跟臉分開
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	fm.alpha_scissor_threshold = 0.5
	fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	fm.albedo_color = Color(0.97, 0.96, 0.94)
	face.material_override = fm
	face.visible = false
	face.name = "FaceDecal"
	sk.add_child(face)
	rig.face = face
	rig.face_mat = fm
	rig.face_kind = ""
	return rig

## 表情那一片薄皮：在臉的正前方切成小格，每個格點往臉上「投影」，落在臉的表面上再高出 FACE_LIFT。
## 臉是平的地方它就是平的，劉海凸出來的地方它跟著凸；每個點都綁頭骨，所以頭怎麼轉、怎麼歪都黏在臉上。
const FACE_GRID := 72            # 一邊切幾格（細一點：劉海、鬍子這種有高低差的邊緣才不會拉出一大片斜面）
const FACE_LIFT := 0.0015        # 高出臉的表面多少（模型座標；大約半公分）
static func face_patch(head: Mesh, head_rest: Vector3, hb: int) -> ArrayMesh:
	var c := head_rest + Vector3(FACE_AT.x, FACE_AT.y, 0)
	var hs := FACE_SIZE * 0.5
	var n := FACE_GRID + 1
	var zs := PackedFloat32Array()
	zs.resize(n * n)
	zs.fill(-9.0)
	if head != null:
		var arr := head.surface_get_arrays(0)
		var hv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var hi: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for t in range(0, hi.size(), 3):
			var a: Vector3 = hv[hi[t]]
			var b: Vector3 = hv[hi[t + 1]]
			var d: Vector3 = hv[hi[t + 2]]
			var den := (b.y - d.y) * (a.x - d.x) + (d.x - b.x) * (a.y - d.y)
			if absf(den) < 1e-9:
				continue          # 側面對著正前方的三角形：投影起來是一條線
			var x0 := int(floorf((minf(a.x, minf(b.x, d.x)) - c.x + hs) / FACE_SIZE * FACE_GRID))
			var x1 := int(ceilf((maxf(a.x, maxf(b.x, d.x)) - c.x + hs) / FACE_SIZE * FACE_GRID))
			var y0 := int(floorf((c.y + hs - maxf(a.y, maxf(b.y, d.y))) / FACE_SIZE * FACE_GRID))
			var y1 := int(ceilf((c.y + hs - minf(a.y, minf(b.y, d.y))) / FACE_SIZE * FACE_GRID))
			for gy in range(maxi(y0, 0), mini(y1, FACE_GRID) + 1):
				for gx in range(maxi(x0, 0), mini(x1, FACE_GRID) + 1):
					var px := c.x - hs + FACE_SIZE * gx / FACE_GRID
					var py := c.y + hs - FACE_SIZE * gy / FACE_GRID
					var w0 := ((b.y - d.y) * (px - d.x) + (d.x - b.x) * (py - d.y)) / den
					var w1 := ((d.y - a.y) * (px - d.x) + (a.x - d.x) * (py - d.y)) / den
					var w2 := 1.0 - w0 - w1
					if w0 < -1e-4 or w1 < -1e-4 or w2 < -1e-4:
						continue
					var z := a.z * w0 + b.z * w1 + d.z * w2
					if z > zs[gy * n + gx]:
						zs[gy * n + gx] = z
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var bones := PackedInt32Array()
	var wts := PackedFloat32Array()
	var idx := PackedInt32Array()
	for gy in n:
		for gx in n:
			var z2 := zs[gy * n + gx]
			verts.append(Vector3(c.x - hs + FACE_SIZE * gx / FACE_GRID, c.y + hs - FACE_SIZE * gy / FACE_GRID, (z2 if z2 > -8.0 else head_rest.z + FACE_AT.z) + FACE_LIFT))
			norms.append(Vector3.BACK)
			uvs.append(Vector2(float(gx) / FACE_GRID, float(gy) / FACE_GRID))
			bones.append_array(PackedInt32Array([hb, 0, 0, 0]))
			wts.append_array(PackedFloat32Array([1, 0, 0, 0]))
	for gy in FACE_GRID:
		for gx in FACE_GRID:
			var i0 := gy * n + gx
			# 四個角都要落在臉上（有一角落空＝超出頭的邊緣）：那一格不要，免得懸在頭外面
			if head != null and (zs[i0] < -8.0 or zs[i0 + 1] < -8.0 or zs[i0 + n] < -8.0 or zs[i0 + n + 1] < -8.0):
				continue
			idx.append_array(PackedInt32Array([i0, i0 + 1, i0 + n + 1, i0, i0 + n + 1, i0 + n]))
	var fa := []
	fa.resize(Mesh.ARRAY_MAX)
	fa[Mesh.ARRAY_VERTEX] = verts
	fa[Mesh.ARRAY_NORMAL] = norms
	fa[Mesh.ARRAY_TEX_UV] = uvs
	fa[Mesh.ARRAY_BONES] = bones
	fa[Mesh.ARRAY_WEIGHTS] = wts
	fa[Mesh.ARRAY_INDEX] = idx
	var fmesh := ArrayMesh.new()
	fmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fa)
	return fmesh

## 外加的小模型上色：主要的面用 main，名字裡有 Cuff／Stripe 的面用 trim（淺色的邊）
static func _tint_surfaces(rig: Dictionary, mi: MeshInstance3D, main: Color, trim: Color) -> void:
	for si in mi.mesh.get_surface_count():
		var sm := mi.mesh.surface_get_material(si)
		var nm := String(sm.resource_name) if sm else ""
		var m := ShaderMaterial.new()
		m.shader = _mini_toon()
		m.set_shader_parameter("use_tint", 1.0)
		m.set_shader_parameter("tint", trim if (nm.contains("Cuff") or nm.contains("Stripe")) else main)
		mi.set_surface_override_material(si, m)
		(rig.mats as Array).append(m)

## 一個零件的改造：重新上色（頂點色）、模型自己的眼睛嘴巴拆成獨立零件、帽子也拆出去
static func _restyle_mesh(src: Mesh, roles: Dictionary, look: Dictionary, is_head: bool) -> Dictionary:
	var arr := src.surface_get_arrays(0)
	var fmt: int = (src as ArrayMesh).surface_get_format(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var pal := _mini_palette()
	var cols := PackedColorArray()
	cols.resize(verts.size())
	var done := PackedByteArray()
	done.resize(verts.size())
	var in_hat := PackedByteArray()
	in_hat.resize(verts.size())
	var main_idx := PackedInt32Array()
	var hat_idx := PackedInt32Array()
	var face_idx := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		var tri := [idx[t], idx[t + 1], idx[t + 2]]
		var uvc: Vector2 = (uvs[tri[0]] + uvs[tri[1]] + uvs[tri[2]]) / 3.0
		var cell := "%d,%d" % [int(uvc.x * 16.0), int(uvc.y * 4.0)]
		var role: String = roles.get(cell, "")
		var is_hat := false
		if is_head:
			# 模型自己的眼睛、嘴巴：貼在臉正前方的深色小薄片，拆成獨立零件（顏色照原本的）
			var sticker := cell == "7,3"
			var low := 9.0
			for v in tri:
				var p: Vector3 = verts[v]
				low = minf(low, p.y)
				if p.z < 0.1595 or p.y > 0.52 or absf(p.x) > 0.11:
					sticker = false
			if sticker:
				if low > 0.45:
					continue          # 模型自己的眼睛：不要（眼睛一律用手繪的貼片）
				for v in tri:
					if done[v] == 0:
						done[v] = 1
						cols[v] = FACE_INK
				face_idx.append_array(tri)
				continue
			if role == "dark" and low >= 0.55:
				role = "visor"
			is_hat = role in ["hat", "hat2", "badge", "visor"]
		elif role == "skin":
			var arm := true
			for v in tri:
				if absf(verts[v].x) < 0.15:
					arm = false
			if arm:
				role = "suit"
		for v in tri:
			if done[v] == 0:
				done[v] = 1
				cols[v] = _mini_color(pal, _cell_uv(uvs[v], uvc), role, look)
				in_hat[v] = 1 if is_hat else 0
		if is_hat:
			hat_idx.append_array(tri)
		else:
			main_idx.append_array(tri)
	# 帽子往後斜戴一點、放大一點點
	var tilt := Basis(Vector3.RIGHT, -float(look.get("hat_tilt", HAT_TILT)))
	var grow: float = look.get("hat_scale", 1.06)
	for v in verts.size():
		if in_hat[v] == 1:
			verts[v] = HAT_PIVOT + tilt * ((verts[v] - HAT_PIVOT) * grow)
			norms[v] = tilt * norms[v]
	var out := {"main": _mini_mesh(arr, fmt, verts, norms, cols, main_idx), "hat": null, "face0": null}
	if not hat_idx.is_empty():
		out.hat = _mini_mesh(arr, fmt, verts, norms, cols, hat_idx, true)
	if not face_idx.is_empty():
		out.face0 = _mini_mesh(arr, fmt, verts, norms, cols, face_idx)
	return out

## 頂點在調色盤上的位置：左右用三角形中心那一格（不會踩到交界），上下留在同一列裡（保留漸層）
static func _cell_uv(uv: Vector2, center: Vector2) -> Vector2:
	var row0 := floorf(center.y * 4.0) / 4.0
	return Vector2(center.x, clampf(uv.y, row0 + 0.006, row0 + 0.244))

static func _mini_mesh(arr: Array, fmt: int, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array, rigid := false) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_COLOR] = cols
	if not rigid:
		a[Mesh.ARRAY_BONES] = arr[Mesh.ARRAY_BONES]
		a[Mesh.ARRAY_WEIGHTS] = arr[Mesh.ARRAY_WEIGHTS]
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, 0 if rigid else (fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS))
	return m

## 新顏色：保留調色盤那一格「由上到下變深」的漸層，只是換成造型表的顏色
static func _mini_color(pal: Image, uv: Vector2, role: String, look: Dictionary) -> Color:
	var x := clampi(int(uv.x * pal.get_width()), 0, pal.get_width() - 1)
	var y := clampi(int(uv.y * pal.get_height()), 0, pal.get_height() - 1)
	var target = look.get(role, LOOK_SHARED.get(role))
	if target == null:
		return pal.get_pixel(x, y)
	var row_h := pal.get_height() / 4
	var y0 := (y / row_h) * row_h
	var top := pal.get_pixel(x, y0 + 3)
	var bot := pal.get_pixel(x, y0 + row_h - 4)
	var t := clampf(float(y - y0) / float(row_h), 0.0, 1.0)
	var c: Color = target
	return Color(c.r * lerpf(1.0, clampf(bot.r / maxf(top.r, 0.05), 0.5, 1.1), t),
		c.g * lerpf(1.0, clampf(bot.g / maxf(top.g, 0.05), 0.5, 1.1), t),
		c.b * lerpf(1.0, clampf(bot.b / maxf(top.b, 0.05), 0.5, 1.1), t))

## 程式擺的姿勢：骨頭 → 轉幾度（弧度，Vector3＝繞 X、Y、Z）。沒寫的骨頭就是原本的 T 字站姿。
## 模型面向 +Z；左手在 +X。手：繞 Z 是上下（左手負的往下）、繞 Y 是前後；腳：繞 X 負的往前踢；身體：繞 X 負的往後仰。
static func mini_pose(kind: String, t: float, v := 0) -> Dictionary:
	match kind:
		"slide":
			# 踩到香蕉皮：屁股著地往前滑，手往上甩、腳亂踢。三種：兩手高舉、一手往前抓、雙手畫圈
			if v == 1:
				return {
					"torso": Vector3(-0.32 + sin(t * 17.0) * 0.06, 0.15, sin(t * 9.0) * 0.1),
					"head": Vector3(0.4, 0, 0),
					"arm-left": Vector3(0, 0.2, 1.3 + sin(t * 21.0) * 0.2),
					"arm-right": Vector3(0, 1.15 + sin(t * 15.0) * 0.25, -0.25),
					"leg-left": Vector3(-1.45 + sin(t * 19.0) * 0.3, 0, 0.35),
					"leg-right": Vector3(-0.65 - sin(t * 19.0) * 0.3, 0, -0.2),
				}
			if v == 2:
				return {
					"torso": Vector3(-0.38, 0, sin(t * 11.0) * 0.16),
					"head": Vector3(0.45, 0, 0),
					"arm-left": Vector3(0, sin(t * 13.0) * 0.9, 0.65 + cos(t * 13.0) * 0.75),
					"arm-right": Vector3(0, -sin(t * 13.0 + 1.6) * 0.9, -0.65 - cos(t * 13.0 + 1.6) * 0.75),
					"leg-left": Vector3(-1.0 + sin(t * 23.0) * 0.6, 0, 0.3),
					"leg-right": Vector3(-1.0 - sin(t * 23.0) * 0.6, 0, -0.3),
				}
			return {
				"torso": Vector3(-0.2 + sin(t * 17.0) * 0.07, 0, sin(t * 9.0) * 0.1),
				"head": Vector3(0.35 + sin(t * 23.0) * 0.05, 0, 0),
				"arm-left": Vector3(0, sin(t * 13.0) * 0.3, 1.3 + sin(t * 21.0) * 0.22),
				"arm-right": Vector3(0, sin(t * 15.0) * 0.3, -1.3 - sin(t * 21.0 + 2.1) * 0.22),
				"leg-left": Vector3(-1.15 + sin(t * 19.0) * 0.5, 0, 0.22),
				"leg-right": Vector3(-1.15 - sin(t * 19.0) * 0.5, 0, -0.22),
			}
		"dizzy":
			# 撞到雪人：一屁股坐在地上，頭轉圈圈
			return {
				"torso": Vector3(0.05, 0, sin(t * 6.0) * 0.1),
				"head": Vector3(cos(t * 6.0) * 0.16, 0, sin(t * 6.0) * 0.22),
				"arm-left": Vector3(0, 0.25, -1.05),
				"arm-right": Vector3(0, -0.25, 1.05),
				"leg-left": Vector3(-1.5, 0.3, 0),
				"leg-right": Vector3(-1.5, -0.3, 0),
			}
		"tired":
			# 追不上了：坐著喘氣，肩膀一上一下
			var puff := sin(t * 7.0)
			return {
				"torso": Vector3(0.22 + puff * 0.06, 0, 0),
				"head": Vector3(0.18 - puff * 0.08, 0, 0),
				"arm-left": Vector3(0, 0.5, -0.95 + puff * 0.06),
				"arm-right": Vector3(0, -0.5, 0.95 - puff * 0.06),
				"leg-left": Vector3(-1.5, 0.35, 0),
				"leg-right": Vector3(-1.5, -0.35, 0),
			}
		"sunk":
			# 泡在冰洞裡發抖。三種：兩手扒著冰面、抱胸、兩手往前抓著洞緣
			var sh := sin(t * 55.0) * 0.07
			if v == 1:
				return {
					"torso": Vector3(0.1, 0, sh * 0.5),
					"head": Vector3(-0.05, 0, sin(t * 47.0) * 0.06),
					"arm-left": Vector3(0.3, -1.45, 0.45 + sh),
					"arm-right": Vector3(0.3, 1.45, -0.45 + sh),
				}
			if v == 2:
				return {
					"torso": Vector3(0.16, 0, sh * 0.3),
					"head": Vector3(-0.22, 0, sin(t * 47.0) * 0.05),
					"arm-left": Vector3(0, -1.2, -0.08 + sh),
					"arm-right": Vector3(0, 1.2, 0.08 + sh),
				}
			return {
				"torso": Vector3(0, 0, sh * 0.3),
				"head": Vector3(-0.12, 0, sin(t * 47.0) * 0.05),
				"arm-left": Vector3(0, -0.5, 0.22 + sh),
				"arm-right": Vector3(0, 0.5, -0.22 + sh),
			}
		"pile":
			# 倒栽在雪堆裡：只剩兩條腿在外面亂踢
			return {
				"leg-left": Vector3(sin(t * 11.0) * 0.75, 0, 0.25),
				"leg-right": Vector3(-sin(t * 11.0) * 0.75, 0, -0.25),
				"arm-left": Vector3(0, 0, 1.2),
				"arm-right": Vector3(0, 0, -1.2),
			}
		"crack":
			# 腳下的薄冰裂開了：僵在原地、兩手亂揮保持平衡
			return {
				"torso": Vector3(0.1, 0, sin(t * 30.0) * 0.12),
				"head": Vector3(0.3, 0, 0),
				"arm-left": Vector3(0, sin(t * 26.0) * 0.6, 0.5 + cos(t * 26.0) * 0.6),
				"arm-right": Vector3(0, -sin(t * 26.0 + 1.6) * 0.6, -0.5 - cos(t * 26.0 + 1.6) * 0.6),
				"leg-left": Vector3(0, 0, 0.3),
				"leg-right": Vector3(0, 0, -0.3),
			}
		"cheer":
			# 同伴抓到家豪了：兩手舉高一跳一跳
			var hop := absf(sin(t * 7.0))
			return {
				"torso": Vector3(-0.05, 0, sin(t * 7.0) * 0.06),
				"arm-left": Vector3(0, 0, 0.9 + hop * 0.35),
				"arm-right": Vector3(0, 0, -0.9 - hop * 0.35),
				"leg-left": Vector3(0, 0, 0.12),
				"leg-right": Vector3(0, 0, -0.12),
			}
		"hold":
			# 抓到家豪：右手往旁邊舉高，拎著他的帽 T；左手叉腰
			var bob := sin(t * 5.0) * 0.05
			return {
				"torso": Vector3(-0.06, 0.0, 0.06),
				"head": Vector3(0, -0.25, 0.06),
				"arm-right": Vector3(0, 0.12, -0.74 + bob * 0.5),
				"arm-left": Vector3(0, -0.25, -1.0),
			}
	return {}

static func pose_mini(rig: Dictionary, pose: Dictionary) -> void:
	var sk: Skeleton3D = rig.skel
	for bone in rig.bones:
		var bi: int = rig.bones[bone]
		sk.set_bone_pose_rotation(bi, Quaternion.from_euler(pose.get(bone, Vector3.ZERO)))
		sk.set_bone_pose_position(bi, sk.get_bone_rest(bi).origin)

## 某根骨頭上的一個點在世界上的位置
static func mini_point(rig: Dictionary, bone: String, local: Vector3) -> Vector3:
	var sk: Skeleton3D = rig.skel
	return sk.global_transform * (sk.get_bone_global_pose(int(rig.bones[bone])) * local)

# ---- 以下是戰局裡怎麼用這些小人

## 共用程式照 _enemy_specs() 生出模型之後：換造型、設定哪些動畫要循環
func _setup_mini(f: Fighter, _i: int) -> void:
	var id := f.name if LOOKS.has(f.name) else ("守衛" if f.get_meta("guard", false) else "工人")
	var rig := style_mini(f.node, LOOKS[id], id)
	if rig.is_empty():
		return
	rig.unit = (rig.skel as Skeleton3D).global_transform.basis.get_scale().y   # 模型的 1 單位是幾公尺
	_rigs[f] = rig
	if f.anim:
		for a in ["idle", "walk", "sprint"]:
			if f.anim.has_animation(a):
				f.anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR

## 共用程式用農夫模型的動畫名字（Idle、Run…）：換成小人的動畫
const ANIM_MAP := {"Idle": "idle", "Run": "sprint", "Walk": "walk", "Death": "die", "HitRecieve": "fall",
	"Interact": "holding-right", "Wave": "emote-yes"}

func anim(f: Fighter, name: String, speed := 1.0) -> void:
	if not _rigs.has(f):
		super(f, name, speed)
		return
	var n: String = ANIM_MAP.get(name, name)
	if f.anim == null or not f.anim.has_animation(n):
		return
	if f.anim.current_animation != n or not f.anim.is_playing():
		f.anim.play(n, 0.12, speed)

## 這個人現在該擺哪個姿勢（""＝播模型自己的動畫）和哪個表情（""＝模型自己的臉；手繪的只有嚇到、暈、凍僵）
func _mini_state(f: Fighter) -> Array:
	var caught: bool = bird.state == "lifted" or bird.data.get("held", false)
	if f == _catcher and caught:
		return ["hold", "eyes"]
	if f.data.get("pile") != null:
		return ["pile", ""]
	if f.data.get("sunk", false):
		return ["sunk", "frozen"]
	if caught and f.alive():
		if f.state == "kslide" and not _catch_cut.is_empty():
			return ["slide", "shock"]
		return ["cheer", "eyes"]
	if not f.alive():
		return ["dizzy", "dizzy"]
	match f.state:
		"crack":
			return ["crack", "shock"]
		"kslide", "slip":
			if phase == Phase.ENDED:
				return ["dizzy", "dizzy"]      # 過關時還在滑的人：坐下來發暈（不要斜斜地定格在半空）
			return ["slide", "shock"]
		"stunned":
			return ["dizzy", "dizzy"]
		"giveup":
			return ["tired", "eyes"]
	return ["", "eyes"]

## 共用的補間（battle_base 的 _process 每一畫面呼叫）只把角色節點的位置、朝向換成「上一步和這一步之間」，
## 可是這個模式的姿勢（滑倒時面朝滑行方向躺著滑、被拎在工人手上、泡在洞裡、疊成一堆…）是 _level_visuals() 在物理那一步擺的。
## 兩邊輪流寫同一個節點：滑倒的人一格面向滑行方向、一格面向原本走的方向（差半圈），家豪一格在手上、一格在地上，
## 慢動作或畫面比戰局快（一格沒有算到戰局）的時候就輪流出現，看起來像殘影。
## 這裡改成：先把每個人換到補間後的位置，用這個位置把整套姿勢（_apply_visuals）重擺一次，再換回原本的值。
## 一格只有一份結果；戰局的資料換回來一模一樣，結果照樣可以重演。
func _interpolate_visuals() -> void:
	if not interpolate_visuals or phase == Phase.PREPARE:
		return
	var a := clampf(_acc / SIM_DT, 0.0, 1.0)
	var keep: Array = []
	for f in all_fighters():
		var prev: Variant = _vis_prev.get(f)
		if prev == null:
			continue
		var cur: Vector3 = f.pos + Vector3(0, f.air, 0)
		var from: Vector3 = prev[0]
		if from.distance_squared_to(cur) > 9.0:
			continue          # 一步移動超過 3 公尺＝瞬間移動，不補間（跟共用的一樣）
		keep.append([f, f.pos, f.yaw])
		f.pos = from.lerp(cur, a) - Vector3(0, f.air, 0)
		f.yaw = lerp_angle(float(prev[1]), f.yaw, a)
	_apply_visuals()
	for k in keep:
		(k[0] as Fighter).pos = k[1]
		(k[0] as Fighter).yaw = k[2]

## 姿勢：滑倒、坐著、泡冰洞、倒栽、拎家豪用程式擺；其他播模型的動畫。表情跟著狀態換。
func _level_visuals() -> void:
	super()
	var vcam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for f in enemies:
		var rig = _rigs.get(f)
		if rig == null:
			continue
		var st := _mini_state(f)
		var kind: String = st[0]
		var u: float = rig.unit
		if _finale_t >= 0.0 and f.data.has("fin") and _bump_visual(f, rig, vcam):
			continue
		_set_face(rig, st[1])
		var hat = f.data.get("snow_hat")
		var has_snow: bool = hat != null and is_instance_valid(hat)
		if rig.hat:
			_hat_pose(f, rig, has_snow)
		_chip_fx(f, f.alive() and f.state == "kslide" and phase == Phase.RUNNING)
		if kind == "":
			if f.anim and not f.anim.is_playing() and f.anim.current_animation != "":
				f.anim.play()      # 從程式擺的姿勢回到模型的動畫
			_update_stars(f, false)
			continue
		if f.anim and f.anim.is_playing():
			f.anim.pause()
		var idx := enemies.find(f)
		var variant := idx % 3
		if kind == "slide":
			variant = (idx + (1 if f.data.get("hit_by") != null else 0)) % 3     # 撞人的和被撞的姿勢不一樣
		var pose := mini_pose(kind, _clock, variant)
		if kind == "sunk":
			for o in enemies:
				if o != f and o.data.get("sunk", false) and flat_dist(o.pos, f.pos) < 2.4:
					# 同一個洞泡兩個：靠同伴的那隻手垂在水裡，不要插進對方身體（照現在面對的方向算哪一隻）
					var loc: Vector3 = Basis(Vector3.UP, f.yaw).inverse() * (o.pos - f.pos)
					var arm := "arm-left" if loc.x > 0.0 else "arm-right"
					pose[arm] = Vector3(0, 0, 1.3 if arm == "arm-right" else -1.3)
		var yaw: float = f.yaw
		match kind:
			"slide":
				# 腳朝前、屁股著地滑出去（看的是滑行方向，不是他原本面對的方向）
				var sd: Vector3 = f.data.get("sdir", Vector3(sin(f.yaw), 0, cos(f.yaw)))
				yaw = atan2(sd.x, sd.z)
				f.data.vis_yaw = yaw
				f.node.global_position = f.pos + Vector3(0, f.air - 0.07 * u, 0)
				f.node.rotation = Vector3(-0.4, yaw, sin(_clock * 16.0) * 0.12)
			"dizzy", "tired":
				if kind == "dizzy":
					yaw = float(f.data.get("vis_yaw", f.yaw))
				f.node.global_position = f.pos + Vector3(0, f.air - 0.12 * u, 0)
				f.node.rotation = Vector3(-0.08, yaw, 0.0)
			"sunk":
				f.node.global_position += Vector3(sin(_clock * 63.0) * 0.03, 0, 0)   # 凍得發抖
			"cheer":
				# 同伴抓到家豪：站直、面向家豪跳（滑到一半的人也站起來，不要斜斜地定格）
				f.node.global_position = f.pos + Vector3(0, f.air + absf(sin(_clock * 7.0)) * 0.25, 0)
				f.node.rotation = Vector3(0, _yaw_to(f.pos, bird.pos), 0)
			"pile":
				f.node.global_position = (f.data.pile as Vector3) + Vector3(0, 0.42 * u, 0)
				f.node.rotation = Vector3(PI, f.yaw, sin(_clock * 11.0) * 0.08)
		# 頭轉向鏡頭、抬頭看鏡頭（帽簷才不會把表情蓋住；鏡頭在高處時特別需要）
		if vcam and kind in ["slide", "dizzy", "tired", "sunk", "hold", "cheer", "crack"]:
			var to_cam: Vector3 = f.node.global_basis.orthonormalized().inverse() * (vcam.global_position - head_pos(f))
			var look := clampf(atan2(to_cam.x, to_cam.z), -1.1, 1.1) * 0.85
			var up_a := clampf(atan2(to_cam.y, Vector2(to_cam.x, to_cam.z).length()), -0.2, 0.75) * 0.75
			var h: Vector3 = pose.get("head", Vector3.ZERO)
			var tor: Vector3 = pose.get("torso", Vector3.ZERO)
			pose["head"] = Vector3(-up_a - tor.x, h.y + look, h.z)
		pose_mini(rig, pose)
		_update_stars(f, f.alive() and f.state == "stunned" and phase != Phase.ENDED)
	_separate_pairs(vcam)
	_bird_visuals(vcam)

func _set_face(rig: Dictionary, kind: String) -> void:
	var face: MeshInstance3D = rig.face
	face.visible = kind != ""
	if rig.face0:
		(rig.face0 as Node3D).visible = kind == "eyes"      # 模型自己的嘴：只配「只有眼睛」的那一張；其他表情自己有嘴
	if kind == "" or rig.face_kind == kind:
		return
	rig.face_kind = kind
	(rig.face_mat as StandardMaterial3D).albedo_texture = face_texture(kind)

## 滑行時腳邊噴出來的冰屑（小碎冰，照遊戲時間飛：慢動作、截圖都對得上）
func _chip_fx(f: Fighter, on: bool) -> void:
	if not on or silent or not world.on_ice(f.pos.x, f.pos.z):
		return
	var last: float = f.data.get("chip_t", -1.0)
	if _clock - last < 0.035:
		return
	f.data.chip_t = _clock
	if _chip_mesh == null:
		_chip_mesh = prop_mesh("fx_shard")
		_chip_mat = _fx_mat("ice")
		_chip_rng.seed = 20261113
	var sd: Vector3 = f.data.get("sdir", Vector3.FORWARD)
	var side := sd.cross(Vector3.UP)
	for k in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = _chip_mesh
		mi.material_override = _chip_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx_root.add_child(mi)
		mi.global_position = f.pos + sd * 0.5 + side * _chip_rng.randf_range(-0.5, 0.5) + Vector3(0, 0.08, 0)
		mi.rotation = Vector3(_chip_rng.randf() * TAU, _chip_rng.randf() * TAU, _chip_rng.randf() * TAU)
		mi.scale = Vector3.ONE * _chip_rng.randf_range(0.4, 0.8)
		var vel := sd * _chip_rng.randf_range(0.5, 2.5) + side * _chip_rng.randf_range(-2.6, 2.6) + Vector3(0, _chip_rng.randf_range(2.2, 4.6), 0)
		_chip_list.append({"node": mi, "vel": vel, "t": 0.0, "life": 0.6})

var _chip_mesh: Mesh
var _chip_mat: StandardMaterial3D
var _chip_rng := RandomNumberGenerator.new()
var _chip_list: Array = []

func _tick_chips(dt: float) -> void:
	for i in range(_chip_list.size() - 1, -1, -1):
		var c: Dictionary = _chip_list[i]
		var n = c.node
		c.t += dt
		if not is_instance_valid(n) or c.t > float(c.life):
			if is_instance_valid(n):
				n.queue_free()
			_chip_list.remove_at(i)
			continue
		if c.get("ring", false):
			# 水環：往外擴、慢慢淡掉
			var k := float(c.t) / float(c.life)
			(n as Node3D).scale = Vector3(0.6 + k * 1.5, 1.0, 0.6 + k * 1.5)
			(n as GeometryInstance3D).transparency = clampf(k * 1.1, 0.0, 1.0)
			continue
		c.vel += Vector3(0, -13.0, 0) * dt
		(n as Node3D).position += (c.vel as Vector3) * dt
		if c.get("star", false):
			var vc := get_viewport().get_camera_3d() if is_inside_tree() else null
			if vc:
				(n as Node3D).global_basis = (vc.global_basis * Basis(Vector3.BACK, float(c.t) * 9.0)).scaled(Vector3.ONE * 1.3)
			continue
		if c.get("drop", false):
			continue        # 水珠不轉、不縮
		(n as Node3D).rotate_x(dt * 9.0)
		(n as Node3D).scale *= 1.0 - dt * 1.2

## 頭頂（不含帽子）：照頭骨算，坐下、後仰、倒栽都跟得上
func head_pos(f: Fighter) -> Vector3:
	var rig = _rigs.get(f)
	if rig == null:
		return f.pos + Vector3(0, HAT_Y - 0.42 + f.air, 0)
	return mini_point(rig, "head", Vector3(0, 0.3, 0))

## 帽頂上方（跳字、星星放這裡，不會蓋到臉）
func top_pos(f: Fighter) -> Vector3:
	var rig = _rigs.get(f)
	if rig == null:
		return f.pos + Vector3(0, 3.0 + f.air, 0)
	var p := mini_point(rig, "head", Vector3(0, 0.16, 0))
	return p + Vector3(0, 0.36 * float(rig.unit) + (0.75 if f.data.get("snow_hat") != null else 0.0), 0)

## 右手掌心（拎家豪用）
func hand_pos(f: Fighter):
	var rig = _rigs.get(f)
	if rig == null:
		return null
	return mini_point(rig, "arm-right", HAND_AT)

## 泡在冰水裡：帽頂、肩膀結一層霜（衣服顏色還看得出來是誰）
func _set_frost(f: Fighter, on: bool) -> void:
	var rig = _rigs.get(f)
	if rig == null:
		return
	for m in rig.mats:
		(m as ShaderMaterial).set_shader_parameter("frost", 0.6 if on else 0.0)

## 雪人的頭扣在工人頭上：放大到蓋得住整個頭頂，跟著頭一起歪
func _wear_snow_head(f: Fighter, hat: Node3D) -> void:
	var rig = _rigs.get(f)
	if rig == null:
		hat.global_position = head_pos(f) + Vector3(0, 0.3, 0)
		return
	var sk: Skeleton3D = rig.skel
	var hx: Transform3D = sk.global_transform * sk.get_bone_global_pose(int(rig.bones["head"]))
	var b := hx.basis.orthonormalized()
	hat.global_transform = Transform3D(b.scaled(Vector3.ONE * SNOW_HEAD_K), hx.origin + b.y * (0.33 * float(rig.unit)))

const SNOW_HEAD_K := 1.9      # 雪人頭戴在大頭小人頭上要放大（不然像一顆小雪球）
var _sep_clock := 0.0
const PAIR_HALF := 0.74       # 同一個洞泡兩個人：各往左右讓開多少
const TRIO_HALF := 1.0        # 三個人泡一個洞：前面兩個各往左右讓開多少
const TRIO_CAM_H := 2.3       # 三個人的特寫：鏡頭比平常高多少
const PAIR_GAP := 1.7         # 兩個人在畫面上至少隔這麼遠（不然兩個大頭會疊成一個）
const PAIR_GAP_SLIDE := 3.0   # 兩個人一起往後躺著滑：隔更開

## 小人的暗面補光：亮度跟著場景的環境光，色調只跟四成（早晨、夕陽、藍色黃昏都融得進去，但膚色不會變灰）
func _update_mini_light() -> void:
	var a := Color(0.62, 0.7, 0.85)
	var env_node := get_node_or_null("../WorldEnvironment") as WorldEnvironment
	if env_node and env_node.environment:
		a = env_node.environment.ambient_light_color * env_node.environment.ambient_light_energy
	var l := a.get_luminance()
	var t := Color(l, l, l).lerp(a, 0.4) * 0.62
	for f in _rigs:
		for m in _rigs[f].mats:
			(m as ShaderMaterial).set_shader_parameter("amb", Vector3(t.r + 0.05, t.g + 0.05, t.b + 0.05))

## 兩個人疊在一起時（一起滑出去、撞在一起、圍著家豪），畫面上往鏡頭的左右各讓開一點。
## 只動模型，不動戰局裡的位置（玩法不變）。
func _separate_pairs(vcam: Camera3D) -> void:
	var want := {}
	if vcam:
		var cr := vcam.global_basis.x
		cr.y = 0.0
		cr = cr.normalized() if cr.length() > 0.01 else Vector3.RIGHT
		for i in enemies.size():
			for j in range(i + 1, enemies.size()):
				var a: Fighter = enemies[i]
				var b: Fighter = enemies[j]
				if a.data.get("sunk", false) or b.data.get("sunk", false) or a.data.get("pile") != null or b.data.get("pile") != null:
					continue
				var d: Vector3 = b.pos - a.pos
				d.y = 0.0
				var gap := PAIR_GAP_SLIDE if (a.state == "kslide" and b.state == "kslide") else PAIR_GAP
				if d.length() > gap:
					continue
				var s := d.dot(cr)
				var push := (gap - absf(s)) * 0.5
				var sgn := 1.0 if s >= 0.0 else -1.0
				want[a] = (want.get(a, Vector3.ZERO) as Vector3) - cr * push * sgn
				want[b] = (want.get(b, Vector3.ZERO) as Vector3) + cr * push * sgn
	var sdt := clampf(_clock - _sep_clock, 0.0, 1.0)
	_sep_clock = _clock
	var ease := 1.0 - exp(-18.0 * sdt)
	for f in enemies:
		var cur: Vector3 = f.data.get("vis_off", Vector3.ZERO)
		var snap: bool = f.data.get("vis_snap", false) or f.data.get("sunk", false) or f.data.get("pile") != null
		cur = cur.lerp(want.get(f, Vector3.ZERO), 1.0 if snap else ease)
		f.data.erase("vis_snap")
		f.data.vis_off = cur
		if cur.length() > 0.01:
			f.node.global_position += cur

# ---------------------------------------------------------------- Blender 做的小零件：香蕉皮、星星、碎冰、水滴

const PROP_DIR := "res://levels/ice/assets/blender/"
static var _prop_cache := {}
static var _fx_mats := {}

static func prop_mesh(name: String) -> Mesh:
	if not _prop_cache.has(name):
		var m: Mesh = null
		var ps := load(PROP_DIR + name + ".glb") as PackedScene
		if ps:
			var n := ps.instantiate()
			var mis := n.find_children("*", "MeshInstance3D", true, false)
			if not mis.is_empty():
				m = (mis[0] as MeshInstance3D).mesh
			n.free()
		_prop_cache[name] = m
	return _prop_cache[name]

static func _fx_mat(kind: String) -> StandardMaterial3D:
	if not _fx_mats.has(kind):
		var m := StandardMaterial3D.new()
		match kind:
			"star":
				m.albedo_color = Color(1.0, 0.82, 0.16)
				m.emission_enabled = true
				m.emission = Color(1.0, 0.72, 0.1)
				m.emission_energy_multiplier = 0.7
				m.roughness = 0.6
			"ice":
				m.albedo_color = Color(0.9, 0.97, 1.0)
				m.emission_enabled = true
				m.emission = Color(0.55, 0.75, 0.95)
				m.emission_energy_multiplier = 0.5
				m.roughness = 0.4
			"drop":
				m.albedo_color = Color(0.86, 0.95, 1.0, 0.9)
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.emission_enabled = true
				m.emission = Color(0.6, 0.8, 1.0)
				m.emission_energy_multiplier = 0.4
				m.roughness = 0.3
		_fx_mats[kind] = m
	return _fx_mats[kind]

## 共用的香蕉皮是幾顆膠囊拼的：放下去之後換成 Blender 做的香蕉皮（只換外觀）
func _style_peels() -> void:
	var bi := skill_index("banana")
	var mesh := prop_mesh("banana_peel")
	if bi < 0 or mesh == null:
		return
	for pl in items[bi].peels:
		var n = pl.node
		if not is_instance_valid(n) or (n as Node).has_meta("styled"):
			continue
		(n as Node).set_meta("styled", true)
		_guard_notice(pl.pos)
		for c in (n as Node).get_children():
			(c as Node3D).visible = false
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.scale = Vector3.ONE * PEEL_K
		mi.position.y = 0.16          # 放在黃色圓盤上面
		for si in mesh.get_surface_count():
			var sm := mesh.surface_get_material(si)
			if sm and String(sm.resource_name).contains("Inside"):
				var ym := (sm as BaseMaterial3D).duplicate() as BaseMaterial3D
				ym.albedo_color = Color("ffe066")
				mi.set_surface_override_material(si, ym)
		(n as Node).add_child(mi)

const PEEL_K := 1.35

## 掉進冰洞的水花：一圈水滴往外噴（共用的是幾顆圓球）
func spawn_splash(p: Vector3) -> void:
	var mesh := prop_mesh("fx_drop")
	if mesh == null or silent:
		super(p)
		return
	var wy: float = world.get("water_y") if world.get("water_y") != null else p.y
	_chip_rng.seed = 77 + int(p.x * 10.0)
	for k in 12:
		var a := k * TAU / 12.0 + _chip_rng.randf() * 0.3
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _fx_mat("drop")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx_root.add_child(mi)
		mi.global_position = Vector3(p.x + cos(a) * 0.6, wy + 0.2, p.z + sin(a) * 0.6)
		var s := _chip_rng.randf_range(0.32, 0.55)
		mi.scale = Vector3(s, s * 0.7, s)
		var out := _chip_rng.randf_range(0.8, 2.0)
		_chip_list.append({"node": mi, "vel": Vector3(cos(a) * out, _chip_rng.randf_range(3.2, 5.2), sin(a) * out), "t": 0.0, "life": 0.7, "drop": true})
	if prop_mesh("rescue/fx_ring"):
		var ring := MeshInstance3D.new()
		ring.mesh = prop_mesh("rescue/fx_ring")
		ring.material_override = _fx_mat("drop")
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx_root.add_child(ring)
		ring.global_position = Vector3(p.x, wy + 0.05, p.z)
		_chip_list.append({"node": ring, "vel": Vector3.ZERO, "t": 0.0, "life": 0.75, "ring": true})

# ---------------------------------------------------------------- 瞄準：落點標記（取代準心和共用的瞄準圈）

var _aim_mark: Node3D
var _aim_ring: MeshInstance3D
var _aim_peel: MeshInstance3D
var _aim_gray: StandardMaterial3D
var _aim_on_route := false
var _aim_ends: Array = []

## 準備階段拿著香蕉皮：瞄到的地面上浮著一片香蕉皮＋一個圈。
## 綠圈＝丟在這裡有人會踩到；白圈＝放得下但沒人會經過；灰色＝這裡放不了
func _update_aim_marker(cut: bool) -> void:
	if _aim_mark == null:
		_aim_mark = Node3D.new()
		world.add_child(_aim_mark)
		for kind in ["ring", "dot"]:
			var mi := MeshInstance3D.new()
			mi.mesh = prop_mesh("rescue/aim_ring" if kind == "ring" else "rescue/fx_ring")
			var rm := StandardMaterial3D.new()
			rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			rm.disable_fog = true
			rm.albedo_color = Color("3ddc6a") if kind == "ring" else Color(1, 1, 1)
			mi.material_override = rm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_aim_mark.add_child(mi)
			if kind == "ring":
				_aim_ring = mi
			else:
				_aim_dot = mi
		_aim_peel = MeshInstance3D.new()
		_aim_peel.mesh = prop_mesh("banana_peel")
		_aim_peel.scale = Vector3.ONE * PEEL_K
		_aim_peel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_aim_peel.transparency = 0.4            # 半透明：還沒放下去
		_aim_mark.add_child(_aim_peel)
		_aim_feed = MeshInstance3D.new()
		_aim_feed.mesh = prop_mesh("rescue/feed_sack")
		_aim_feed.scale = Vector3.ONE * 1.5
		_aim_feed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_aim_feed.transparency = 0.4
		_aim_mark.add_child(_aim_feed)
	# 手上還有香蕉皮才有準星；用完就整個收掉
	var is_feed: bool = not items.is_empty() and items[selected].id == "bait"
	var has: bool = not items.is_empty() and items[selected].id in ["banana", "bait"] and charges[selected] != 0
	var holding: bool = has and phase != Phase.ENDED and not cut and not defeat_shown and aim_point != null and not _demo_playing
	_aim_mark.visible = holding
	if _preview:
		_preview.visible = false          # 共用的瞄準圈是程式拼的圓環：這個模式一律用下面的模型標記
	if crosshair and (holding or not has or _demo_playing):
		crosshair.visible = false
	if not holding:
		return
	# 平常只有一個小圓圈；對到紅線上（丟在這裡有人會踩到）才出現綠圈＋半透明的香蕉皮
	var ok: bool = aim_error == ""
	var snap: bool = ok and (_aim_on_route or is_feed)      # 飼料：放得下就是綠圈（黃線已經當場彎給你看）
	_aim_ring.visible = snap
	_aim_peel.visible = snap and not is_feed
	_aim_feed.visible = snap and is_feed
	_aim_feed.position.y = 0.2 + sin(_clock * 4.0) * 0.06
	_aim_dot.visible = not snap
	(_aim_dot.material_override as StandardMaterial3D).albedo_color = Color(1, 1, 1) if ok else Color("9aa3ad")
	_aim_mark.global_position = (aim_point as Vector3) + Vector3(0, 0.07, 0)
	var pulse := 1.0 + sin(_clock * 6.0) * 0.04
	_aim_ring.scale = Vector3(pulse, 1.0, pulse)
	_aim_ring.rotation.y = _clock * 0.8
	var kd := maxf(0.34, 9.0 * _px(aim_point))
	_aim_dot.scale = Vector3(kd, 1.0, kd)
	_aim_peel.position.y = 0.3 + sin(_clock * 4.0) * 0.07
	_aim_peel.rotation.y = _clock * 1.2

var _aim_dot: MeshInstance3D
var _aim_feed: MeshInstance3D

# ---------------------------------------------------------------- 半透明的分身（第 3 關：示範、看時機）

var _demo_playing := false
var _demo_peel: MeshInstance3D
static var _ghost_sh: Shader

static func _ghost_shader() -> Shader:
	# 分身＝實心的淺色剪影（帽子保留原本的顏色），外面一圈深色的框
	if _ghost_sh == null:
		_ghost_sh = Shader.new()
		_ghost_sh.code = """
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform float whiten = 0.62;
void fragment() {
	vec3 c = COLOR.rgb;
	c = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
	ALBEDO = mix(c, vec3(0.93, 0.96, 1.0), whiten);
}
"""
		_ghost_edge = Shader.new()
		_ghost_edge.code = """
shader_type spatial;
render_mode unshaded, cull_front, fog_disabled;
uniform float grow = 0.016;
void vertex() {
	VERTEX += NORMAL * grow;
}
void fragment() {
	ALBEDO = vec3(0.07, 0.045, 0.04);
}
"""
	return _ghost_sh

static var _ghost_edge: Shader


## 某個工人的分身：整個模型複製一份，換成半透明的材質
func _ghost(f: Fighter) -> Dictionary:
	if _ghosts.has(f):
		return _ghosts[f]
	var rig0 = _rigs.get(f)
	if rig0 == null:
		return {}
	var n := f.node.duplicate() as Node3D
	world.add_child(n)
	var sk := n.find_child("Skeleton3D", true, false) as Skeleton3D
	var bones := {}
	for b in sk.get_bone_count():
		bones[sk.get_bone_name(b)] = b
	var body_sh := _ghost_shader()
	var edge := ShaderMaterial.new()
	edge.shader = _ghost_edge
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		mi.visible = true
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if String(mi.name) == "FaceDecal":
			mi.visible = false          # 手繪表情的貼片：分身不用
		else:
			var mat := ShaderMaterial.new()
			mat.shader = body_sh
			mat.set_shader_parameter("whiten", 0.08 if String(mi.name) == "Hat" else (0.0 if String(mi.name) == "Face0" else 0.4))
			if String(mi.name) != "Face0":
				mat.next_pass = edge
			mi.material_override = mat
	n.visible = false
	var g := {"node": n, "rig": {"skel": sk, "bones": bones}, "ap": n.find_child("AnimationPlayer", true, false), "unit": float(rig0.unit)}
	_ghosts[f] = g
	return g

func _show_ghost(f: Fighter, pos: Vector3, yaw: float, mode: String) -> void:
	var g := _ghost(f)
	if g.is_empty():
		return
	_ghost_used[f] = true
	var n: Node3D = g.node
	n.visible = true
	var ap: AnimationPlayer = g.ap
	if mode == "slide":
		if ap and ap.is_playing():
			ap.pause()
		pose_mini(g.rig, mini_pose("slide", _clock))
		n.global_position = ground(pos) + Vector3(0, -0.07 * float(g.unit), 0)
		n.rotation = Vector3(-0.4, yaw, 0)
	else:
		if ap and (ap.current_animation != "sprint" or not ap.is_playing()):
			ap.play("sprint")
		n.global_position = ground(pos)
		n.rotation = Vector3(0, yaw, 0)

# ---------------------------------------------------------------- 特寫鏡頭：不被擋住、不把家豪切一半

## 從 cam 看不看得到家豪：中間不能有別人的大頭、站著的雪人、樹和小屋
func _sees_bird(cam: Vector3) -> bool:
	for h in ([1.0, 1.6] if _soft_cam else [0.5, 1.0, 1.6]):
		if _blocked(cam, bird.pos + Vector3(0, float(h) + bird.air, 0), false):
			return false
	return true

var _block_why := ""
var _soft_cam := false         # true＝寬鬆：障礙物在畫面邊上沒關係，只要鏡頭到主角中間沒東西擋
func _blocked(cam: Vector3, tgt: Vector3, near_ok: bool) -> bool:
	_block_why = ""
	var ab := tgt - cam
	var l2 := ab.length_squared()
	if l2 < 0.01:
		return false
	var balls: Array = []
	for e in enemies:
		var c: Vector3 = e.pos + Vector3(0, 1.0 if e.data.get("sunk", false) else 1.9, 0)
		if e.data.get("pile") != null:
			c = (e.data.pile as Vector3) + Vector3(0, 1.0, 0)
		balls.append([c, 1.0 if e.data.get("sunk", false) else 1.2])
	for sn in world.get("snowman_nodes"):
		if (sn.node as Node3D).visible and absf((sn.node as Node3D).rotation.z) < 0.5:
			balls.append([(sn.pos as Vector3) + Vector3(0, 1.1, 0), 0.8 if _soft_cam else 1.0])
	for b in balls:
		var c2: Vector3 = b[0]
		if near_ok and c2.distance_to(tgt) < float(b[1]) + 0.2:
			continue                    # 拍的就是這個人：他自己不算擋
		var t := clampf((c2 - cam).dot(ab) / l2, 0.0, 1.0)
		if (cam + ab * t).distance_to(c2) < float(b[1]):
			_block_why = "ball %s" % c2
			return true
	# 場上的擺設（冰晶、樹、小屋…）：鏡頭不能塞在裡面，鏡頭到目標之間也不能穿過它
	var near_tgt := cam.lerp(tgt, 0.88)
	for bx in _prop_boxes():
		if (bx as AABB).grow(0.8 if _soft_cam else 2.0).has_point(cam) or (bx as AABB).intersects_segment(cam, near_tgt):
			_block_why = "box %s" % bx
			return true
	# 樹、小屋、雪人（場地的障礙物是圓柱）
	for ob in world.obstacles:
		var r := float(ob[1])
		if r <= 0.0:
			continue
		var oc := Vector3((ob[0] as Vector2).x, 0, (ob[0] as Vector2).y)
		var flat := Vector3(ab.x, 0, ab.z)
		var fl2 := flat.length_squared()
		if fl2 < 0.01:
			continue
		# 鏡頭本身離障礙物至少 3 公尺（松樹的枝葉比樹幹寬很多，貼太近半個畫面都是樹）
		if flat_dist(cam, oc) < r + (1.0 if _soft_cam else 3.0) and cam.y - ground(oc).y < 7.0:
			_block_why = "near obstacle %s" % oc
			return true
		# 大的障礙物（松樹、小屋）在鏡頭和主角之間的近景、而且在畫面裡：也不行（會蓋掉畫面的一大塊）
		if r > 0.65 and not _soft_cam:
			var fwd := flat / sqrt(fl2)
			var rel := Vector3(oc.x - cam.x, 0, oc.z - cam.z)
			var depth := rel.dot(fwd)
			if depth > 0.5 and depth < minf(7.5, sqrt(fl2) - 1.0) and ((rel - fwd * depth).length() - (r + 1.6)) / depth < 0.95 \
					and cam.y - ground(oc).y < 5.5:
				_block_why = "foreground obstacle %s" % oc
				return true
		# 鏡頭到主角的連線也要離障礙物遠一點（從它上面越過去可以；主角身邊的不算）
		var t2 := clampf((oc - Vector3(cam.x, 0, cam.z)).dot(flat) / fl2, 0.0, 1.0)
		var hit := cam + ab * t2
		if t2 > 0.0 and t2 < 0.85 and flat_dist(hit, oc) < r + (0.4 if _soft_cam else 1.9) and hit.y - ground(oc).y < (2.3 if _soft_cam else 5.5):
			_block_why = "obstacle %s" % oc
			return true
	return false

## 鏡頭前面夠不夠空：往 look 看過去的那半邊，r 公尺內不能有別人的頭（不然畫面被一顆大頭佔掉一半）
func _cam_clear(cam: Vector3, look: Vector3, r: float) -> bool:
	var fwd := (look - cam).normalized()
	for e in enemies:
		var c: Vector3 = e.pos + Vector3(0, 0.9 if e.data.get("sunk", false) else 1.9, 0)
		var v := c - cam
		var depth := v.dot(fwd)
		if depth < 0.3:
			continue                                  # 在鏡頭後面
		var lateral := (v - fwd * depth).length()
		if (lateral - 1.4) / depth > 1.05:
			continue                                  # 在畫面外（頭的半徑也算進去）
		if flat_dist(c, cam) < r:
			return false
	return true

## 家豪在這個鏡頭裡是不是「只露一半」（一部分在畫面裡、一部分被畫面邊切掉）
func _bird_half_cut() -> bool:
	if _cut_cam == null or not is_inside_tree():
		return false
	var size := get_viewport().get_visible_rect().size
	var c: Vector3 = bird.pos + Vector3(0, 1.15 + bird.air, 0)
	var right := _cut_cam.global_basis.x * 1.05
	var inside := 0
	var total := 0
	for p in [c, c + right, c - right, c + Vector3(0, 1.3, 0), c - Vector3(0, 1.1, 0)]:
		total += 1
		if _cut_cam.is_position_behind(p):
			continue
		var s := _cut_cam.unproject_position(p)
		if s.x > 6.0 and s.x < size.x - 6.0 and s.y > 6.0 and s.y < size.y - 6.0:
			inside += 1
	return inside > 0 and inside < total

## 切特寫，但先挑角度：繞著目標轉幾個角度試，挑第一個「看得到目標、家豪沒被切一半」的。
## need_bird＝家豪一定要完整入鏡
func _cut_smart(target: Vector3, offset: Vector3, sec: float, need_bird := false, angles := [0.0, 0.4, -0.4, 0.8, -0.8, 1.3, -1.3]) -> void:
	if silent or _cut_cam == null or not is_inside_tree():
		_cut_to(target, offset, sec)
		return
	var pick: Vector3 = offset
	var found := false
	for mode in [[0.0, false], [0.0, true], [2.4, false], [2.4, true]]:
		var up_more: float = mode[0]
		_soft_cam = mode[1]
		for a in angles:
			if found:
				break
			# 被擋到：先換角度（換另一側），都不行再把鏡頭拉高
			var off: Vector3 = offset.rotated(Vector3.UP, float(a)) + Vector3(0, float(up_more), 0)
			if _blocked(target + off, target, true):
				continue
			_cut_cam.global_position = target + off
			_cut_cam.look_at(target, Vector3.UP)
			if _bird_half_cut():
				continue
			if need_bird and (_cut_cam.is_position_behind(bird.pos) or not _sees_bird(target + off)):
				continue
			pick = off
			found = true
	_soft_cam = false
	_cut_to(target, pick if found else offset, sec)

## 輸了的晚餐畫面是共用的場景，圍著餐桌的是寫實比例的農夫：換成這一關的 Q 版小人（只換外觀）
var _dinner_done := false
func _recast_dinner() -> void:
	if _dinner_done or defeat_room == null:
		return
	_dinner_done = true
	var seats: Array = []
	for c in defeat_room.get_children():
		if c is Node3D and String(c.get_meta("source", "")).to_lower().contains("farmer"):
			(c as Node3D).visible = false          # 共用場景的寫實農夫全部收起來
			seats.append(c)
	# 這一關出場幾個人就坐幾個（1 個坐後排中間，2 個坐後排兩邊…），空位不坐人
	var plans := {1: [1], 2: [0, 2], 3: [0, 1, 2], 4: [0, 2, 3, 4], 5: [0, 1, 2, 3, 4]}
	var plan: Array = plans.get(mini(enemies.size(), 5), [])
	for i in plan.size():
		if int(plan[i]) >= seats.size():
			break
		var old := seats[int(plan[i])] as Node3D
		var f: Fighter = enemies[i]
		var id: String = f.name if LOOKS.has(f.name) else ("守衛" if f.get_meta("guard", false) else "工人")
		var path := MODEL_GUARD if id == "守衛" else MODEL_WORKER
		var scene := load(path) as PackedScene
		if scene == null:
			continue
		var model := scene.instantiate() as Node3D
		var wrap := Node3D.new()
		wrap.add_child(model)
		wrap.set_meta("source", path)
		model.scale = Vector3.ONE * 2.05
		defeat_room.add_child(wrap)
		# 小人比較矮：後排墊高（像站在長椅上），臉才高過桌面；兩側的往外站一點
		wrap.position = old.position + (Vector3(0, 0.62, -0.15) if absf(old.rotation.y) < 0.1 else Vector3(signf(old.position.x) * 0.25, 0.3, 0.2))
		wrap.rotation = old.rotation
		var rig := style_mini(wrap, LOOKS[id], id)
		if rig.is_empty():
			continue
		var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap:
			ap.pause()
		# 兩手往前伸向烤雞
		pose_mini(rig, {"arm-left": Vector3(0, -1.1, 0.2 + 0.2 * (i % 2)), "arm-right": Vector3(0, 1.1, -0.2 - 0.2 * ((i + 1) % 2)),
			"head": Vector3(0.05, 0, 0.08 * (1 if i % 2 == 0 else -1)), "torso": Vector3(0.1, 0, 0)})
		_set_face(rig, "eyes")
		for m in rig.mats:
			(m as ShaderMaterial).set_shader_parameter("amb", Vector3(0.5, 0.42, 0.34))
	# 盤子配合人數：只留每個人面前的那一份
	var plate_at := [Vector2(-1.2, -0.45), Vector2(0.6, -0.55), Vector2(1.2, -0.45), Vector2(-1.2, 0.45), Vector2(1.2, 0.45)]
	var keep: Array = []
	for i in plan.size():
		if int(plan[i]) < plate_at.size():
			keep.append(plate_at[int(plan[i])])
	# 桌子、木桶、木箱、壁燈：共用場景是方塊拼的，換成模型（只換外觀）
	var swaps: Array = []
	for c in defeat_room.get_children():
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var p := mi.position
		var flat := Vector2(p.x, p.z)
		if p.y > 0.9 and p.y < 1.16 and absf(p.x) < 1.6 and absf(p.z) < 0.8 and flat.length() > 0.75:
			# 盤子、盤子上的菜、杯子
			var mine := false
			for k in keep:
				if flat.distance_to(k) < 0.34:
					mine = true
			mi.visible = mine
		elif mi.mesh is BoxMesh and p.y > 0.3 and p.y < 1.0 and absf(p.x) < 1.7 and absf(p.z) < 0.7:
			mi.visible = false                   # 桌面、桌腳、桌巾
		elif mi.mesh is CylinderMesh and p.distance_to(Vector3(-4.7, 0.5, -2.4)) < 0.1:
			mi.visible = false
			swaps.append(["res://levels/ice/assets/kenney_survival/barrel.glb", Vector3(-4.3, 0, -2.3), 1.15, 0.4])
		elif p.distance_to(Vector3(4.6, 0.28, -1.8)) < 0.1 or (mi.mesh is SphereMesh and p.y < 0.8 and p.x > 4.0):
			mi.visible = false                   # 蘋果箱和上面的紅球
		elif p.distance_to(Vector3(2.0, 2.7, -2.85)) < 0.2:
			mi.visible = false                   # 牆上的方塊燈（一顆黃色圓球，看不出是什麼）
	swaps.append(["res://levels/ice/assets/kenney_survival/box-large.glb", Vector3(4.3, 0, -1.9), 0.95, -0.3])
	swaps.append(["res://levels/ice/assets/kenney_holiday/lantern.glb", Vector3(2.0, 2.2, -2.82), 0.75, 0.0])
	swaps.append([PROP_DIR + "rescue/dinner_table.glb", Vector3.ZERO, -1.0, 0.0])
	for sw in swaps:
		var ps := load(String(sw[0])) as PackedScene
		if ps == null:
			continue
		var node := ps.instantiate() as Node3D
		defeat_room.add_child(node)
		node.position = sw[1]
		node.rotation.y = float(sw[3])
		if float(sw[2]) > 0.0:
			# 縮放到指定的高度、底部貼地
			var mis := node.find_children("*", "MeshInstance3D", true, false)
			if not mis.is_empty():
				var bb: AABB = (mis[0] as MeshInstance3D).get_aabb()
				var k2 := float(sw[2]) / maxf(bb.size.y, 0.01)
				node.scale = Vector3.ONE * k2
				node.position.y = (sw[1] as Vector3).y - bb.position.y * k2
		else:
			node.scale = Vector3(1.12, 1.0, 0.86)       # 桌子：配合原本盤子的位置
	# 鏡頭推近：人物佔畫面一半以上
	var dcam := defeat_room.get("cam") as Camera3D
	if dcam:
		var wide: bool = plan.size() > 3
		dcam.fov = 50.0 if wide else 44.0
		dcam.position = Vector3(0, 2.5, 4.3 if wide else 3.2)
		dcam.look_at(defeat_room.global_position + Vector3(0, 1.45, -0.6), Vector3.UP)
	# 窗外原本是綠草地、藍天、紅色穀倉：換成雪地、冰山（這一關在雪島上）
	var repaint := [[Vector3(-2.7, 2.4, -3.05), Color(0.62, 0.82, 0.97)], [Vector3(-2.7, 1.8, -3.04), Color(0.96, 0.98, 1.0)],
		[Vector3(-3.2, 2.1, -3.03), Color(0.62, 0.86, 0.98)], [Vector3(-2.6, 2.2, -3.03), Color(0.98, 0.99, 1.0)]]
	for c in defeat_room.get_children():
		var mi := c as MeshInstance3D
		if mi == null:
			continue
		for rp in repaint:
			if mi.position.distance_to(rp[0]) < 0.03:
				var m := StandardMaterial3D.new()
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				m.albedo_color = rp[1]
				mi.material_override = m

## 場上每個擺設的外框盒子（特寫鏡頭挑位置用）。太扁的（冰面、地上的東西）和太大的（地形、海）不算。
var _boxes: Array = []
var _boxes_ready := false
func _prop_boxes() -> Array:
	if _boxes_ready:
		return _boxes
	_boxes_ready = true
	_boxes.clear()
	for n in world.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		if (chars and chars.is_ancestor_of(mi)) or (fx_root and fx_root.is_ancestor_of(mi)) or (defeat_room and defeat_room.is_ancestor_of(mi)):
			continue
		var bx: AABB = mi.global_transform * mi.get_aabb()
		if bx.size.y < 0.7 or bx.size.x > 12.0 or bx.size.z > 12.0:
			continue
		_boxes.append(bx)
	return _boxes

# ---------------------------------------------------------------- 家豪的外觀（只動模型，不動戰局）

var _bird_hop := 0.0
var _hop_clock := 0.0
var _bird_head: Node3D

## 準備時回頭面向鏡頭；被抓時掛在工人手上（手抓著帽兜）；有人從腳邊滑過去就跳起來讓開；離特寫鏡頭太近先藏起來
func _bird_visuals(vcam: Camera3D) -> void:
	var n: Node3D = bird.node
	var held: bool = bird.state == "lifted" or bird.data.get("held", false)
	if held and _catcher != null:
		var hand = hand_pos(_catcher)
		if hand != null:
			var fw := Vector3(sin(_catcher.yaw), 0, cos(_catcher.yaw))
			# 手抓著後頸：家豪在工人身體的外側、轉成側身朝外（手、工人的臉、家豪的臉都看得到），掛在手下面晃
			var sd := fw.cross(Vector3.UP)
			var out := (fw * cos(1.05) + sd * sin(1.05)).normalized()
			var sway := sin(_clock * 9.0) * 0.1
			n.global_position = (hand as Vector3) + out * 0.17 * BIRD_K - Vector3(0, HOOD_Y * BIRD_K, 0)
			n.rotation = Vector3(0.0, atan2(out.x, out.z) + sway, sway * 0.6)
	elif phase == Phase.PREPARE and hero_view != null and hero_view.following:
		n.rotation.y = _bird_heading()       # 跟在他後面看的時候：背對鏡頭，面向等一下要走的路
	elif phase == Phase.PREPARE and vcam:
		var d := vcam.global_position - n.global_position
		n.rotation.y = atan2(d.x, d.z)
	elif _finale_t >= FINALE_B and _finale_shots.has("c_pos"):
		n.global_position = _finale_bird
		var d2: Vector3 = (_finale_shots.c_pos as Vector3) - _finale_bird
		n.rotation = Vector3(0, atan2(d2.x, d2.z), 0)
	# 有人貼著腳邊滑過去：跳起來（不然會穿過他的身體）
	var want := 0.0
	if not held and bird.alive() and phase == Phase.RUNNING:
		for e in enemies:
			if e.alive() and e.state == "kslide":
				want = maxf(want, clampf(1.0 - flat_dist(e.pos, bird.pos) / 2.4, 0.0, 1.0) * 2.2)
	var hdt := clampf(_clock - _hop_clock, 0.0, 1.0)
	_hop_clock = _clock
	_bird_hop = lerpf(_bird_hop, want, 1.0 - exp(-20.0 * hdt))
	if _bird_hop > 0.02:
		n.global_position.y += _bird_hop
	var cut := _cut_cam != null and _cut_cam.current
	n.visible = true
	if not cut or held or _finale_t >= 0.0:
		return
	var size := get_viewport().get_visible_rect().size
	var cpos := _cut_cam.global_position
	var fwd := -_cut_cam.global_basis.z
	var mid: Vector3 = n.global_position + Vector3(0, 0.95, 0)
	var depth := (mid - cpos).dot(fwd)
	var subj := (_cut_look - cpos).dot(fwd)
	if depth < 0.3:
		return
	var sb := _cut_cam.unproject_position(mid)
	var on_screen := sb.x > -120.0 and sb.x < size.x + 120.0 and sb.y > -120.0 and sb.y < size.y + 200.0
	# 比主體還靠近鏡頭、又在畫面裡：會變成一大顆黑球擋住畫面 → 先藏起來
	if on_screen and (depth < subj - 0.8 or cpos.distance_to(mid) < 2.8):
		n.visible = false
		return
	# 被畫面的左右邊緣切一半（開打中的特寫、今日最佳）：也先藏起來
	var half_px := 1.0 / maxf(2.0 * depth * tan(deg_to_rad(_cut_cam.fov) * 0.5) / maxf(size.y, 1.0), 0.0001)
	if (phase == Phase.RUNNING or _recap_t > 0.0) and sb.y > 0.0 and sb.y < size.y + 150.0 \
			and ((sb.x > -half_px and sb.x < half_px) or (sb.x > size.x - half_px and sb.x < size.x + half_px)):
		n.visible = false
		return
	# 站在主體的正後方（只露出一團黑色和雞冠）：往鏡頭的左右挪開，至少隔 250 px（過關的出籠鏡頭由選機位負責，不在這裡挪）
	if on_screen and depth > subj and (phase == Phase.RUNNING or _recap_t > 0.0):
		var ss := _cut_cam.unproject_position(_cut_look)
		var dx := sb.x - ss.x
		if absf(dx) < 250.0:
			var dir_x := 1.0 if dx >= 0.0 else -1.0
			if ss.x + dir_x * 250.0 > size.x - 110.0 or ss.x + dir_x * 250.0 < 110.0:
				dir_x = -dir_x
			var pxw := 2.0 * depth * tan(deg_to_rad(_cut_cam.fov) * 0.5) / maxf(size.y, 1.0)
			var right := _cut_cam.global_basis.x
			right.y = 0.0
			n.global_position += right.normalized() * (ss.x + dir_x * 250.0 - sb.x) * pxw

## 掉進冰洞的近拍：一律從受害者正面、低機位拍（挑沒被擋住的方向），洞裡的人轉過來面向鏡頭、左右排開
func _face_cut(f: Fighter, sec: float) -> void:
	if silent or _cut_cam == null or not is_inside_tree() or phase != Phase.RUNNING:
		return
	var tgt: Vector3 = f.pos + Vector3(0, 0.95, 0)
	var base: Vector3 = (camera.global_position - f.pos) if camera else Vector3.BACK
	base.y = 0.0
	base = base.normalized() if base.length() > 0.1 else Vector3.BACK
	var pick := base
	var found := false
	for soft in [false, true]:
		_soft_cam = soft
		for a in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, PI]:
			if found:
				break
			var d: Vector3 = base.rotated(Vector3.UP, float(a))
			var cam: Vector3 = f.pos + d * 4.6 + Vector3(0, 0.8, 0)
			if _blocked(cam, tgt, true) or not _cam_clear(cam, tgt, 2.6):
				continue
			pick = d
			found = true
	_soft_cam = false
	var cam_pos: Vector3 = f.pos + pick * 4.6 + Vector3(0, 0.8, 0)
	var group: Array = _hole_group(f)
	_seat_group(group, pick)
	if group.size() >= 3:
		var ctr := Vector3.ZERO
		for e in group:
			ctr += e.pos
		ctr /= float(group.size())
		tgt = ctr + Vector3(0, 1.0, 0)
		cam_pos = ctr + pick * 5.6 + Vector3(0, 1.0 + TRIO_CAM_H, 0)
	_shot_word = "撲通！" if group.size() < 2 else "撲通、撲通！"
	_cut_to(tgt, cam_pos - tgt, sec)
	for e in group:
		e.data.sunk_yaw = atan2(cam_pos.x - e.pos.x, cam_pos.z - e.pos.z)
		e.yaw = e.data.sunk_yaw

## 撞上的那一下：星星往四面噴
func _star_burst(p: Vector3) -> void:
	if silent or prop_mesh("fx_star") == null:
		return
	for k in 7:
		var a := k * TAU / 7.0
		var mi := MeshInstance3D.new()
		mi.mesh = prop_mesh("fx_star")
		mi.material_override = _fx_mat("star")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx_root.add_child(mi)
		mi.global_position = p
		mi.scale = Vector3.ONE * 1.3
		_chip_list.append({"node": mi, "vel": Vector3(cos(a) * 3.2, 3.0 + (k % 3) * 0.8, sin(a) * 3.2), "t": 0.0, "life": 0.55, "star": true})

## 便利貼的字：方括號裡的字（例如 [Tab]）畫成鍵帽
func _set_how(text: String) -> void:
	for c in _how_row.get_children():
		if c != _how_label:
			_how_row.remove_child(c)
			c.queue_free()
	var plain := text
	var re := RegEx.new()
	re.compile("\\[(\\w+)\\]")
	for m in re.search_all(text):
		_how_row.add_child(_keycap(m.get_string(1)))
		plain = plain.replace(m.get_string(0), "")
	_how_label.text = plain.strip_edges()

# ---------------------------------------------------------------- 第 3 關：前幾次試過的位置（「試一次、調一次」）

var _tries: Array = []            # 最近 3 次：{pos, text}；離開關卡就沒了（重來會留著）
var _try_nodes: Array = []

## 一局結束時記下這次香蕉皮放在哪、結果是什麼（只記已經發生的事；分類跟失敗提示用同一個來源）
func _record_try(result: String) -> void:
	if _try_keep() <= 0:
		return
	var text := ""
	if result == "win":
		if _done.has("snow_hole"):
			text = "雪人頭"
		elif falls >= 2:
			text = "兩人進洞"
		else:
			text = "過關"
	elif _miss_text.contains("晚"):
		text = "太晚"
	elif _miss_text.contains("早"):
		text = "太早"
	else:
		text = "沒撞到"
	for c in casts:
		if String(c.id) == "banana":
			_tries.append({"pos": c.pos, "text": text})
	while _tries.size() > _try_keep():
		_tries.pop_front()

## 準備階段：在以前放過的位置留一個淡淡的香蕉皮＋小標籤（那一次的結果）
func _update_tries(cut: bool) -> void:
	var on: bool = _try_keep() > 0 and phase == Phase.PREPARE and not cut and not _demo_playing
	for i in maxi(_tries.size(), _try_nodes.size()):
		if i >= _try_nodes.size():
			var mi := MeshInstance3D.new()
			mi.mesh = prop_mesh("banana_peel")
			mi.scale = Vector3.ONE * PEEL_K * 0.9
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var gm := StandardMaterial3D.new()
			gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			gm.albedo_color = Color(1.0, 0.97, 0.8, 0.5)
			gm.disable_fog = true
			mi.material_override = gm
			world.add_child(mi)
			var l := Label3D.new()
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.no_depth_test = true
			l.pixel_size = 0.0005
			l.fixed_size = true
			l.font_size = 24
			world.add_child(l)
			_plate(l, "bubble")
			_beige(l)
			bubble_role(l, "try", "try:%d" % _try_nodes.size())
			_try_nodes.append({"peel": mi, "label": l})
		var nd: Dictionary = _try_nodes[i]
		var show: bool = on and i < _tries.size()
		(nd.peel as Node3D).visible = show
		(nd.label as Node3D).visible = show and _hover_word == "try:%d" % i     # 結果的字：準心指到那片淡淡的香蕉皮才寫
		if show:
			var p: Vector3 = ground(_tries[i].pos)
			(nd.peel as Node3D).global_position = p + Vector3(0, 0.05, 0)
			(nd.label as Label3D).text = String(_tries[i].text)
			# 一次只會寫一個（準心指到的那片），不用再往上疊
			(nd.label as Node3D).global_position = p + Vector3(0, 1.0, 0)

## 帽子：平常戴在頭上；撞上的那一下彈起來、往後翻（露出臉）；被雪人頭扣到就飛出去
func _hat_pose(f: Fighter, rig: Dictionary, has_snow: bool) -> void:
	var hat: Node3D = rig.hat
	var home: Vector3 = rig.hat_home
	if has_snow:
		var t0: float = _clock - float(f.data.get("hat_off_t", -9.0))
		hat.visible = t0 >= 0.0 and t0 < 0.7
		if hat.visible:
			hat.position = home + Vector3(0.55 * t0, 0.1 + 1.5 * t0 - 2.6 * t0 * t0, -0.5 * t0)
			hat.rotation = Vector3(-t0 * 7.0, 0, t0 * 5.0)
		return
	hat.visible = true
	var t: float = _clock - float(f.data.get("pop_t", -9.0))
	if t >= 0.0 and t < 0.75:
		var k := sin(clampf(t / 0.75, 0.0, 1.0) * PI)
		hat.position = home + Vector3(0, 0.07 + 0.3 * k, -0.04 - 0.1 * k)
		hat.rotation = Vector3(-0.3 - 0.5 * k, 0, sin(t * 16.0) * 0.25 * k)
	else:
		hat.position = home
		hat.rotation = Vector3.ZERO

## 跑、站的時候（模型自己的動畫）：頭稍微轉向鏡頭，從側面也看得到眼睛
func _turn_heads() -> void:
	var vcam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if vcam == null:
		return
	for f in _rigs:
		var rig: Dictionary = _rigs[f]
		if not (f as Fighter).alive() or f.anim == null or not f.anim.is_playing():
			continue
		var sk: Skeleton3D = rig.skel
		var hb: int = rig.bones["head"]
		var cur := sk.get_bone_pose_rotation(hb)
		if rig.has("head_set") and cur.is_equal_approx(rig.head_set):
			continue        # 動畫這一格還沒更新：不要重複疊上去
		var to_cam: Vector3 = (f as Fighter).node.global_basis.orthonormalized().inverse() * (vcam.global_position - head_pos(f))
		var look := clampf(atan2(to_cam.x, to_cam.z), -0.75, 0.75) * 0.8
		var q := cur * Quaternion(Vector3.UP, look)
		var since: float = _clock - float((f as Fighter).data.get("peek_t", -9.0))
		if since >= 0.0 and since < 1.4:
			# 低頭看腳邊的香蕉皮
			q = cur * Quaternion(Vector3.RIGHT, 0.6 * sin(clampf(since / 1.4, 0.0, 1.0) * PI))
		sk.set_bone_pose_rotation(hb, q)
		rig.head_set = q

# ---------------------------------------------------------------- 薄冰（救企鵝模式）
#
# 人的腳中心進到薄冰的半徑裡（走、追、撲、滑都算）：那個人定在原地 CRACK_TIME 秒（「喀」），然後冰破、掉下去出局。
# 定住的時候抓不到家豪。這段時間又有人進來，一起掉。破了以後就是冰洞。家豪永遠不會踩破。

func _crack(f: Fighter, i: int) -> void:
	var th: Dictionary = world.thin[i]
	if f.state == "crack" or not f.alive():
		return
	f.set_state("crack")
	f.data.crack_i = i
	f.kb_vel = Vector3.ZERO
	if th.state == "solid":
		th.state = "cracking"
		th.t = 0.0
		log_event("%s踩上薄冰，冰裂開了" % f.name)
		pop_label("喀！", f.pos + Vector3(0, 3.0, 0), Color(1, 1, 1), 700, f)
		sfx("crack")
	else:
		log_event("%s也踩上裂開的薄冰" % f.name)

func _step_thin(dt: float) -> void:
	for i in world.thin.size():
		var th: Dictionary = world.thin[i]
		if th.state == "broken":
			continue
		var c := Vector3(th.center.x, 0, th.center.y)
		for f in enemies:
			if f.alive() and f.state != "crack" and f.air < 0.5 and flat_dist(f.pos, c) < float(th.r):
				_crack(f, i)
		if th.state != "cracking":
			continue
		th.t += dt
		if th.t < CRACK_TIME:
			continue
		world.break_thin(i)
		log_event("薄冰破了！")
		for f in enemies:
			if not f.alive() or flat_dist(f.pos, c) >= float(th.r):
				continue
			# 站在這塊冰上的人（定住的、暈在上面的）一起掉；太靠邊的往洞裡挪一點
			var d := flat_dist(f.pos, c)
			var lim := maxf(float(th.r) - 0.6, 0.0)
			if d > lim and d > 0.01:
				f.pos = ground(c + (f.pos - c) * (lim / d))
			f.data.thin_fall = i
			if f.data.get("guard", false):
				mark("guard_thin")
			fall_in(f)

## 香蕉皮不能放在薄冰上（飼料可以）
func placement_error(i: int, p: Vector3) -> String:
	if items[i].id == "banana" and world.thin_at(p.x, p.z) >= 0:
		return "不能放在薄冰上"
	return super(i, p)

var _thin_tags: Array = []

## 紅線、守衛的紅箭頭在薄冰邊緣截斷的地方：標「薄冰」，那塊冰外面一圈亮線
func _mark_thin_stops() -> void:
	var used := 0
	var cut := _cut_cam != null and _cut_cam.current
	if phase != Phase.ENDED and not cut:
		var seen := {}
		for f in enemies:
			if not f.alive() or not f.data.has("thin_stop") or f.state in ["kslide", "stunned", "slip", "crack", "giveup"]:
				continue
			var ti: int = f.data.thin_stop
			if seen.has(ti) or ti >= world.thin.size() or world.thin[ti].state == "broken":
				continue
			seen[ti] = true
			var th: Dictionary = world.thin[ti]
			var c := ground(Vector3(th.center.x, 0, th.center.y))
			var dup := false           # 滑行預告的終點已經在這塊冰上寫了「薄冰」：這裡只亮外圈，不再放第二個標籤
			for r in _aim_results:
				if String(r.text) == "薄冰" and flat_dist(r.end, c) < float(th.r) + 0.5:
					dup = true
			var ring: Array = []
			for k in 41:
				var a := k * TAU / 40.0
				ring.append(c + Vector3(cos(a), 0, sin(a)) * (float(th.r) + 0.08))
			var kpx := _px(c) * 1.35
			var glow := 0.65 + 0.35 * sin(_clock * 6.0)
			_flow(ring, Color(1, 1, 1, glow), maxf(0.07, 2.4 * kpx), 0.1, 0.5, 0.3, _clock * 0.6)
			if dup:
				continue
			if used >= _thin_tags.size():
				var l := Label3D.new()
				l.text = "薄冰"
				l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				l.no_depth_test = true
				l.pixel_size = 0.0005
				l.fixed_size = true
				l.font_size = 30
				world.add_child(l)
				_plate(l, "bubble")
				_beige(l)
				bubble_role(l, "tag", "薄冰")
				_thin_tags.append(l)
			var tl: Label3D = _thin_tags[used]
			tl.visible = tag_shown("薄冰")      # 外圈的亮線一直都在；「薄冰」兩個字照名牌的規則（新登場、清單提到或指到才掛）
			tl.position = c + Vector3(0, 0.9, -(float(th.r) + 0.5))     # 放在那塊冰的遠側邊上：不蓋住站在冰上的人
			used += 1
	for i in range(used, _thin_tags.size()):
		(_thin_tags[i] as Label3D).visible = false

# ---------------------------------------------------------------- 飼料（救企鵝模式）：改黃線
#
# 準備階段放一包。黃線多一個轉折點：插在離飼料最近的那一段黃線的兩個端點之間。家豪路過不停。
# 能放的位置：離黃線 FEED_REACH 公尺內；新的兩段黃線不能穿過冰洞、雪人、松樹、籠子（薄冰可以）。

const FEED_REACH := 4.0
var feed_pos = null               # 放下去的飼料（null＝沒放）
var _feed_node: Node3D

func _has_feed_item() -> bool:
	return items.any(func(it): return it.id == "bait")

func _aiming_feed() -> bool:
	return phase == Phase.PREPARE and not items.is_empty() and items[selected].id == "bait" and charges[selected] != 0

## 原本的黃線（起點、轉折點、籠子）
func _base_line() -> Array:
	var pts: Array = [bird.start_pos]
	for p in world.bird_path:
		pts.append(ground(p))
	pts.append(world.cage)
	return pts

## 離 p 最近的那一段黃線：[第幾段（0＝起點到第一個轉折點）, 距離]
func _nearest_leg(p: Vector3) -> Array:
	var pts := _base_line()
	var best := 0
	var bd := 1e9
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var t := clampf(Vector2(p.x - a.x, p.z - a.z).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := flat_dist(a.lerp(b, t), p)
		if d < bd:
			bd = d
			best = i - 1
	return [best, bd]

## 家豪要走的轉折點（不含起點和籠子）；feed＝飼料的位置（null＝沒有）
func _build_path(feed) -> Array:
	var out: Array = (world.bird_path as Array).duplicate()
	if feed != null:
		out.insert(int(_nearest_leg(feed)[0]), Vector3((feed as Vector3).x, 0, (feed as Vector3).z))
	return out

## 飼料能不能放在 p（空字串＝可以）
func feed_error(p: Vector3) -> String:
	if phase != Phase.PREPARE:
		return "飼料只能在準備階段放"
	if world.in_water(p.x, p.z):
		return "不能放在水裡"
	if not world.walkable(p.x, p.z):
		return "這裡放不了"
	var leg := _nearest_leg(p)
	if float(leg[1]) > FEED_REACH:
		return "離黃線太遠"
	var pts := _base_line()
	var i: int = leg[0]
	for seg in [[pts[i], p], [p, pts[i + 1]]]:
		var why := _line_blocked(seg[0], seg[1])
		if why != "":
			return "黃線會穿過%s" % why
	return ""

## 黃線從 a 走到 b 會不會穿過冰洞、雪人、松樹、籠子（回傳穿過什麼；空字串＝不會）。終點是籠子的那一段不算籠子。
func _line_blocked(a: Vector3, b: Vector3) -> String:
	var n := maxi(int(flat_dist(a, b) / 0.15), 1)
	for k in n + 1:
		var q := a.lerp(b, float(k) / n)
		if world.in_water(q.x, q.z):
			return "冰洞"
		for ob in world.obstacles:
			var r := float(ob[1])
			if r <= 0.0:
				continue
			var c := Vector3((ob[0] as Vector2).x, 0, (ob[0] as Vector2).y)
			if flat_dist(c, world.cage) < 0.1:
				if flat_dist(b, world.cage) < 0.1 or flat_dist(q, c) > r:
					continue
				return "籠子"
			if flat_dist(q, c) < r + 0.35:
				return "雪人或松樹"
	return ""

## 飼料放下去（rescue_feed_item.gd 呼叫）
func place_feed(p: Vector3, node: Node3D) -> void:
	feed_pos = p
	_feed_node = node
	path = _build_path(feed_pos)
	pop_label("！", bird.pos + Vector3(0, 2.0, 0), Color(1, 0.9, 0.3), 800, bird)
	sfx("pop")

## 從 a 直線走到 b 會不會經過開著的洞（冰洞、破掉的薄冰）
func _crosses_hole(a: Vector3, b: Vector3) -> bool:
	var n := maxi(int(flat_dist(a, b) / 0.15), 1)
	for k in range(1, n + 1):
		var q := a.lerp(b, float(k) / n)
		if world.in_water(q.x, q.z):
			return true
	return false

# ---------------------------------------------------------------- 時機輔助的開關、誰滑誰穿越

## 名牌（準備階段）：清單或提示用到名字的關卡打開。打開了也不是每個人都掛，見下面 tag_shown()
var show_names_always := false

# ---------------------------------------------------------------- 名牌：平常收著，指到才出現
#
# 畫面上的字要少（2026-11-23 使用者：北方諸國的關「字太多太雜」）。場上的名牌（人名、畫門、陸吾、金光、薄冰…）分兩種：
#   常駐：畫面上的字提到它——左上的清單、上一次輸了的提示、新手教學這一步的話——玩家要知道「那是哪一個」；
#         還有這一關新登場的東西（intro_tags）。
#   其他：平常收起來，準心（滑鼠）指到誰，就只亮誰的名牌，一次一個。
# 常駐的名牌加上預告、試過的記號，有時候還是會一次冒出一堆（2026-11-24 使用者：「有些時候還是會有點多對話框」），
# 所以最後還有一個總管（見下面「對話框的總管」）：同一時間最多 BUBBLE_MAX 個，照重要性留，疊在一起的只留重要的那個。

## 這一關新登場、要一直掛名牌的東西（名牌上的字，例如 ["畫門"]、["陸吾", "金光"]）
var intro_tags: Array = []
const HOVER_PX := 34.0          # 準心離人（腳底到帽頂那一段）幾個像素內算指到（720p 的畫面；畫面大就跟著放大）
var _last_tip := ""            # 上一次輸了的提示
var _pin_now := ""             # 這一幀「正在講」的字：上一次的提示＋教學這一步的話
var _pin_star := ""            # 左上清單的字
var _hover_word := ""          # 準心現在指著的東西（名牌上的字；試過的記號是 "try:第幾個"）
var _hover_hold := 0.0         # 準心離開之後名牌再留一下，才不會一閃一閃

## 這個字被畫面上的哪一種字提到：3＝提示或教學正在講、2＝這一關新登場、1＝左上清單、0＝沒有
## （「守衛甲」「畫門乙」這種也認得只寫「守衛」「畫門」的提示）
func pin_level(word: String) -> int:
	if word == "":
		return 0
	var base := word
	if word.length() > 2 and "甲乙丙丁戊己".contains(word.right(1)):
		base = word.left(word.length() - 1)
	if _pin_now.contains(word) or _pin_now.contains(base):
		return 3
	if intro_tags.has(word) or intro_tags.has(base):
		return 2
	if _pin_star.contains(word) or _pin_star.contains(base):
		return 1
	return 0

## 這個名牌現在要不要掛（掛了之後還要過總管那一關，見 _direct_bubbles()）
func tag_shown(word: String) -> bool:
	if show_timing:
		return true
	if word == "":
		return false
	return word == _hover_word or pin_level(word) > 0

## 準心可以指的東西：[{"word": 名牌上的字, "a": 腳底, "b": 頭頂}]，畫面上離 a→b 那一段夠近就算指到；
## 平平的一塊地（例如金光）寫 {"word": 字, "area": Callable(地上的點) -> bool}。關卡加自己的就 super() 再 append。
func _hover_targets() -> Array:
	var out: Array = []
	for f in enemies:
		if f.alive():
			out.append({"word": f.name, "a": f.pos, "b": top_pos(f)})
	for th in world.thin:
		if th.state != "broken":
			var c := Vector2(th.center.x, th.center.y)
			var r: float = th.r
			out.append({"word": "薄冰", "area": func(p: Vector3) -> bool: return Vector2(p.x, p.z).distance_to(c) <= r})
	# 以前試過的位置（淡淡的香蕉皮）：指到才寫那一次的結果
	if _try_keep() > 0:
		for i in _tries.size():
			var tp := ground(_tries[i].pos)
			out.append({"word": "try:%d" % i, "a": tp, "b": tp + Vector3(0, 0.3, 0)})
	return out

func _update_hover() -> void:
	var stars: Array = []
	for c in _checklist():
		stars.append(String(c.get("text", "")))
	_pin_star = "｜".join(stars)
	_pin_now = _last_tip + ("｜" + tut.say_text() if tut_on() else "")
	var best := ""
	var best_d := INF
	var cam := get_viewport().get_camera_3d()
	if phase == Phase.PREPARE and aim_point != null and cam and not cam.is_position_behind(aim_point as Vector3):
		var m := cam.unproject_position(aim_point as Vector3)
		var reach := HOVER_PX * get_viewport().get_visible_rect().size.y / 720.0
		for t in _hover_targets():
			var d := INF
			if t.has("area"):
				if (t.area as Callable).call(aim_point):
					d = reach * 0.8          # 指在一塊地上：比直接指到人優先順序低一點
			elif not cam.is_position_behind(t.a) and not cam.is_position_behind(t.b):
				var pa := cam.unproject_position(t.a)
				var pb := cam.unproject_position(t.b)
				d = m.distance_to(Geometry2D.get_closest_point_to_segment(m, pa, pb))
			if d < reach and d < best_d:
				best_d = d
				best = String(t.word)
	if best != "":
		_hover_word = best
		_hover_hold = 0.25
	else:
		_hover_hold -= get_process_delta_time()
		if _hover_hold <= 0.0:
			_hover_word = ""

# ---------------------------------------------------------------- 對話框的總管
#
# 每個對話框各自決定要不要出現（名牌、預告的落點、試過的記號、改走粉紅線…），合起來有時候還是一大堆。
# 每一幀最後由這裡統一收：
#   1. 照重要性排：準心指著的＞正在瞄的預告＞終點＞提示／教學提到的＞改走粉紅線＞新登場的＞清單提到的＞試過的記號
#   2. 同一時間最多 BUBBLE_MAX 個（終點那個「救我！／唱盤」另外算，它是一直要看得到的地標）
#   3. 在畫面上跟更重要的疊在一起，就先收起來
# 收起來是淡出（透明度），不動 visible：各自的程式下一幀照樣可以決定要不要出現，不會互相打架。

const BUBBLE_MAX := 3
const BUBBLE_FADE := 10.0        # 淡入淡出的速度（每秒）
var _bubbles := {}               # Label3D -> {"role": 種類, "word": 名牌上的字}
var _bubble_a := {}              # Label3D -> 現在的不透明度

## 登記一個要歸總管管的對話框。role："goal" 終點、"aim" 瞄準時的預告、"tag" 名牌（word＝名牌上的字）、
## "try" 試過的記號（word＝"try:第幾個"）、"aid" 時機輔助（改走粉紅線）
func bubble_role(l: Label3D, role: String, word := "") -> void:
	if l:
		_bubbles[l] = {"role": role, "word": word}

## 關卡自己的名牌在這裡更新（在總管之前；仙境的陸吾、畫門…）
func _late_tags() -> void:
	pass

func _bubble_pri(info: Dictionary) -> float:
	var w: String = info.word
	match String(info.role):
		"goal":
			return 80.0
		"aim":
			return 90.0
		"aid":
			return 60.0
		"try":
			return 100.0 if w == _hover_word else 20.0
	if w != "" and w == _hover_word:
		return 100.0
	var lv := pin_level(w)
	if lv == 3:
		# 提示一次提到好幾個、超過上限的時候：先講到的先留
		var at := _pin_now.find(w)
		if at < 0 and w.length() > 2:
			at = _pin_now.find(w.left(w.length() - 1))
		return 70.0 + 0.9 * (1.0 - float(maxi(at, 0)) / maxf(_pin_now.length(), 1.0))
	return [30.0, 45.0, 55.0, 70.0][lv]

## 對話框在畫面上佔的範圍（像素）；看不到就回傳空的
func _bubble_rect(l: Label3D, cam: Camera3D, vh: float) -> Rect2:
	if cam == null or cam.is_position_behind(l.global_position):
		return Rect2()
	var c := cam.unproject_position(l.global_position)
	var sz := Vector2(l.font_size * 0.9 * maxf(l.text.length(), 1) + l.font_size * 1.4, l.font_size * 1.9)
	var plate := l.get_node_or_null("Plate") as Sprite3D
	if plate and plate.texture:
		sz = Vector2(plate.texture.get_width(), plate.texture.get_height() * 0.8)
	var t := 2.0 * tan(deg_to_rad(cam.fov) * 0.5)
	var k := l.pixel_size * vh / t
	if not l.fixed_size:
		k /= maxf(-(cam.global_transform.affine_inverse() * l.global_position).z, 0.01)
	var s := sz * k
	var r := Rect2(c - s * 0.5, s)
	var badge := l.get_node_or_null("Badge") as Sprite3D
	if badge:
		r = r.grow_side(SIDE_LEFT, s.y * 1.3)       # 名牌旁邊的小貼紙也算在裡面
	return r.grow(-3.0)                              # 邊邊碰到一點點不算疊

func _direct_bubbles() -> void:
	var cam := get_viewport().get_camera_3d()
	var vh := get_viewport().get_visible_rect().size.y
	var cl = world.get("_cage_label")
	if cl and not _bubbles.has(cl):
		bubble_role(cl, "goal")
	var cands: Array = []
	for l in _bubbles.keys():
		if not is_instance_valid(l):
			_bubbles.erase(l)
			_bubble_a.erase(l)
			continue
		var lb := l as Label3D
		if not lb.is_visible_in_tree() or lb.text == "":
			_bubble_a[lb] = 0.0                      # 下次出現時從透明淡進來
			continue
		cands.append([_bubble_pri(_bubbles[lb]) - cands.size() * 0.0001, lb])    # 一樣重要的照登記的順序
	# 重要的先排；一樣重要的照登記的順序（每一幀都一樣，才不會兩個輪流閃）
	cands.sort_custom(func(a, b): return a[0] > b[0])
	var kept: Array = []
	var n := 0
	var keep := {}
	for cd in cands:
		var lb: Label3D = cd[1]
		var goal: bool = _bubbles[lb].role == "goal"
		if not goal and n >= BUBBLE_MAX:
			continue
		var r := _bubble_rect(lb, cam, vh)
		var hit := false
		for k in kept:
			if (k as Rect2).intersects(r):
				hit = true
				break
		if hit:
			continue
		keep[lb] = true
		if r.has_area():
			kept.append(r)
		if not goal:
			n += 1
	var step := BUBBLE_FADE * get_process_delta_time()
	for cd in cands:
		var lb: Label3D = cd[1]
		var a: float = move_toward(float(_bubble_a.get(lb, 0.0)), 1.0 if keep.has(lb) else 0.0, step)
		_bubble_a[lb] = a
		_set_alpha(lb, a)

## 透明度：對話框的字、底下的框、旁邊的貼紙一起
func _set_alpha(l: Label3D, a: float) -> void:
	var tr := 1.0 - a
	l.transparency = tr
	for c in l.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).transparency = tr

func _aid(what: String) -> bool:
	if show_timing:
		return true
	var unlocked: bool = not aid_after_first_star or _best().has("rescue")
	match what:
		"cross":
			return aid_cross_mark and unlocked
		"ghost":
			return aid_ghost and unlocked
		"tab":
			return aid_tab_seconds
		"demo":
			return aid_demo
	return false

func _try_keep() -> int:
	if silent:
		return 0
	return 3 if show_timing else aid_last_try

## [滑的人, 穿越的人]：照 timing_slider／timing_crosser 的名字找；沒寫就是前兩個工人
func _timing_pair() -> Array:
	var workers: Array = enemies.filter(func(e): return not e.get_meta("guard", false))
	var a = null
	var b = null
	for e in workers:
		if timing_slider != "" and e.name == timing_slider:
			a = e
		if timing_crosser != "" and e.name == timing_crosser:
			b = e
	if a == null and timing_slider == "" and workers.size() > 0:
		a = workers[0]
	if b == null and timing_crosser == "":
		for e in workers:
			if e != a:
				b = e
				break
	return [a, b] if a != null and b != null else []

## 這個位置在哪個洞裡：冰洞是 0、1、2…，破掉的薄冰是 100、101…；不在洞裡是 -1
func _hole_id(p: Vector3) -> int:
	var ponds: Array = world.get("ponds")
	for i in ponds.size():
		if Vector2(p.x, p.z).distance_to(ponds[i].center) < float(ponds[i].r) + 0.6:
			return i
	for i in world.thin.size():
		if world.thin[i].state == "broken" and Vector2(p.x, p.z).distance_to(world.thin[i].center) < float(world.thin[i].r) + 0.6:
			return 100 + i
	return -1

## 已經放下的香蕉皮（不含 skip 那一片）照場地滑出去會撞倒哪些雪人：回傳 world.obstacles 的序號
func _knocked_by_placed(skip) -> Array:
	var out: Array = []
	var bi := skill_index("banana")
	if bi < 0 or phase != Phase.PREPARE:
		return out
	for pl in items[bi].peels:
		var pp: Vector3 = pl.pos
		if skip != null and flat_dist(pp, skip) < 0.05:
			continue
		if not world.on_ice(pp.x, pp.z):
			continue
		for f in enemies:
			if not f.alive() or f.data.get("guard", f.get_meta("guard", false)):
				continue
			var route := planned_route(f)
			for i in range(1, route.size()):
				var a: Vector3 = route[i - 1]
				var b: Vector3 = route[i]
				var ab := Vector2(b.x - a.x, b.z - a.z)
				var l := ab.length()
				if l < 0.01:
					continue
				var t := clampf(Vector2(pp.x - a.x, pp.z - a.z).dot(ab) / (l * l), 0.0, 1.0)
				var q := a.lerp(b, t)
				if flat_dist(q, pp) > ON_ROUTE:
					continue
				var dir := Vector3(ab.x, 0, ab.y) / l
				var r := _terrain_slide(f, dir, ground(q - dir * minf(PEEL_STEP, flat_dist(a, q))))
				if String(r.text) == "咚":
					var e: Vector3 = r.end
					for sn in world.get("snowman_nodes"):
						if flat_dist(sn.pos, e) < 1.6:
							for k in world.obstacles.size():
								if (world.obstacles[k][0] as Vector2).distance_to(Vector2(sn.pos.x, sn.pos.z)) < 0.05 and float(world.obstacles[k][1]) > 0.0 and not out.has(k):
									out.append(k)
				break
	return out

# ---------------------------------------------------------------- 同一個洞泡好幾個人的站位

## 跟 f 泡在同一個洞的人（包含 f 自己，不管他沉了沒）
func _hole_group(f: Fighter) -> Array:
	var id := _hole_id(f.pos)
	var out: Array = []
	for e in enemies:
		if e == f or (e.data.get("sunk", false) and ((id >= 0 and _hole_id(e.pos) == id) or (id < 0 and flat_dist(e.pos, f.pos) < 2.4))):
			out.append(e)
	return out

## 排位置：兩個人左右並排；三個人三角形（前二後一），臉都朝 to_cam 那邊。洞不加大。
func _seat_group(group: Array, to_cam: Vector3) -> void:
	if group.size() < 2:
		return
	to_cam.y = 0.0
	to_cam = to_cam.normalized() if to_cam.length() > 0.01 else Vector3.BACK
	var side := to_cam.cross(Vector3.UP)
	var ctr := Vector3.ZERO
	for e in group:
		ctr += e.pos
	ctr /= float(group.size())
	var id := _hole_id(group[0].pos)
	if group.size() >= 3 and id >= 0:
		# 三個人：以洞的中心排（兩個人維持原本「以兩人中間」的排法）
		var c2: Vector2 = world.get("ponds")[id].center if id < 100 else world.thin[id - 100].center
		ctr = Vector3(c2.x, ctr.y, c2.y)
	if group.size() == 2:
		group[0].pos = ctr - side * PAIR_HALF
		group[1].pos = ctr + side * PAIR_HALF
	else:
		# 前面兩個拉開一點，後面那個站在兩人中間的後方（鏡頭拉高，三張臉都看得到）
		group[0].pos = ctr - side * TRIO_HALF + to_cam * 0.4
		group[1].pos = ctr + side * TRIO_HALF + to_cam * 0.4
		for k in range(2, group.size()):
			group[k].pos = ctr - to_cam * 0.85 + side * (float(k - 2) * 1.3)
	for e in group:
		e.data.pair = true

## 香蕉皮放在站著的守衛腳邊 1 公尺內：他低頭看一眼、頭上冒「？」（香蕉皮對站著的人沒用）
func _guard_notice(p: Vector3) -> void:
	if phase != Phase.PREPARE:
		return
	for f in enemies:
		if f.alive() and f.get_meta("guard", false) and f.state in ["guard", "idle", "patrol"] and flat_dist(f.pos, p) < 1.0:
			f.data.peek_t = _clock
			pop_label("？", f.pos + Vector3(0, 3.0, 0), Color(1, 1, 1), 1400, f)

# ---------------------------------------------------------------- 收尾：肚滑的企鵝把還站著、坐著的人撞進洞（純演出）
#
# 只挪模型：不呼叫 fall_in()、不改 f.pos／f.state、不補星星。
# 企鵝由場地那邊生（world.finale_bump，環境美術的檔案）；場地還沒有這個函式的話，整段不演（人留在原地）。

const BUMP_RUN := 8.0          # 企鵝從幾公尺外滑過來
const BUMP_SPEED := 7.0

func _plan_bumps() -> void:
	if not world.has_method("finale_bump"):
		return
	var k := 0
	for f in enemies:
		if not f.alive() or f.data.get("sunk", false) or f.data.get("pile") != null:
			continue
		# 最近的、開著的洞
		var hole = null
		var best := 12.0
		for pd in world.get("ponds"):
			var c := Vector3(pd.center.x, 0, pd.center.y)
			if flat_dist(c, f.pos) < best:
				best = flat_dist(c, f.pos)
				hole = c
		for th in world.thin:
			var c2 := Vector3(th.center.x, 0, th.center.y)
			if th.state == "broken" and flat_dist(c2, f.pos) < best:
				best = flat_dist(c2, f.pos)
				hole = c2
		if hole == null or best < 0.5:
			continue
		var dir: Vector3 = ((hole as Vector3) - f.pos)
		dir.y = 0.0
		dir = dir.normalized()
		var start := FINALE_A + 0.1 + 0.35 * k
		world.finale_bump(ground(f.pos - dir * BUMP_RUN), ground(f.pos), start, BUMP_SPEED)
		var wy: float = world.water_surface_y(hole.x, hole.z) if world.has_method("water_surface_y") else ground(hole).y
		f.data.fin = {"hit": start + BUMP_RUN / BUMP_SPEED, "from": f.pos, "to": Vector3(hole.x, wy, hole.z) - dir * 0.45, "dir": dir, "len": maxf(best - 0.45, 0.1)}
		k += 1

## 被企鵝撞到之後的樣子：往洞滑過去、掉進去發抖。回傳 false＝還沒被撞到（照平常的樣子）
func _bump_visual(f: Fighter, rig: Dictionary, vcam: Camera3D) -> bool:
	var fin: Dictionary = f.data.fin
	var t := _finale_t - float(fin.hit)
	if t < 0.0:
		return false
	var u: float = rig.unit
	var slide_t: float = float(fin.len) / SLIDE_SPEED
	if f.anim and f.anim.is_playing():
		f.anim.pause()
	var dir: Vector3 = fin.dir
	var pose := {}
	if t < slide_t:
		var p: Vector3 = (fin.from as Vector3).lerp(fin.to, t / slide_t)
		f.node.global_position = Vector3(p.x, (fin.from as Vector3).y - 0.07 * u, p.z)
		f.node.rotation = Vector3(-0.4, atan2(dir.x, dir.z), sin(_clock * 16.0) * 0.12)
		pose = mini_pose("slide", _clock, enemies.find(f) % 3)
		_set_face(rig, "shock")
	else:
		var k := clampf((t - slide_t) / 0.5, 0.0, 1.0)
		var to: Vector3 = fin.to
		var yaw := atan2(dir.x, dir.z)
		if vcam:
			yaw = atan2(vcam.global_position.x - to.x, vcam.global_position.z - to.z)
		f.node.global_position = Vector3(to.x + sin(_clock * 63.0) * 0.03, to.y - SINK_SHOW * u * k, to.z)
		f.node.rotation = Vector3(0, yaw, 0)
		pose = mini_pose("sunk", _clock, enemies.find(f) % 3)
		_set_face(rig, "frozen")
		if not fin.get("wet", false):
			fin.wet = true
			spawn_splash(to)
			for m in rig.mats:
				(m as ShaderMaterial).set_shader_parameter("frost", 0.6)
	pose_mini(rig, pose)
	_update_stars(f, false)
	return true
