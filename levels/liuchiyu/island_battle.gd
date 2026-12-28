extends "res://scripts/battle/battle_base.gd"
## 島上三個小關共用的戰局底：
##   - 過關之後不跳結算、不問要不要換關：家豪走完出口的路就接下一關（之後輸了也是從那一關重來）
##   - 「眼睛進沙子」：風把沙子吹進敵人眼睛的那幾秒，他看不見、站在原地揉眼睛（見 items/wind_item.gd）
## 各小關的 battle.gd 覆寫 _next_stage() 回傳下一小關是第幾關（最後一關回傳 0）。

const ChapterSfx := preload("res://levels/liuchiyu/sfx.gd")
var _chapter_sfx: Node

const BLIND_VISION := 0.9        # 看不見的時候，偵測扇形縮到多短
const GodHands := preload("res://levels/liuchiyu/god_hands.gd")

var hands: Node3D                # 神的雙手（第一人稱，掛在鏡頭底下；見 god_hands.gd）
## 畫面下方那雙半透明的神之手：先拿掉（改回 true 就會再出現，程式都還留著）
const SHOW_HANDS := false
## 農夫的血量：家豪啄兩下才倒（共用設定是啄一下就倒；啄一下扣 PECK_DAMAGE）
const FARMER_HP := PECK_DAMAGE * 2.0
## 這個大關家豪挨打的傷害只有兩種，血量永遠是整顆或半顆心：
##   一顆心：農夫踢一腳（普通踢和重踢都一樣）
##   半顆心：豪王打一下、被自己這邊的機關波及（滾石、風車葉片、倒樹、水灘的電、岩漿球）
const HIT_FULL := HEART_HP
const HIT_HALF := HEART_HP * 0.5
## 農夫踢一下扣多少血：剛好一顆心（三腳就倒）。
## 這樣設是為了「神不出手，家豪自己打不贏」：他啄兩下才倒一個農夫，換不過來
const FARMER_KICK := HIT_FULL

var _leaving := false
var _opened := false
var _base_vision := {}           # 每個敵人原本看多遠（看不見結束後還回去）

func _next_stage() -> int:
	return 0

## 過關之後，現在可不可以去下一關：有設定「家豪要走的路」的關，要等他走完
func _can_leave() -> bool:
	return _crossed or _exit_path().is_empty()

## 過關之後家豪自己走去下一關要走的路（y 是腳要踩的高度）。最後一關為空
func _exit_path() -> Array[Vector3]:
	return []

## 路的第一個點之後現在能不能走（例如第一小關要等橋搭好）
func _exit_open() -> bool:
	return true

const EXIT_SPEED := 5.0          # 家豪走去下一關的速度
var _exit_i := 0                 # 走到路上的第幾個點了
var _crossed := false            # 走完了

# ---------------------------------------------------------------- 星星

const STAR_CUT := 2.0            # 拿到星星的小過場多長
const STAR_NEAR := 1.7           # 家豪離星星多近算拿到

var _star_done := false          # 這一小關的星星拿到了
var _star_stage := 0             # 過關後去拿星星：0 還沒去、1 正在走過去、2 拿到了正在走回來、3 結束
var _star_route: Array[Vector3] = []
var _star_i := 0
var _star_fx := -1.0             # 星星飛起來的動畫播了幾秒（< 0 = 沒在播）
var _cut_t := 0.0                # 過場還剩幾秒（> 0 的時候鏡頭被借走）
const CUT_OFF := Vector3(3.4, 1.6, 4.2)        # 拿星星的小特寫：鏡頭在家豪的哪裡
var _cut_back := Transform3D.IDENTITY    # 借走鏡頭之前玩家在哪、頭抬多高（拍完還回去）
var _cut_head := 0.0
var _cut_turn := Vector2.ZERO    # 為了不被擋住轉了多少（見 _clear_turn）
var _star_rows: VBoxContainer       # 左上角「星星」紙卡裡的三列
var _star_layer: CanvasLayer        # 那張紙卡所在的一層（輸了的晚餐畫面要收起來）
var _star_shown := -1               # 紙卡上現在畫的是「拿到哪幾顆」（位元），變了才重畫

## 這一小關是第幾關（星星記在第幾關名下）
func _stage_no() -> int:
	return world.stage_index if world and "stage_index" in world else 0

## 這一小關的星星現在拿不拿得到（例如風車的葉片掉下來了、樹橋搭好了）
func _star_ready() -> bool:
	return false

## 星星現在在哪（這一小關的座標，地面的高度）
func _star_pos() -> Vector3:
	return Vector3.ZERO

## 過關之後家豪走去拿星星的路、拿完走回來的路（y 是腳要踩的高度）
func _star_path() -> Array[Vector3]:
	return [_star_pos()]

func _star_back() -> Array[Vector3]:
	return []

## 把家豪往 target 走一步（prev 是上一個路點，用來算腳踩的高度）。回傳 true = 走到了
func _move_bird(target: Vector3, prev: Vector3, dt: float) -> bool:
	var to := Vector2(target.x - bird.pos.x, target.z - bird.pos.z)
	var step := EXIT_SPEED * dt
	var reached := to.length() <= step
	if reached:
		bird.pos = Vector3(target.x, 0.0, target.z)
	else:
		var d := to.normalized()
		bird.pos += Vector3(d.x, 0.0, d.y) * step
		bird.yaw = atan2(d.x, d.y)
	# 腳踩的高度：照路上寫的高度走，但不會比地面低（樹幹底下是河或水池、石階比斜坡高一點）
	var gy: float = world.height_at(bird.pos.x, bird.pos.z)
	var seg := Vector2(target.x - prev.x, target.z - prev.z)
	var t := clampf(Vector2(bird.pos.x - prev.x, bird.pos.z - prev.z).dot(seg) / maxf(seg.length_squared(), 0.001), 0.0, 1.0)
	var want := maxf(lerpf(prev.y, target.y, t), gy)
	bird.pos.y = gy
	bird.air = want - gy
	return reached

## 拿到星星：記下來、星星飛起來轉一圈；cut = true 的話鏡頭拉近拍一小段
func _collect_star(cut: bool) -> void:
	if _star_done:
		return
	_star_done = true
	play_sfx("star")
	world.take_star(_stage_no())
	_star_fx = 0.0
	log_event("家豪拿到星星（%d / %d）" % [world.star_count(), world.STAR_TOTAL])
	if cut and player and _cut_t <= 0.0:
		_leave_overview()
		_cut_back = player.global_transform
		_cut_head = (player.get_node("Head") as Node3D).rotation.x
		_cut_t = STAR_CUT
		# 斜前方被樹、石頭擋住的話換一個角度（見 _clear_turn）
		var at := bird.pos + Vector3(0.0, bird.air + 1.8, 0.0)
		_cut_turn = _clear_turn(at, CUT_OFF, Vector2(CUT_OFF.x, CUT_OFF.z).length(), CUT_OFF.y)
	# 最後一小關：共用的過關卡是打贏那一刻建的，那時候第三顆星還沒拿到；拿到了就重做一張，卡上的星星才會亮
	if _won() and _next_stage() <= 0:
		_show_summary()

## 打鬥中家豪剛好走到星星旁邊也算拿到（不拉鏡頭）
func _star_touch() -> void:
	if _star_done or not _star_ready() or not bird.alive() or bird.air > 0.5 or _star_stage == 1:
		return
	if flat_dist(bird.pos, _star_pos()) <= STAR_NEAR:
		_collect_star(false)

## 每一小關三顆星：過關一顆、「用神蹟做到某件事」一顆、場上那顆要去拿的星星一顆。
## 左上角的紙卡上，第三顆旁邊寫它在哪
const STAR_WHERE := ["風車頂上", "外海的礁石上", "小湖中間的島上"]
## 第二顆：每一小關一件「用神蹟做到」的事（以前是「打倒所有敵人」，跟「過關」永遠一起亮，等於只有兩顆星；設計師）。
## 都不是過關必要的，照開場的提示玩做得到；什麼神蹟都不放一定拿不到。[文字, 事件名]，事件名見 feat_event()：
##   第一小關：吹沙地，讓農夫看不見（blow_sand → on_blinded）
##   第二小關：農夫踩進水灘的時候用雷劈那一灘，把他電倒（stage_2 的 on_thunder）
##   第三小關：吹南邊那塊沙地，讓剛落地的豪王看不見（他會站著揉眼睛，正好用岩漿球砸）。
##     用岩漿球砸豪王是過關一定要做的事，不拿來當星星；雷劈湖水電人試過，敵人幾乎不會走進湖裡，拿不到
const FEATS := [["用沙子讓農夫看不見", "sand"], ["讓農夫觸電", "pool"], ["讓豪王看不見", "sand_knight"]]

## 某件事發生了（ev = 事件名）：剛好是這一小關的第二顆星就記下來。跟場上的星星一樣，做到就算（輸了重來也還在）
func feat_event(ev: String) -> void:
	var n := _stage_no()
	if n < 1 or n > FEATS.size() or FEATS[n - 1][1] != ev or goal_done(n, "feat"):
		return
	mark_goal(n, "feat")
	log_event("拿到星星：%s" % FEATS[n - 1][0])

## 第 n 小關「過關」「用神蹟做到的事」這兩顆拿到了沒（跟場上的星星一樣，記到遊戲關掉為止）
static func goal_done(n: int, id: String) -> bool:
	var all: Dictionary = Engine.get_meta("liuchiyu_goals", {})
	return all.get("%d/%s" % [n, id], false)

static func mark_goal(n: int, id: String) -> void:
	var all: Dictionary = Engine.get_meta("liuchiyu_goals", {})
	all["%d/%s" % [n, id]] = true
	Engine.set_meta("liuchiyu_goals", all)

## 「過關」要做什麼：只寫「過關」兩個字，第一次玩的人不知道要打倒誰
const CLEAR_GOAL := ["打倒 3 個農夫", "打倒農夫和守門員", "打倒農夫和豪王"]

## 這一小關的三顆星：[[文字, 拿到了沒], ...]
func _stage_goals() -> Array:
	var n := _stage_no()
	var where: String = STAR_WHERE[n - 1] if n >= 1 and n <= STAR_WHERE.size() else ""
	return [
		[CLEAR_GOAL[n - 1] if n >= 1 and n <= CLEAR_GOAL.size() else "過關", goal_done(n, "clear")],
		[String(FEATS[n - 1][0]) if n >= 1 and n <= FEATS.size() else "", goal_done(n, "feat")],
		["拿到星星：" + where, world.star_taken(n)],
	]

## 這一小關現在拿到幾顆星
func stage_star_count() -> int:
	var c := 0
	for g in _stage_goals():
		c += 1 if g[1] else 0
	return c

## 選關地圖讀的星星紀錄表：{小關場景路徑: {條件 id: true}}（chapter.gd 的 STARS_SCRIPT 指到這個檔案）。
## 地圖上每一小關的泡泡和關卡徽章會照這張表畫三顆星（跟其他大關一樣）
static var best_stars := {}

## 把這一小關現在拿到的星星抄進 best_stars（拿到一顆就馬上記，中途回地圖也看得到）
func _sync_best_stars() -> void:
	var root := get_parent()
	var key := String(root.scene_file_path) if root else ""
	if key == "":
		return
	var n := _stage_no()
	var got := {"clear": goal_done(n, "clear"), "feat": goal_done(n, "feat"), "star": world != null and world.star_taken(n)}
	for id in got:
		if got[id]:
			if not best_stars.has(key):
				best_stars[key] = {}
			best_stars[key][id] = true

## 每一畫面看一次：打贏的那一刻就拿到「過關」（左上角的星星馬上亮起來）。
## 以前「過關」要等家豪走去下一關才亮，第一小關打贏之後要等好幾秒（還要先把樹吹倒），玩家不知道自己贏了
func _tick_goals() -> void:
	var n := _stage_no()
	_sync_best_stars()
	if not _won():
		return
	if not goal_done(n, "clear"):
		mark_goal(n, "clear")
		log_event("拿到星星：過關")

## 左上角的「目標」紙卡：跟其他大關左上角的目標卡同一種樣式、同一個標題（米色紙片、一列一顆星加一行字），
## 列出這一小關的三顆星。右上角的敵人欄直接用共用的（一排頭像，倒下打叉），不再自己畫紅點。
func _build_star_card() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_star_layer = layer
	var panel := PanelContainer.new()
	panel.position = Vector2(20.0, 16.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIStyle.paper(panel)
	layer.add_child(panel)
	_star_rows = VBoxContainer.new()
	_star_rows.add_theme_constant_override("separation", 4)
	_star_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_star_rows)
	_star_shown = -1

func _refresh_star_card() -> void:
	_tick_goals()
	var goals := _stage_goals()
	var mask := 0
	for k in goals.size():
		if goals[k][1]:
			mask |= 1 << k
	if mask == _star_shown:
		return
	_star_shown = mask
	for c in _star_rows.get_children():
		_star_rows.remove_child(c)
		c.queue_free()
	var title := Label.new()
	title.text = "目標"        # 跟森林、要塞左上角的清單同一個標題
	title.label_settings = UIStyle.ls(20, UIStyle.INK)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_star_rows.add_child(title)
	for g in goals:
		var got: bool = g[1]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_star_rows.add_child(row)
		var st := Label.new()
		st.text = "★"
		st.mouse_filter = Control.MOUSE_FILTER_IGNORE
		st.label_settings = UIStyle.ls(24, Color("f6c445") if got else Color("fff8e7"), 6, UIStyle.INK if got else Color(UIStyle.INK, 0.45))
		row.add_child(st)
		var tx := Label.new()
		tx.text = String(g[0])
		tx.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tx.label_settings = UIStyle.ls(22, UIStyle.INK if got else Color(UIStyle.INK, 0.55))
		row.add_child(tx)

## 最後一小關打贏的那一刻，家豪常常正要（或正在）走去拿場上的星星：共用的過關卡一出來，玩家就按 Enter 走了，
## 第三顆星沒拿到（評審）。所以家豪去拿星星的這一段先不出卡片（Enter 也就不會接），底下一行字說他去拿星星了；
## 拿到（小特寫播完）、或確定拿不到（路沒接好、等太久）之後才出卡片
const FETCH_NOTE := "家豪去拿星星了…"
const FETCH_MAX := 15.0          # 最多等幾秒（卡在哪裡走不到的話，還是要出卡片）
var _card_wait := false          # 過關卡在等家豪拿星星
var _card_wait_t := 0.0

func _show_summary() -> void:
	if outcome == "win" and _next_stage() <= 0 and _fetching_final_star():
		if not _card_wait:
			_card_wait = true
			_card_wait_t = 0.0
			toast(FETCH_NOTE, FETCH_MAX + 1.0)
		_summary_panel.visible = false
		return
	if _card_wait:
		_card_wait = false
		toast("", 0.0)
	super()

## 家豪是不是正在去拿最後一關的星星（或正在播拿到的小特寫）
func _fetching_final_star() -> bool:
	if _card_wait_t >= FETCH_MAX:
		return false
	if _cut_t > 0.0:
		return true
	return not _star_done and (_star_ready() or _star_stage == 1 or _star_stage == 2)

## 每一畫面：等的那件事結束了就把卡片叫出來
func _tick_card_wait(dt: float) -> void:
	if not _card_wait:
		return
	_card_wait_t += dt
	if not _fetching_final_star():
		_show_summary()

## 最後一關：星星要過關後自己想辦法拿（先用神蹟搭橋），過關卡卻已經寫「完成 ▶ Enter」，玩家會直接按掉
## （評審第 4、5 輪）。還沒拿到星星：卡片上寫一行怎麼拿，道具格也留著（還要用神蹟）；拿到之後卡片會重做
func _star_pending_after_win() -> bool:
	return outcome == "win" and _next_stage() <= 0 and not _star_done

func _win_note() -> String:
	if not _star_pending_after_win():
		return ""
	var n := _stage_no()
	var where: String = STAR_WHERE[n - 1] if n >= 1 and n <= STAR_WHERE.size() else ""
	return "還能去拿星星（%s）：用神蹟搭一條路讓家豪走過去" % where if where != "" else "還能去拿星星：用神蹟搭一條路讓家豪走過去"

func _win_keeps_hud() -> bool:
	return _star_pending_after_win()

## 過關卡（共用的，最後一小關才會出現）也列同一份星星
func _result_stars() -> Array:
	_tick_goals()          # 結算卡在打贏的那一刻就建好：先把「過關」記上，卡片上才會亮
	var out: Array = []
	for g in _stage_goals():
		out.append({"text": String(g[0]), "got": bool(g[1])})
	return out

## 輸了：晚餐畫面上不要還掛著左上角的星星紙卡（評審：輸了還看得到亮著的星，以為有拿到）
func _show_defeat() -> void:
	var reveal := not defeat_shown
	super()
	if reveal and _dinner_song:
		_dinner_song.play()
	if _star_layer:
		_star_layer.visible = false

func _hide_defeat() -> void:
	super()
	if _dinner_song:
		_dinner_song.stop()
	if _star_layer:
		_star_layer.visible = true

## 每一畫面：星星飛起來的動畫、過場時的鏡頭、左上角的星星紙卡
func _tick_star_view(dt: float) -> void:
	if _star_rows == null:
		_build_star_card()
	_refresh_star_card()
	var node: Node3D = world.star_node(_stage_no())
	if _star_fx >= 0.0 and node and is_instance_valid(node):
		_star_fx += dt
		var k := clampf(_star_fx / (STAR_CUT * 0.85), 0.0, 1.0)
		# 星星飛到家豪頭上，轉得很快、先變大再縮小不見
		node.global_position = bird.pos + Vector3(0.0, bird.air + 1.6 + 1.4 * k, 0.0)
		node.rotate_y(dt * 14.0)
		node.scale = Vector3.ONE * (1.0 + sin(k * PI) * 0.9) * (1.0 - smoothstep(0.8, 1.0, k))
		if k >= 1.0:
			node.visible = false
			_star_fx = -1.0
	if _cut_t > 0.0:
		# 小過場的計時放在這裡（每一畫面都會跑）：時間到一定把鏡頭還給玩家，不會因為戰局那邊沒繼續叫就卡住
		_cut_t -= dt
		if _cut_t <= 0.0:
			_end_star_cut()
	if _cut_t > 0.0 and player:
		# 鏡頭借走：擺在家豪斜前方，看著他和頭上的星星（被擋住的話轉到看得到的角度）
		var at := bird.pos + Vector3(0.0, bird.air + 1.8, 0.0)
		var off := Vector3(CUT_OFF.x, 0.0, CUT_OFF.z).rotated(Vector3.UP, _cut_turn.x) + Vector3(0.0, CUT_OFF.y + _cut_turn.y, 0.0)
		var from := at + off
		var d := at - from
		player.global_position = from - Vector3(0.0, 1.65, 0.0)
		player.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
		player.set("velocity", Vector3.ZERO)
		var head := player.get_node_or_null("Head") as Node3D
		if head:
			head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())

## 過關之後：星星拿得到就先去拿（走過去 → 小過場 → 走回來），然後走到出口的第一個點等著；
## 可以走了就沿著路走完（踩在樹幹、石階上面），走完就接下一小關
func _walk_exit(dt: float) -> void:
	if _crossed:
		return
	# 先去拿星星（已經走上橋／石階的話就不回頭了）
	if _fetch_star(dt, _exit_i <= 1):
		return
	var path := _exit_path()
	if path.is_empty():
		return
	if _exit_i >= path.size():
		_crossed = true
		_go_next()
		return
	if _exit_i >= 1 and not _exit_open():
		return
	var target := path[_exit_i]
	var to := Vector2(target.x - bird.pos.x, target.z - bird.pos.z)
	var step := EXIT_SPEED * dt
	if to.length() <= step:
		bird.pos = Vector3(target.x, 0.0, target.z)
		_exit_i += 1
	else:
		var d := to.normalized()
		bird.pos += Vector3(d.x, 0.0, d.y) * step
		bird.yaw = atan2(d.x, d.y)
	# 腳踩的高度：照路上寫的高度走，但不會比地面低（樹幹底下是河、石階比斜坡高一點）
	var gy: float = world.height_at(bird.pos.x, bird.pos.z)
	var want := gy
	if _exit_i >= 1:
		var a := path[_exit_i - 1]
		var b := path[mini(_exit_i, path.size() - 1)]
		var seg := Vector2(b.x - a.x, b.z - a.z)
		var t := clampf(Vector2(bird.pos.x - a.x, bird.pos.z - a.z).dot(seg) / maxf(seg.length_squared(), 0.001), 0.0, 1.0)
		want = maxf(lerpf(a.y, b.y, t), gy)
	bird.pos.y = gy
	bird.air = want - gy

## 家豪走去拿星星：走過去 → 小過場 → 走回來。回傳 true = 這一步在忙這件事（別的先不要做）。
## may_start = 現在可不可以出發（星星要拿得到才會真的出發）。過關前、過關後都可以叫。
func _fetch_star(dt: float, may_start: bool) -> bool:
	if _cut_t > 0.0:
		return true        # 正在播拿到星星的小過場（計時在 _tick_star_view 裡，不管有沒有人叫這個函式都會走完）
	if _star_stage == 0 and not _star_done and _star_ready() and may_start:
		_star_route = _star_path()
		_star_i = 0
		_star_stage = 1
	if _star_stage != 1 and _star_stage != 2:
		return false
	if _star_i >= _star_route.size():
		if _star_stage == 1:
			_collect_star(true)
			_star_route = _star_back()
			_star_i = 0
			_star_stage = 2
		else:
			_star_stage = 3
			_exit_i = 0        # 回到出口的路重新走
		return true
	var prev: Vector3 = _star_route[_star_i - 1] if _star_i > 0 else Vector3(bird.pos.x, world.height_at(bird.pos.x, bird.pos.z) + bird.air, bird.pos.z)
	if _move_bird(_star_route[_star_i], prev, dt):
		_star_i += 1
	return true

# ---------------------------------------------------------------- 夜晚（不是道具：按住右鍵就是晚上）

const NightIcon := preload("res://levels/liuchiyu/items/night_item.gd")      # 只借它的月亮圖示
const NIGHT_SLOT := 74.0         # 夜晚那一格多大（跟技能欄的卡片一樣大）
const NIGHT_GAP := 34.0          # 跟道具欄隔多遠

## 夜視標記畫在光圈之上，文字維持螢幕尺寸，不跟著 3D 物件縮小。
class NightGuide extends Control:
	const WIND := Color("7af1d5")
	const BOLT := Color("ffda72")
	const INK := Color("101d30")
	var markers: Array = []
	var caption := ""
	var bottom := 72.0
	var bubble := StyleBoxFlat.new()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bubble.set_corner_radius_all(12)
		bubble.set_border_width_all(2)
		bubble.bg_color = Color(INK, 0.96)

	func _tag(at: Vector2, msg: String, tint: Color, fs: int) -> void:
		var font := UIStyle.font()
		var w := font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var rect := Rect2(at - Vector2(w * 0.5 + 11, fs * 0.5 + 7), Vector2(w + 22, fs + 14))
		bubble.border_color = tint
		draw_style_box(bubble, rect)
		var baseline := (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
		draw_string(font, at + Vector2(-w * 0.5, baseline), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tint)

	func _draw() -> void:
		for pair in markers:
			var at: Vector2 = pair[0]
			var color: Color = pair[2]
			var above := at - Vector2(0, 42)
			draw_line(above, at, INK, 6, true)
			draw_line(above, at, color, 3, true)
			draw_circle(at, 7.0, INK)
			draw_circle(at, 4.0, color)
			_tag(above, pair[1], color, 20)
		if not caption.is_empty():
			_tag(Vector2(size.x * 0.5, size.y - bottom), caption, Color("fff7df"), 25)

var _night_guide: NightGuide

func _mark_night(p: Vector3, label: String, thunder := false) -> void:
	if not _eye().is_position_behind(p):
		_night_guide.markers.append([_eye().unproject_position(p), label, NightGuide.BOLT if thunder else NightGuide.WIND])

func _night_targets() -> String:
	return ""

func _update_night_guide(held: bool) -> void:
	_night_guide.visible = held and not _camera_borrowed()
	if not _night_guide.visible:
		return
	_night_guide.markers.clear()
	if _held_id() == "wind":
		for patch in _sand:
			if patch.cd <= 0.0:
				_mark_night(patch.pos, "沙地")
	_night_guide.caption = _night_targets()
	_night_guide.bottom = 113.0 if _note_t > 0.0 else 72.0
	_night_guide.queue_redraw()

## 夜晚按鈕和道具介紹共用同一張紙卡，避免圖示和落點大小不一致。
class ItemCard extends Panel:
	var frame := StyleBoxFlat.new()
	var icon: TextureRect

	func _init(tex: Texture2D) -> void:
		custom_minimum_size = Vector2(NIGHT_SLOT, NIGHT_SLOT)
		size = Vector2(NIGHT_SLOT, NIGHT_SLOT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		pivot_offset = size * 0.5
		frame.border_color = UIStyle.INK
		frame.set_border_width_all(3)
		frame.border_width_bottom = 5
		frame.bg_color = Color(1.0, 0.973, 0.906)
		frame.set_corner_radius_all(14)
		frame.shadow_color = Color(0, 0, 0, 0.28)
		frame.shadow_size = 5
		frame.shadow_offset = Vector2(2, 4)
		add_theme_stylebox_override("panel", frame)
		var sticker := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.36, 0.27, 0.2, 0.92)
		sb.set_corner_radius_all(29)
		sticker.add_theme_stylebox_override("panel", sb)
		sticker.size = Vector2(58.0, 58.0)
		sticker.position = Vector2((NIGHT_SLOT - 58.0) * 0.5, (NIGHT_SLOT - 58.0) * 0.5 + 2.0)
		sticker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(sticker)
		icon = TextureRect.new()
		icon.texture = tex
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.size = Vector2(44.0, 44.0)
		icon.position = Vector2((NIGHT_SLOT - 44.0) * 0.5, (NIGHT_SLOT - 44.0) * 0.5 + 2.0)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)

var _night_slot: ItemCard

## 按住滑鼠右鍵的時候是晚上，放開就變回白天（什麼時候都可以按，不用切道具）。
## 晚上可以互動的東西會發出極光（見 _tick_glow）。畫面下方道具欄旁邊另外有一格月亮，按著的時候會亮起來
func _tick_night() -> void:
	if world == null or world.get("night") == null:
		return
	# 不必等教學播完。剛進關就開打的玩家也能立即查看提示。
	var held: bool = not _leaving and not defeat_shown and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if held and not _night_shown:
		_night_shown = true
		if help_popup:
			help_popup.set_pages(_tutorial_pages())
	if held != world.night:
		world.night = held
		world._apply_time()
	if _hotbar == null:
		return
	if _night_slot == null:
		# 跟共用的技能欄（scripts/ui/hotbar.gd）同一種手帳風格：米色圓角紙卡、深色描邊、底下一點陰影，
		# 中間一顆咖啡色圓貼紙放圖示；按住的時候跟「選中的道具」一樣變成紅框、往上浮一點
		var layer := CanvasLayer.new()
		layer.layer = 20
		add_child(layer)
		_night_guide = NightGuide.new()
		layer.add_child(_night_guide)
		_night_slot = ItemCard.new(NightIcon.new().icon)
		layer.add_child(_night_slot)
		# 按鍵：一顆小小的鍵帽貼在卡片底下（跟畫面右下角「H 操作說明」那一排同一種樣子）
		var key := Label.new()
		key.text = "按住右鍵"
		key.add_theme_font_size_override("font_size", 17)
		key.add_theme_color_override("font_color", UIStyle.INK)
		var kb := StyleBoxFlat.new()
		kb.bg_color = Color(1.0, 0.973, 0.906)
		kb.border_color = UIStyle.INK
		kb.set_border_width_all(2)
		kb.border_width_bottom = 3
		kb.set_corner_radius_all(6)
		kb.content_margin_left = 6.0
		kb.content_margin_right = 6.0
		kb.content_margin_top = 0.0
		kb.content_margin_bottom = 1.0
		key.add_theme_stylebox_override("normal", kb)
		key.position = Vector2(-8.0, -10.0)
		key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_night_slot.add_child(key)
	# 放在道具欄右邊、隔開一段，跟道具欄底部對齊
	var hb_w: float = maxf(_hotbar.size.x, float(items.size()) * 84.0 + 4.0)
	# 跟技能欄的卡片對齊（卡片在 84 的格子裡上下各縮 5）；按住時往上浮 7，跟選中的道具一樣
	_night_slot.position = _hotbar.global_position + Vector2(hb_w + NIGHT_GAP, 2.0 + 5.0 - (7.0 if held else 0.0))
	if _hero_card:
		# 家豪的愛心紙片排在「夜晚」那一格的右邊
		_hero_card.offset_left = _night_slot.position.x + NIGHT_SLOT + 18.0
	# 輸了（畫面下半變黑、顯示「家豪被抓去當晚餐了」）的時候技能欄會收起來，這一格也跟著收
	_night_slot.visible = _hotbar.is_visible_in_tree() and not _leaving and not defeat_shown
	_night_slot.modulate.a = 1.0 if _night_shown else 0.0        # 還沒介紹到夜晚之前先藏著
	_night_slot.frame.border_color = UIStyle.accent() if held else UIStyle.INK
	_night_slot.frame.set_border_width_all(4 if held else 3)
	_night_slot.frame.border_width_bottom = 6 if held else 5
	_update_night_guide(held)

# ---------------------------------------------------------------- 家豪不踩水（水灘、湖）

var _slide_sign := 1.0           # 現在往哪一邊繞
var _slide_keep := 0.0           # 還要維持這一邊多久（秒）
const POOL_SLIDE := 4.6          # 被水擋住的時候，沿著岸邊繞過去的速度

## 家豪現在想去哪（被水擋住的時候往哪一邊繞）。預設是他正在追的敵人；各小關可以覆寫
func _bird_goal() -> Variant:
	if bird.target != null and (bird.target as Fighter).alive():
		return (bird.target as Fighter).pos
	return null

## 家豪走進第 n 小關的水池範圍就把他推回岸上，同時沿著岸邊往「離目標比較近」的那一側繞過去，
## 所以目標在水的另一邊的時候，他會繞著水走，不會頂著岸邊卡住。每 1/60 秒叫一次
func _keep_bird_dry(n: int, dt: float) -> void:
	_slide_keep = maxf(_slide_keep - dt, 0.0)
	if not bird.alive() or bird.state == "fly":
		return
	if _star_stage == 1 or _star_stage == 2 or _cut_t > 0.0:
		return        # 正踩著樹幹／石頭去拿星星
	if not world.in_pool(n, bird.pos.x, bird.pos.z, 0.35, true):
		return
	var c: Vector3 = bird.pos
	var best := INF
	for pool in world.zone_pools(n):
		var d: float = flat_dist(bird.pos, pool.center)
		if d < best:
			best = d
			c = pool.center
	var out := Vector3(bird.pos.x - c.x, 0.0, bird.pos.z - c.z)
	out = out.normalized() if out.length() > 0.05 else Vector3.RIGHT
	var q := bird.pos
	for i in 120:
		if not world.in_pool(n, q.x, q.z, 0.35, true):
			break
		q += out * 0.1
	# 沿著岸邊繞：兩個方向挑離目標近的那一邊（沒有目標就照他現在面對的方向）。
	# 選了一邊就一直繞同一邊（不然目標剛好在正對面的時候會左右搖擺）；那一邊被場地邊界擋住就換另一邊
	var tan := Vector3(-out.z, 0.0, out.x)
	var goal = _bird_goal()
	var want := Vector3(sin(bird.yaw), 0.0, cos(bird.yaw))
	if goal != null:
		want = Vector3((goal as Vector3).x - q.x, 0.0, (goal as Vector3).z - q.z)
	if want.length() > 0.1:
		var side: float = want.normalized().dot(tan)
		if _slide_keep <= 0.0 or absf(side) > 0.75:
			_slide_sign = 1.0 if side >= 0.0 else -1.0
		_slide_keep = 1.0
		tan *= _slide_sign
		var raw: Vector3 = q + tan * POOL_SLIDE * dt
		var slid: Vector3 = world.clamp_play(raw)
		if flat_dist(raw, slid) > 0.01:
			_slide_sign = -_slide_sign        # 這一邊是場地邊界：換另一邊繞
		q = slid
		bird.yaw = atan2(tan.x, tan.z)
	bird.pos = ground(q)
	bird.air = 0.0
	bird.kb_vel = Vector3.ZERO

# ---------------------------------------------------------------- 鏡頭跟著家豪（第三人稱）

const FOLLOW_BACK := 6.0         # 鏡頭在家豪後面多遠
const FOLLOW_UP := 3.4           # 比家豪高多少

var _follow_pos = null           # 跟拍時鏡頭現在的位置（慢慢跟上，不會一頓一頓）

## 把鏡頭（玩家）擺在 from、看著 at
func _aim_camera(from: Vector3, at: Vector3) -> void:
	if player == null:
		return
	var d := at - from
	player.global_position = from - Vector3(0.0, 1.65, 0.0)
	player.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
	player.set("velocity", Vector3.ZERO)
	var head := player.get_node_or_null("Head") as Node3D
	if head:
		head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())

## 家豪背後斜上方，準心落在他前面的地上（一進場、從 Tab 俯看切回來都站在這裡）；被樹、石頭擋住就轉一點
func _behind_bird() -> Transform3D:
	var fwd := Vector3(sin(bird.yaw), 0.0, cos(bird.yaw))
	var at := bird.pos + Vector3(0.0, bird.air, 0.0)
	var turn := _clear_turn(at + Vector3.UP, -fwd, START_BACK, START_UP)
	var back := (-fwd).rotated(Vector3.UP, turn.x)
	var eye := at + back * START_BACK + Vector3(0.0, START_UP + turn.y, 0.0)
	eye.y = maxf(eye.y, world.height_at(eye.x, eye.z) + 1.2)        # 不要鑽進地裡
	return Transform3D(Basis.looking_at(at - back * START_AHEAD + Vector3(0.0, 0.8, 0.0) - eye), eye)

# ---------------------------------------------------------------- 帶路：現在該做什麼、鏡頭該看哪裡（見 island_guide.gd）

const IslandGuide := preload("res://levels/liuchiyu/island_guide.gd")
var guide: IslandGuide

## 自動測試不帶（測試要的話設 liuchiyu_guide_force）
func _guide_on() -> bool:
	return not _automated_run() or Engine.has_meta("liuchiyu_guide_force")

func _start_guide() -> void:
	guide = IslandGuide.new()
	guide.name = "IslandGuide"
	add_child(guide)
	guide.setup(self, _stage_no(), _guide_finds())

## 這一小關可以發現的事：[[名字, 發現了什麼], ...]（紙條右邊的格子）
func _guide_finds() -> Array:
	return []

## 現在動得了的東西在哪裡（給線索的時候全部閃一下）
func guide_spots() -> Array:
	var out: Array = []
	for k in _sand.size():
		if _sand[k].cd <= 0.0 and flat_dist(_sand[k].pos, bird.pos) < 40.0:
			out.append(_sand[k].pos + Vector3.UP * 0.3)
	return out

## 輸了的提示：第一次輸只給方向，再輸才講做法（第一次輸的時候 lost 還沒加上去）
func _lost_tip(think: String, answer: String) -> String:
	return "想一想：" + think if guide and int(guide.lost.get(_stage_no(), 0)) == 0 else "提示：" + answer

## 準備時先提示右鍵看機關，放開後再提示開始。玩家也可以直接開打。
func _prepare_guide(start_tip: String) -> Dictionary:
	if not _knows("peek"):
		var tip := "會標出哪些東西可以用風去動" if _stage_no() == 1 else "看看場上有哪些機關可以用"
		return {"id": "peek", "key": "右鍵", "say": "按住看看", "why": tip}
	return {"id": "start", "key": "Enter", "say": "開始", "why": start_tip}

## 現在最該做的一件事（格式見 island_guide.gd）；沒有就回傳空的。各小關覆寫
func guide_move() -> Dictionary:
	return {}

func guide_did(id: String) -> void:
	if guide:
		guide.did(id)

func _knows(id: String) -> bool:
	return guide == null or guide.knows(id)

## 對著沙地 k 吹：k 附近有還看得見的敵人才值得
func _sand_foes(k: int) -> Array:
	if _sand[k].cd > 0.0:
		return []
	return enemies.filter(func(f): return f.alive() and not f.data.get("hidden", false) and not _sand_immune.has(f) \
		and f.kind != "gate" and flat_dist(f.pos, _sand[k].pos) <= SAND_REACH - 0.5)

## 附近最多人的那塊沙地；沒有就 -1
func _best_sand() -> int:
	var best := -1
	var most := 0
	for k in _sand.size():
		var n := _sand_foes(k).size()
		if n > most:
			most = n
			best = k
	return best

func _sand_move(id: String, k: int, why: String, ok: String) -> Dictionary:
	var c: Vector3 = _sand[k].pos
	return {"id": id, "item": "wind", "p": c, "at": c + Vector3.UP * 0.2, "r": float(_sand[k].r), "what": "沙地",
		"hit": func() -> bool: return _held_id() == "wind" and _sand_at(_aim_p()) == k,
		"why": why, "ok": ok, "see": 2.0, "also": _foe_points(2)}

func _foe_points(n: int) -> Array:
	var list := enemies.filter(func(f): return f.alive() and not f.data.get("hidden", false) and f.kind != "gate")
	list.sort_custom(func(a, b): return flat_dist(a.pos, bird.pos) < flat_dist(b.pos, bird.pos))
	return list.slice(0, n).map(func(f): return f.pos + Vector3.UP * 1.2)

## 帶路要玩家看某個東西：現在看不清楚的話，鏡頭自己飛到看得清楚的地方
## （回傳 false＝鏡頭正在忙，等一下再來）
func guide_look(m: Dictionary) -> bool:
	if hero_view.busy or view.busy:
		return false
	if view.overview:
		if _clear_on_screen(m.at):
			return true
		_leave_overview()
	var pts: Array = [m.at, bird.pos + Vector3(0.0, bird.air + 1.0, 0.0)] if not m.get("alone", false) else [m.at]
	pts.append_array(m.get("also", []))
	var vs := get_viewport().get_visible_rect().size
	if pts.all(_clear_on_screen) and _eye().unproject_position(m.at).y > vs.y * 0.2 and not _other_in_way(_eye().global_position, m.at, m.p):
		return true
	hero_view.following = false
	hero_view._live = false
	hero_view._go(_frame(pts, null, m.p))
	return true

func _clear_on_screen(p: Vector3) -> bool:
	var cam := _eye()
	if cam.is_position_behind(p) or cam.global_position.distance_to(p) > 48.0:
		return false
	var vs := get_viewport().get_visible_rect().size
	var q := cam.unproject_position(p)
	if q.x < vs.x * 0.24 and q.y < vs.y * 0.3:        # 左上角的目標卡底下
		return false
	return q.x > vs.x * 0.06 and q.x < vs.x * 0.94 and q.y > vs.y * 0.08 and q.y < vs.y * 0.82 and not world.view_blocked(cam.global_position, p)

## 把 pts 全部裝進畫面的鏡頭：繞一圈找樹、山坡擋到最少的那一邊。pts[0] 最重要
const FRAME_TURNS := [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2, 1.7, -1.7, 2.3, -2.3, PI]
const FRAME_PITCH := [-0.52, -0.72, -0.95]
const FRAME_RAYS := [Vector2(-0.75, 0.2), Vector2(0.75, 0.2), Vector2(-0.45, -0.25), Vector2(0.45, -0.25), Vector2(0.0, 0.1)]
const FRAME_NEAR := 11.0         # 離最近的東西至少這麼遠，角色才不會塞滿畫面

## 鏡頭是不是擠在樹叢、樹幹、大石頭裡
func _crowded(eye: Vector3) -> bool:
	var at := Vector2(eye.x, eye.z)
	for o in world.obstacles:
		var c: Vector2 = o[0]
		if at.distance_to(c) < float(o[1]) + 3.0 and eye.y < world.height_at(c.x, c.y) + 13.0:
			return true
	var cell := Vector2i(floori(at.x / world.OCC_CELL), floori(at.y / world.OCC_CELL))
	for cx in range(cell.x - 1, cell.x + 2):
		for cz in range(cell.y - 1, cell.y + 2):
			for o in world._occ.get(Vector2i(cx, cz), []):
				if at.distance_to(o[0]) < float(o[1]) + 1.8 and eye.y > float(o[2]) - 1.5 and eye.y < float(o[3]) + 1.5:
					return true
	return false

## 從 eye 指著 at 的時候，會不會先指到別的機關（點下去變成點到它）。own = 這個機關自己在哪
func _other_in_way(eye: Vector3, at: Vector3, own: Vector3) -> bool:
	for t in _aim_targets():
		var base: Vector3 = t.pos
		if flat_dist(base, own) < 1.0:
			continue
		var pair := Geometry3D.get_closest_points_between_segments(eye, at + (at - eye).normalized() * 3.0, base, base + Vector3.UP * float(t.h))
		if pair[0].distance_to(pair[1]) <= float(t.r) + 0.4:
			return true
	return false

func _frame(pts: Array, yaw: Variant = null, own: Variant = null) -> Transform3D:
	var base: float = yaw if yaw != null else player.global_rotation.y
	var lo: Vector2 = player.get("bounds_min")
	var hi: Vector2 = player.get("bounds_max")
	var best: Transform3D
	var least := INF
	for pitch: float in FRAME_PITCH:
		for a: float in FRAME_TURNS:
			var t: Transform3D = hero_view.fit_pose(pts, base + a, pitch, [0.16, 0.12, 0.24, 0.2])
			var z := t.basis.z
			var near := INF
			for p in pts:
				near = minf(near, (t.origin - (p as Vector3)).dot(z))
			t.origin += z * maxf(FRAME_NEAR - near, 0.0)
			var bad := absf(a) * 0.35 + near * 0.04 + (absf(pitch) - 0.52) * 1.2
			if bad >= least:
				continue
			if t.origin.x < lo.x or t.origin.x > hi.x or t.origin.z < lo.y or t.origin.z > hi.y:
				bad += 6.0
			if t.origin.y < world.height_at(t.origin.x, t.origin.z) + 1.5:
				bad += 8.0
			if bad < least and _crowded(t.origin):
				bad += 6.0
			for i in pts.size():
				if bad < least and world.view_blocked(t.origin, pts[i]):
					bad += 6.0 if i == 0 else 2.0
			if own != null and _other_in_way(t.origin, pts[0], own):
				bad += 5.0
			# 靠近鏡頭的地方也要空：不然前景一根大樹幹、一叢樹葉佔掉半個畫面
			for q: Vector2 in FRAME_RAYS:
				if bad < least and world.view_blocked(t.origin, t.origin + t.basis * Vector3(q.x, q.y, -1.0) * 11.0, 0.9):
					bad += 1.6
			if bad < least:
				least = bad
				best = t
	return best

## 一進場的鏡頭：家豪、敵人和這一關的機關都看得到（以前貼在家豪背後，風車、枯樹擋掉半個畫面，火山口在畫面外面）
func _start_view() -> Transform3D:
	var pts: Array = [bird.pos + Vector3.UP]
	for f in enemies:
		if not f.data.get("hidden", false) and f.kind != "knight":
			pts.append(f.pos + Vector3.UP * 1.5)
	pts.append_array(_start_points())
	return _frame(pts, bird.yaw + PI)

## 開場還要看得到的機關。各小關覆寫
func _start_points() -> Array:
	return []

func _end_star_cut() -> void:
	_cut_t = 0.0
	player.global_transform = _cut_back
	(player.get_node("Head") as Node3D).rotation.x = _cut_head
	player.velocity = Vector3.ZERO

const START_BACK := 7.8
const START_UP := 6.0
const START_AHEAD := 7.5
var _start_cam := false          # 一進場那一下擺過了沒（按 R 重來不搬玩家）

## 比一般俯視更靠近角色。北岸保留兩側機關，高原多留火山噴發的空間。
const FIGURE_SCALE := 1.32
const OVERVIEW_PITCH := 51.0
## 視角跟其他大關同一套：滑鼠轉、WASD 飛，按 C 跟著家豪／看全場（hero_view.gd），
## 按 Tab 俯看全場、游標放出來直接點機關（view_toggle.gd；俯看的構圖是下面的 _overview_pose）
const HeroView := preload("res://levels/forest/hero_view.gd")
var hero_view: Node

## 共用的 Tab 俯看，只換構圖
class IslandOverview extends "res://scripts/battle/view_toggle.gd":
	var overhead: Callable
	func overview_pose() -> Transform3D:
		return overhead.call()
	var beside: Callable
	func hero_pose() -> Transform3D:
		return beside.call()

func _build_view_toggle() -> void:
	view = IslandOverview.new()
	view.name = "ViewToggle"
	view.setup(player, camera, func() -> Vector3: return bird.pos if bird else player.global_position, _view_area)
	view.overhead = _overview_pose
	view.beside = _behind_bird
	view.on_click = _click
	view.blocked = _view_blocked
	add_child(view)
	view.changed.connect(func(_on: bool) -> void:
		_pointer = get_viewport().get_mouse_position()
		crosshair.visible = true)        # 俯看時圈圈跟著游標走，敵人的紅箭頭也畫在這一層
	hero_view = HeroView.new()
	hero_view.name = "HeroView"
	hero_view.setup(player, camera, func() -> Vector3: return bird.node.global_position if bird else player.global_position, _view_area)
	hero_view.pose = _crowd_pose
	hero_view.facing = func() -> float: return bird.yaw
	hero_view.running = func() -> bool: return phase != Phase.PREPARE
	hero_view.floor_y = func(x: float, z: float) -> float: return world.height_at(x, z)
	hero_view.foes = func() -> Array:
		var out := []
		for f in enemies:
			if f.alive() and not f.data.get("hidden", false):
				out.append(f.node.global_position)
		return out
	hero_view.blocked = func() -> bool: return _view_blocked() or view.busy or view.overview
	hero_view.yield_to = func() -> bool: return view.busy or view.overview
	hero_view.borrowed = _camera_borrowed
	hero_view.hush = func() -> bool: return _won() or _gift_playing()
	hero_view.clear_dist = _camera_clearance
	# 角色放大過、場地也比較大：離遠一點，準心從家豪頭頂上面過去
	hero_view.back = 7.8
	hero_view.up = 1.8
	hero_view.lift = 0.85
	hero_view.tilt = -0.49
	if _corner_keys and _corner_keys.get_child_count() > 0:
		if _tab_hint:                 # 角落只提一個視角按鍵；Tab 俯看寫在 H 的說明裡
			_tab_hint.queue_free()
			_tab_hint = null
		_corner_keys.get_child(0).add_child(hero_view.key_hint(17))
	add_child(hero_view)

func _view_blocked() -> bool:
	return _camera_borrowed() or _leaving or defeat_shown or (phase == Phase.ENDED and not _won())

## 現在畫面用的是哪一台鏡頭：俯看全場有自己的一台，其他時候是玩家的
func _eye() -> Camera3D:
	return view._cam if view and (view.overview or view.busy) else camera

## 過場要借鏡頭了，玩家還在俯看：直接收掉
func _leave_overview() -> void:
	if view == null or not (view.overview or view.busy):
		return
	view.overview = false
	view.busy = false
	camera.make_current()
	view._freeze_player(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	view.changed.emit(false)

## 按 C「看全場」飛到哪：從斜上方看家豪和附近的農夫；挑樹、山坡擋到最少人的那一邊
func _crowd_pose() -> Transform3D:
	var base: float = bird.yaw + PI if phase == Phase.PREPARE else player.global_rotation.y
	var best: Transform3D
	var least := INF
	for a: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, PI]:
		var p: Transform3D = hero_view.crowd_pose(base + a, 26.0, 12.0, 26.0)
		var bad := absf(a) * 0.4
		if world.view_blocked(p.origin, bird.pos + Vector3(0.0, bird.air + 1.0, 0.0)):
			bad += 4.0
		for f in hero_view.foes.call():
			if world.view_blocked(p.origin, f + Vector3(0.0, 1.2, 0.0)):
				bad += 0.8
		if bad < least:
			least = bad
			best = p
	return best

func _camera_clearance(at: Vector3, eye: Vector3) -> float:
	var reach := at.distance_to(eye)
	if not world.view_blocked(at, eye):
		return reach
	var lo := 0.0
	for i in 5:
		var mid := (lo + reach) * 0.5
		if world.view_blocked(at, at.move_toward(eye, mid)):
			reach = mid
		else:
			lo = mid
	return lo

func _overview_pose() -> Transform3D:
	var n := _stage_no() - 1
	var center: Vector3 = [Vector3(0, 1, 1.5), Vector3(2, 1, 2), Vector3(-6, 16, 3)][n]
	var vs := get_viewport().get_visible_rect().size
	var dist: float = [26.5, 30.5, 34.5][n]
	dist *= maxf(1.0, (16.0 / 9.0) * vs.y / vs.x)
	var pitch := deg_to_rad(OVERVIEW_PITCH)
	var eye := center + Vector3(0.0, sin(pitch), cos(pitch)) * dist
	return Transform3D(Basis.looking_at(center - eye), eye)

func _resize_overview() -> void:
	if view and view.overview:
		view._cam.global_transform = _overview_pose()

## 旁觀的玩家不能飛進海裡：鏡頭最低只能貼在海面上面一點
func _keep_above_sea() -> void:
	var low: float = world.sea_level - 0.8
	if player.global_position.y < low:
		player.global_position.y = low
		player.velocity.y = maxf(0.0, player.velocity.y)

## 家豪現在是不是正在走去下一小關（過橋／上石階）
func _walking_out() -> bool:
	return _won() and _next_stage() > 0 and not _leaving and _cut_t <= 0.0 \
		and (_star_stage == 0 or _star_stage == 3) and not _exit_path().is_empty() and _exit_open()

## 每 1/60 秒（和家豪走路同一個節奏，畫面才不會抖）：家豪走去下一小關的時候鏡頭跟在他後面
func _step_follow(dt: float) -> void:
	if player == null or bird == null:
		return
	var look := bird.pos + Vector3(0.0, bird.air + 1.0, 0.0)
	if not _walking_out():
		if _follow_pos != null:
			_follow_pos = null
			player.set_physics_process(true)        # 還給玩家自己飛
		return
	# 跟拍的時候玩家自己的移動先停掉（不然兩邊搶著改位置，畫面會抖）
	if _follow_pos == null:
		_leave_overview()
		_follow_pos = player.global_position + Vector3(0.0, 1.65, 0.0)
		_follow_look = look
		_follow_yaw = atan2(look.x - _follow_pos.x, look.z - _follow_pos.z)        # 從鏡頭現在的方向接著跟，不會一下子跳到家豪背後
		_follow_turn = Vector2.ZERO
		_follow_check = 0.0
		player.set_physics_process(false)
	# 看的點和鏡頭的位置都慢慢跟上：石階一階一階的高低、轉彎都被抹平
	_follow_look = _follow_look.lerp(look, clampf(dt * 5.0, 0.0, 1.0))
	_follow_yaw = lerp_angle(_follow_yaw, bird.yaw, clampf(dt * 2.0, 0.0, 1.0))
	var back := -Vector3(sin(_follow_yaw), 0.0, cos(_follow_yaw))
	# 家豪背後被樹幹、石頭擋住的話：每 0.2 秒找一次往旁邊轉一點／拉高一點、看得到他的位置
	_follow_check -= dt
	if _follow_check <= 0.0:
		_follow_check = 0.2
		_follow_turn = _clear_turn(_follow_look, back, FOLLOW_BACK, FOLLOW_UP, _follow_turn)
	var want: Vector3 = _follow_look + back.rotated(Vector3.UP, _follow_turn.x) * FOLLOW_BACK + Vector3(0.0, FOLLOW_UP + _follow_turn.y, 0.0)
	want.y = maxf(want.y, world.height_at(want.x, want.z) + 1.2)
	_follow_pos = (_follow_pos as Vector3).lerp(want, clampf(dt * 3.0, 0.0, 1.0))
	_aim_camera(_follow_pos, _follow_look)

var _follow_look := Vector3.ZERO  # 跟拍時鏡頭看的點（慢慢跟上）
var _follow_yaw := 0.0            # 跟拍時鏡頭在家豪的哪一邊（慢慢跟著家豪轉身）
var _follow_turn := Vector2.ZERO  # 為了避開擋住的東西：往旁邊轉幾弧度（x）、拉高幾公尺（y）
var _follow_check := 0.0          # 還要多久再檢查一次有沒有被擋住

## 自動擺的鏡頭要往旁邊轉多少才看得到 look（跟拍、拿星星的小特寫、測試截圖都用）：
## 從「look 的 dir 那一側、back 公尺外、高 up 公尺」開始，被樹幹、樹冠、石頭、地形擋住的話，
## 左右輪流多轉一點（最多轉半圈），還是不行就拉高一點再試一輪。回傳 Vector2(轉幾弧度, 拉高幾公尺)；
## 都被擋住就回傳 prefer（通常是原本的位置）。prefer 那個位置還看得到就繼續用它，鏡頭才不會左右亂跳
const CLEAR_TURNS := [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.2, -2.2, PI]
const CLEAR_LIFTS := [0.0, 2.5, 5.0]

func _clear_turn(look: Vector3, dir: Vector3, back: float, up: float, prefer := Vector2.ZERO) -> Vector2:
	if world == null or not world.has_method("view_blocked"):
		return prefer
	var d := Vector3(dir.x, 0.0, dir.z)
	d = d.normalized() if d.length() > 0.01 else Vector3(0.0, 0.0, 1.0)
	var tries: Array = [prefer]
	for lift in CLEAR_LIFTS:
		for a in CLEAR_TURNS:
			tries.append(Vector2(a, lift))
	for t in tries:
		var p: Vector3 = look + d.rotated(Vector3.UP, t.x) * back + Vector3(0.0, up + t.y, 0.0)
		p.y = maxf(p.y, world.height_at(p.x, p.z) + 1.2)
		if not world.view_blocked(p, look):
			return t
	return prefer

## 有人被沙子吹得睜不開眼睛（blow_sand() 會叫這個）：他頭上跳一個「看不見！」，下面的對話框說一句話（頭像是他）。
## 同一陣沙常常一次吹到兩三個人：台詞 SAND_SAY_GAP 秒內只說一次，而且輪流換說法；豪王有自己的台詞
const SAND_LINES := ["啊，沙子進到眼睛裡了！", "哇，什麼都看不到了！", "咳咳……誰在揚沙子？"]
const SAND_LINES_BY_KIND := {"knight": ["可惡，沙子跑進頭盔縫裡了！", "這頭盔……一點都不防沙！"]}
const SAND_SAY_GAP := 6.0
var _sand_said_t := -100.0       # 上一次說沙子台詞是戰局的第幾秒
var _sand_line_n := {}           # 每一種人說到第幾句了

func on_blinded(f: Fighter) -> void:
	if f.is_bird:
		_bird_dazed = 3.0        # 家豪大約東張西望這麼久
	else:
		pop_word("看不見！", f)
		feat_event("sand_knight" if f.kind == "knight" else "sand")
	if time - _sand_said_t < SAND_SAY_GAP and time >= _sand_said_t:
		return
	_sand_said_t = time
	var lines: Array = SAND_LINES_BY_KIND.get(f.kind, SAND_LINES)
	var k: int = _sand_line_n.get(f.kind, 0)
	_sand_line_n[f.kind] = k + 1
	say_as(f, String(lines[k % lines.size()]))

## 偷襲：共用程式只在畫面最下面跳一行小字，這裡把「偷襲！」放在被偷襲的人旁邊
func _sneak(f: Fighter) -> void:
	super(f)
	pop_word("偷襲！", f)

# ---------------------------------------------------------------- 戰鬥提示
## 沿用共用漫畫框的外觀、同字去重及同時兩個的限制，俯視時改用小尺寸並讓開人物。
const ComicPop := preload("res://scripts/ui/comic_pop.gd")
const POP_SCALE := 0.40
var _pops: Array[Dictionary] = []

func pop_word(text: String, who: Variant, dy := 2.7) -> void:
	if camera == null:
		return
	var f: Fighter = who if who is Fighter else null
	var at: Vector3 = f.pos + Vector3.UP * (f.air + dy) if f else who + Vector3.UP * dy
	var c: Control = ComicPop.spawn(self, _eye(), at, text)
	if not c:
		return
	# 不播放原本放大再彈回的動畫，第一幀就用小框。
	c.set_process(false)
	c.rotation = 0.0
	c.scale = Vector2.ONE * POP_SCALE
	_pops.append({"c": c, "text": text, "who": f, "at": at, "shift": Vector2.ZERO})
	_place_pops()
	var fade := c.create_tween()
	fade.tween_interval(0.65)
	fade.tween_property(c, "modulate:a", 0.0, 0.22)
	fade.tween_callback(c.queue_free)

func _place_pops() -> void:
	for i in range(_pops.size() - 1, -1, -1):
		var c = _pops[i].c
		if not is_instance_valid(c) or c.is_queued_for_deletion():
			_pops.remove_at(i)
	if _pops.is_empty():
		return
	var occupied: Array[Rect2] = []
	for f in all_fighters():
		if f.data.get("hidden", false) or not f.node.visible:
			continue
		var feet: Vector3 = f.pos + Vector3.UP * f.air
		if _eye().is_position_behind(feet):
			continue
		var head: Vector3 = feet + Vector3.UP * f.bar_y * FIGURE_SCALE
		var body := Rect2(_eye().unproject_position(feet), Vector2.ZERO).expand(_eye().unproject_position(head))
		occupied.append(body.grow_individual(24, 14, 24, 16))
	var area := get_viewport().get_visible_rect().grow_individual(-12, -12, -12, -115)
	for e in _pops:
		var c: Control = e.c
		var f: Fighter = e.who
		var point: Vector3 = f.pos + Vector3.UP * (f.air + f.bar_y * FIGURE_SCALE) if f else e.at
		c.visible = false
		if _eye().is_position_behind(point):
			continue
		var anchor := _eye().unproject_position(point)
		var box := c.size * POP_SCALE
		var above := Vector2(0, -box.y * 0.5 - 20)
		var side := Vector2(box.x * 0.5 + 32, 0)
		# 優先保留上一幀的位置，避免兩人交錯時文字來回跳。附近都有人就暫時隱藏。
		for shift in [e.shift, above, above + side, above - side, side, -side, above * 2.2]:
			if shift == Vector2.ZERO:
				continue
			var rect := Rect2(anchor + shift - box * 0.5, box)
			if not area.encloses(rect) or occupied.any(rect.intersects):
				continue
			c.position = rect.get_center() - c.pivot_offset
			c.visible = true
			e.shift = shift
			occupied.append(rect.grow(3))
			break

const DAZE_LEAVES := 5
var _daze_fx := {}               # 角色 → 他頭上那一圈葉子的節點
var _bird_dazed := 0.0

## 看不見的人（農夫是 blind_t > 0，家豪是剛被吹到那幾秒）頭上有一圈小葉子繞著轉，一眼就知道誰中了
func _tick_daze_fx(dt: float) -> void:
	if _bird_dazed > 0.0:
		_bird_dazed -= dt
	for f in all_fighters():
		var on: bool = f.alive() and ((f.is_bird and _bird_dazed > 0.0 and f.state == "linger") or (not f.is_bird and f.data.get("blind_t", 0.0) > 0.0))
		var node: Node3D = _daze_fx.get(f)
		if node == null or not is_instance_valid(node):
			if not on:
				continue
			node = Node3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(0.52, 0.3)
			# 微微發光的紅色（跟滿地的橘黃色落葉分得開）
			var cols := [Color(1.0, 0.22, 0.18), Color(1.0, 0.42, 0.30), Color(0.95, 0.12, 0.14)]
			for k in DAZE_LEAVES:
				var m := StandardMaterial3D.new()
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
				m.albedo_color = cols[k % cols.size()]
				var leaf := MeshInstance3D.new()
				leaf.mesh = qm
				leaf.material_override = m
				leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var a := TAU * float(k) / DAZE_LEAVES
				leaf.position = Vector3(cos(a) * 0.75, sin(a * 2.0) * 0.12, sin(a) * 0.75)
				leaf.rotation = Vector3(0.6, -a, 0.4)
				node.add_child(leaf)
			var glow := OmniLight3D.new()        # 一點點紅光照在頭上
			glow.light_color = Color(1.0, 0.25, 0.2)
			glow.light_energy = 1.2
			glow.omni_range = 2.6
			node.add_child(glow)
			world.add_child(node)
			_daze_fx[f] = node
		node.visible = on
		_daze_tint(f, on)
		if on:
			node.global_position = f.pos + Vector3(0.0, f.air + (1.4 if f.is_bird else 2.45), 0.0)
			node.rotate_y(dt * 5.0)

var _daze_mat: StandardMaterial3D
var _daze_tinted := {}

## 看不見的人整個身體也罩一層淡淡發光的紅色（一閃一閃）
func _daze_tint(f: Fighter, on: bool) -> void:
	if _daze_mat == null:
		_daze_mat = StandardMaterial3D.new()
		_daze_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_daze_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_daze_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_daze_mat.albedo_color = Color(1.0, 0.16, 0.10, 0.3)
		_daze_mat.next_pass = _outline_mat()        # 暈的時候紅框也還在
	_daze_mat.albedo_color.a = 0.22 + 0.12 * sin(float(Time.get_ticks_msec()) * 0.008)
	if f.node == null or f.is_bird or _daze_tinted.get(f, false) == on:
		return        # 家豪不蓋這層紅（他身上是綠框）
	_daze_tinted[f] = on
	var todo: Array = [f.node]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		if n is GeometryInstance3D:
			# 暈的時候蓋一層紅；不暈了要把紅框放回去（紅框也是用同一個 overlay 的位置）
			(n as GeometryInstance3D).material_overlay = _daze_mat if on else (_outline_for(f) if n is MeshInstance3D and _outlined.get(f, false) else null)
		for c in n.get_children():
			todo.append(c)

# ---------------------------------------------------------------- 敵人的紅框（被擋住也看得到）

const OUTLINE_COLOR := Color(1.0, 0.16, 0.10)       # 敵人：紅
const OUTLINE_HERO := Color(0.25, 0.95, 0.35)        # 家豪：綠
const OUTLINE_WIDTH := 0.07      # 敵人的框多粗（公尺）
const OUTLINE_HERO_WIDTH := 0.022   # 家豪的框細一點（他的模型比較圓，同樣的粗細看起來會很厚）
const OUTLINE_DASH := 11.0       # 家豪的框是斷斷續續的虛線：數字越大，一段一段越短

var _dash_tex: ImageTexture

var _outline_mats := {}          # 顏色 → 材質（同一種顏色的人共用一份）
var _outlined := {}              # 角色 → 現在有沒有框

## 角色身上的框：沿著整個人的輪廓描一圈線，隔著樹、石頭、山坡也看得到（只畫輪廓，不會蓋住他本人）。
## 敵人是紅色，家豪是綠色。做法是引擎內建的 stencil（模板）：
##   第一層：看不見，只在「這個人佔到的每一個像素」上做記號（被擋住的部分也記）
##   第二層：把模型往外長一圈、塗上顏色、不管前面有沒有東西擋都畫，但做過記號的地方不畫 → 只剩外面那一圈
## 兩層都是很簡單的材質，同一種顏色共用同一份，幾乎不花效能。
func _outline_mat(col: Color = OUTLINE_COLOR, width := OUTLINE_WIDTH, dashed := false) -> StandardMaterial3D:
	if _outline_mats.has(col):
		return _outline_mats[col]
	var ring := StandardMaterial3D.new()
	ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.albedo_color = col
	ring.grow = true
	ring.grow_amount = width
	if dashed:
		# 虛線：一張斜條紋的小貼圖（一半透明）順著身體貼上去，透明的地方不畫，框就斷成一段一段。
		# 條紋是貼在模型上的，角色走動、轉身的時候虛線跟著他，不會在畫面上亂跳
		if _dash_tex == null:
			var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
			for y in 16:
				for x in 16:
					img.set_pixel(x, y, Color(1, 1, 1, 1.0 if (x + y) % 16 < 9 else 0.0))
			_dash_tex = ImageTexture.create_from_image(img)
		ring.albedo_texture = _dash_tex
		ring.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		ring.uv1_triplanar = true
		ring.uv1_scale = Vector3.ONE * OUTLINE_DASH
		ring.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		ring.alpha_scissor_threshold = 0.5
	ring.no_depth_test = true
	ring.render_priority = 2
	ring.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
	ring.stencil_flags = BaseMaterial3D.STENCIL_FLAG_READ
	ring.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_NOT_EQUAL
	ring.stencil_reference = 1
	var mark := StandardMaterial3D.new()
	mark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mark.albedo_color = Color(1, 1, 1, 0.0)        # 完全透明：只做記號
	mark.no_depth_test = true
	mark.render_priority = 1
	mark.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
	mark.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
	mark.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_ALWAYS
	mark.stencil_reference = 1
	mark.next_pass = ring
	_outline_mats[col] = mark
	return mark

func _outline_for(f: Fighter) -> StandardMaterial3D:
	if f.is_bird:
		return _outline_mat(OUTLINE_HERO, OUTLINE_HERO_WIDTH, true)
	return _outline_mat(OUTLINE_COLOR)

## 每一畫面看一次：還活著、已經上場的敵人有紅框，家豪有綠框；倒下的、還沒上場的（飛機上的騎士）沒有
func _tick_outline() -> void:
	var all: Array = enemies.duplicate()
	if bird:
		all.append(bird)
	for f in all:
		if f.node == null or not is_instance_valid(f.node):
			continue
		var want: bool = f.alive() and not f.data.get("hidden", false)
		if _outlined.get(f, false) == want:
			continue
		_outlined[f] = want
		if _daze_tinted.get(f, false):
			continue        # 正在暈：overlay 現在是那層紅，框接在它後面，等不暈的時候再換回來
		var todo: Array = [f.node]
		while not todo.is_empty():
			var n: Node = todo.pop_back()
			if n is MeshInstance3D:
				(n as MeshInstance3D).material_overlay = _outline_for(f) if want else null
			for c in n.get_children():
				todo.append(c)

func _level_visuals() -> void:
	super()
	# 被電到僵住的時候，身體很快地左右抖（只是畫面上抖，實際位置沒動）
	if _stun_t > 0.0 and bird and bird.node and is_instance_valid(bird.node):
		var tt := float(Time.get_ticks_msec()) * 0.001
		(bird.node as Node3D).position += Vector3(sin(tt * 70.0), 0.0, cos(tt * 83.0)) * 0.05
	_tick_outline()
	_tick_daze_fx(1.0 / 60.0)
	_tick_glow()
	_tick_sand_highlight()

## 晚上會閃藍綠色的光的東西：[[節點, 現在還能不能互動], ...]，各小關自己列
func _glow_nodes() -> Array:
	return []

var _night_init := false

## 晚上的時候，還能互動的東西閃淡淡的藍綠色光（提示玩家哪些東西可以用技能）。
## 上一小關如果是晚上離開的，這一小關一開始也是晚上。
func _tick_glow() -> void:
	if not world.has_method("set_glow"):
		return
	if not _night_init:
		_night_init = true
		if Engine.get_meta("liuchiyu_night", false) and not world.night:
			world.night = true
			world._apply_time()
	for e in _glow_nodes():
		if e[0] != null and is_instance_valid(e[0]):
			world.set_glow(e[0], world.night and e[1] and not _leaving, e[2] if e.size() > 2 else null)

var _bird_portrait: Texture2D
var _farmer_portrait: Texture2D

# ---------------------------------------------------------------- 開打中擋在鏡頭前面的樹、石頭先藏起來

## 開打中，擋在鏡頭和家豪中間、而且離鏡頭不到 HIDE_NEAR 公尺的那一棵樹（或那塊石頭）先藏起來，不擋了再放回去
## （怎麼藏見 island_world.gd 的 hide_occluders）。每 HIDE_EVERY 秒查一次，查的只是幾個圓柱的算數
const HIDE_NEAR := 7.0
const HIDE_EVERY := 0.12
var _hide_t := 0.0

func _tick_hide_near(dt: float) -> void:
	if world == null or not world.has_method("hide_occluders"):
		return
	_hide_t -= dt
	if _hide_t > 0.0:
		return
	_hide_t = HIDE_EVERY
	var ids: Array = []
	if phase == Phase.RUNNING and bird and bird.alive() and camera and not _camera_borrowed() and not defeat_shown:
		ids = world.near_blockers(_eye().global_position, bird.pos + Vector3(0.0, bird.air + 0.6, 0.0), HIDE_NEAR)
	# 帶路正指著的東西也一樣：擋在前面的樹先藏起來
	if guide and guide.showing() and guide.now.has("at") and not _camera_borrowed():
		for id in world.near_blockers(_eye().global_position, guide.now.at, HIDE_NEAR):
			if not ids.has(id):
				ids.append(id)
		# 還有貼在鏡頭前面、從旁邊伸進畫面的樹葉
		var eye := _eye()
		for q: Vector2 in FRAME_RAYS:
			for id in world.near_blockers(eye.global_position, eye.global_position + eye.global_basis * Vector3(q.x, q.y, -1.0) * 9.0, HIDE_NEAR, 2):
				if not ids.has(id):
					ids.append(id)
	world.hide_occluders(ids)

# ---------------------------------------------------------------- 對話框不要壓在家豪身上

## 共用的對話框在畫面下方正中間。這個大關鏡頭常常在家豪後上方，他在畫面下半部的時候對話框剛好壓在他身上，
## 只露出頭頂（評審）。家豪的頭在畫面下面 45% 以內、而且在對話框左右那一段裡，就把對話框移到畫面上方；
## 回到畫面一半以上（或跑出那一段、跑出畫面）才移回下面。中間留一段、換過之後至少停一下，不會每一格跳來跳去
const DLG_LOW := 0.55            # 家豪的頭低於畫面這個高度（下面 45%）→ 對話框移到上面
const DLG_BACK := 0.48           # 回到這個高度以上 → 移回下面
const DLG_HOLD := 0.8            # 換過位置之後至少停幾秒
const DLG_TOP := 22.0            # 移到上面時離畫面頂多遠
const DLG_PIC_ROOM := 96.0       # 有配圖（拿破崙）的時候再往下一點：圖比框高，會往上超出框
var _dlg_top := false
var _dlg_hold := 0.0
var _dlg_bottom: Array = []      # 原本在下面的 [offset_top, offset_bottom]
var _dlg_applied := ""           # 現在套的是哪一種（"bottom"、"top"、"top_pic"），變了才改

func _tick_dialog_place(dt: float) -> void:
	if _dialog == null or camera == null or bird == null:
		return
	if _dlg_bottom.is_empty():
		_dlg_bottom = [_dialog.offset_top, _dialog.offset_bottom]
	_dlg_hold = maxf(_dlg_hold - dt, 0.0)
	var vs := get_viewport().get_visible_rect().size
	var head: Vector3 = bird.pos + Vector3(0.0, bird.air + 1.3, 0.0)
	var want := _dlg_top
	var now := false                   # 對話框正蓋著要點的東西：不等了，馬上讓開
	var sp := Vector2(-1.0, -1.0)
	if bird.alive() and not _eye().is_position_behind(head):
		sp = _eye().unproject_position(head)
	var on_screen := sp.x >= 0.0 and sp.y >= 0.0 and sp.x <= vs.x and sp.y <= vs.y
	if not on_screen or absf(sp.x - vs.x * 0.5) > DialogBox.W * 0.5 + 80.0:
		want = false
	elif _summary_panel and _summary_panel.visible:
		want = false       # 過關卡在右上角：對話框移上去會被卡片壓住一截（評審第 5 輪），留在下面
	elif sp.y > vs.y * DLG_LOW:
		want = true
	elif sp.y < vs.y * DLG_BACK:
		want = false
	if guide and guide.showing() and not (_summary_panel and _summary_panel.visible):
		want = true        # 帶路的紙條在下面：對話框站到上面，兩張不要疊在一起
		if guide.now.has("at") and not _eye().is_position_behind(guide.now.at):
			# 要點的東西也在上面：對話框留在下面，紙條站到它上面（見 island_guide 的 _place_strip）
			var q := _eye().unproject_position(guide.now.at)
			if absf(q.x - vs.x * 0.5) < DialogBox.W * 0.5 + 90.0 and q.y < DLG_TOP + DialogBox.H + (DLG_PIC_ROOM if _dialog.pic else 0.0) + 110.0:
				want = false
				now = not hero_view.busy
	# 對話框沒在顯示的時候可以馬上換；顯示中要等停夠久
	if want != _dlg_top and (_dlg_hold <= 0.0 or not _dialog.visible or now):
		_dlg_top = want
		_dlg_hold = DLG_HOLD
	var mode := ("top_pic" if _dialog.pic else "top") if _dlg_top else "bottom"
	if mode == _dlg_applied:
		return
	_dlg_applied = mode
	if _dlg_top:
		var y0 := DLG_TOP + (DLG_PIC_ROOM if _dialog.pic else 0.0)
		_dialog.anchor_top = 0.0
		_dialog.anchor_bottom = 0.0
		_dialog.offset_top = y0
		_dialog.offset_bottom = y0 + DialogBox.H
	else:
		_dialog.anchor_top = 1.0
		_dialog.anchor_bottom = 1.0
		_dialog.offset_top = float(_dlg_bottom[0])
		_dialog.offset_bottom = float(_dlg_bottom[1])

## 讓某個角色說一句話：對話框左邊的頭像換成他（共用的 say() 固定是家豪的頭像）
func say_as(f: Fighter, text: String) -> void:
	if _dialog == null:
		return
	if _bird_portrait == null:
		_bird_portrait = _dialog.portrait
	if f.is_bird:
		_dialog.portrait = _bird_portrait
		_dialog.say(text)
	else:
		_dialog.portrait = f.portrait if f.portrait else _make_farmer_portrait()
		_dialog.say("%s：%s" % [f.name, text])

## 共用的 say()（家豪說話、教學提示）：頭像要換回家豪
func say(text: String, pic: Texture2D = null) -> void:
	if _dialog and _bird_portrait:
		_dialog.portrait = _bird_portrait
	super(text, pic)

## 農夫的頭像：跟右上角敵人欄一樣的畫法（膚色的圓臉、草帽、紅帽帶、兩個眼睛、一條嘴），畫成一張圖
func _make_farmer_portrait() -> Texture2D:
	if _farmer_portrait:
		return _farmer_portrait
	var n := 96
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var skin := Color(0.96, 0.78, 0.62)
	var hat := Color(0.92, 0.82, 0.55)
	var dark := Color(0.12, 0.10, 0.10)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var c := Color(0, 0, 0, 0)
			if p.distance_to(Vector2(48, 56)) <= 30.0:
				c = skin
			if p.distance_to(Vector2(36, 52)) <= 4.0 or p.distance_to(Vector2(60, 52)) <= 4.0:
				c = dark
			if Rect2(38, 68, 20, 4).has_point(p):
				c = Color(0.55, 0.30, 0.25)
			if Rect2(8, 24, 80, 10).has_point(p) or Rect2(26, 4, 44, 22).has_point(p):
				c = hat
			if Rect2(26, 19, 44, 6).has_point(p):
				c = Color(0.80, 0.25, 0.20)
			if c.a > 0.0:
				img.set_pixel(x, y, c)
	_farmer_portrait = ImageTexture.create_from_image(img)
	return _farmer_portrait

## 換關之前呼叫：各小關把自己的機關現在的樣子記下來（world.remember_zone(第幾關, {...})），
## 這樣到了下一關回頭看，倒的樹還是倒的、滾石還在它停的地方
func _save_state() -> void:
	pass

## 過關之後畫面最上面那一行寫什麼（告訴玩家接下來往哪走）
func _next_hint() -> String:
	return "家豪正在前往下一關"

## 過關之後玩家按左鍵：共用程式這時候已經把道具鎖住了，這裡直接叫手上那個「按一下」型的道具
## 例如打贏後點枯樹搭橋。
func _post_win_click(p: Vector3) -> void:
	if selected < 0 or selected >= items.size() or _post_cd > 0.0:
		return
	var it = items[selected]
	if it.get("hold") == true:
		return
	_post_cd = minf(float(it.cooldown), 1.5)
	it.cast(self, p)
	if hands:
		hands.cast_pulse(it.id)

var _post_cd := 0.0        # 過關後按一下型道具的間隔

## 這個位置現在是不是剛淋過雨、還濕著（雷道具會問）
func is_wet_at(p: Vector3) -> bool:
	var r = item("rain")
	return r != null and r.is_wet(self, p)

var _pointer := Vector2.ZERO
var _gust_time := 0.0

func _aim_screen() -> Vector2:
	return _pointer if view and view.overview else get_viewport().get_visible_rect().get_center()

func _aim_ray() -> Vector3:
	return _eye().project_ray_normal(_aim_screen())

func _update_aim() -> void:
	aim_point = world.ray_ground(_eye().global_position, _aim_ray(), 200.0)

## 風只在點擊當下觸發一次，沙地向四周揚沙，各關的機關自行決定動作。
func gust(p: Vector3) -> void:
	_gust_time = 0.5
	if _sand_at(p) >= 0:
		blow_sand(p)
	else:
		on_wind(p)

func on_wind(_p: Vector3) -> void:
	pass

func _nearest_foe(p: Vector3) -> Fighter:
	var best: Fighter
	var dist := INF
	for f in enemies:
		if f.data.get("hidden", false) or not f.alive() or f.kind == "gate":
			continue
		var d := flat_dist(f.pos, p)
		if d < dist:
			dist = d
			best = f
	return best

# ---------------------------------------------------------------- 家豪被電到：僵在原地抖一下

const ZAP_STUN := 1.0            # 僵住多久（秒）
var _stun_t := 0.0               # 還要僵多久
var _stun_pos := Vector3.ZERO    # 僵在哪裡

## 讓家豪僵在原地一下（被電到的時候用）：這段時間他不會走、也不會被打飛，身體左右抖。
## 沒有這一下的話，他被電完馬上繼續往前走，看起來像沒事一樣。
func stun_bird(t: float = ZAP_STUN) -> void:
	if not bird.alive():
		return
	_stun_t = maxf(_stun_t, t)
	_stun_pos = ground(bird.pos)
	_stun_hold()

## 每 1/60 秒：僵住的時候把他釘在原地
func _tick_stun(dt: float) -> void:
	if _stun_t <= 0.0:
		return
	_stun_t -= dt
	if not bird.alive():
		_stun_t = 0.0
		return
	_stun_hold()

## 把家豪釘在原地：共用程式被打到會讓他拍翅飛開（或往後跳），這裡把那個動作取消掉，改成站在原地發愣
func _stun_hold() -> void:
	if bird.state in ["fly", "hop", "land"]:
		bird.set_state("linger")
	bird.pos = _stun_pos
	bird.kb_vel = Vector3.ZERO
	bird.air = 0.0

func _level_step(dt: float) -> void:
	super(dt)
	_tick_stun(dt)
	_tick_sand(dt)
	_star_touch()

# ---------------------------------------------------------------- 神不能直接干預凡人

const DIRECT_MSG := "神不能直接干預凡人"
const PERSON_R := 0.70           # 視線離人的身體多近算「直接指著他」

## 準心現在是不是直接指著某個人——敵人或家豪（視線穿過他的身體，而且他比地面近）。沒有就回傳 null。
## 道具裡寫 var no_direct := true 的（雷、風），指著人的時候不能施放；
## 玩家真的按下去的那一下，畫面中間才跳一行提示（平常指著人不會一直顯示，免得擋畫面）。
func _aimed_person() -> Fighter:
	if camera == null:
		return null
	_update_aim()
	var o := _eye().global_position
	var d := _aim_ray()
	var ground_t: float = (aim_point - o).length() if aim_point != null else INF
	var best: Fighter = null
	var best_t := INF
	# 跟拍時視線會擦過家豪的頭頂，讓準心對準他前方的場景。
	for f in all_fighters():
		if f == bird and hero_view.following:
			continue
		if not f.alive() or f.data.get("hidden", false):
			continue
		var h: float = maxf(1.9, f.bar_y * 0.85) * FIGURE_SCALE
		var y := 0.25
		while y <= h:
			var q: Vector3 = f.pos + Vector3(0.0, y, 0.0)
			var along := (q - o).dot(d)
			if along > 0.0 and along < best_t and along < ground_t + 0.6 and ((q - o) - d * along).length() <= PERSON_R:
				best_t = along
				best = f
			y += 0.3
	return best

## 手上的道具不能直接對人用、而且準心正指著人。
## 可以互動的東西優先：準心同時指到（或視線穿過人之後落在）樹、水池、沙地、火山這類東西，
## 就當成是對著那個東西用，不算直接干預——不然敵人剛好站在樹前面、站在水裡的時候都用不了。
func _direct_blocked() -> bool:
	if selected < 0 or selected >= items.size() or items[selected].get("no_direct") != true:
		return false
	if _aimed_person() == null:
		return false
	return not _aim_on_interactive()

## 手上的道具叫什麼（沒拿就是空字串）
func _held_id() -> String:
	return String(items[selected].id) if selected >= 0 and selected < items.size() else ""

## 俯視時前景樹梢容易蓋住後排。比較射線到各根樹幹的最短距離，
## 同樣接近時優先選根部靠近游標的那一棵。紅叉、變白與實際施放共用此判定。
func _target_under_pointer() -> Variant:
	var o := _eye().global_position
	var d := _aim_ray()
	var end := o + d * (o.distance_to(aim_point) + 3.0 if aim_point != null else 200.0)
	var best: Variant = null
	var score := INF
	for t in _aim_targets():
		var base: Vector3 = t.pos
		var pair := Geometry3D.get_closest_points_between_segments(o, end, base, base + Vector3.UP * float(t.h))
		var gap := pair[0].distance_to(pair[1])
		var rank := gap + 0.025 * (pair[1].y - base.y)
		if gap > float(t.r):
			continue
		if guide and guide.points_at(base):       # 提示正在指的東西優先（不然視線穿過樹、落在後面的水灘，就變成點到水灘）
			return base
		if rank < score:
			score = rank
			best = base
	return best

func _aim_hits_target() -> bool:
	_update_aim()
	return _target_under_pointer() != null

## 準心現在是不是指著手上這個道具可以互動的東西（指到的話，就算視線上有人也照樣可以用）。
## 這裡管共用的：_aim_targets() 列的東西、拿著風指到沙地。小關自己的水池之類的就覆寫，記得 or super()
func _aim_on_interactive() -> bool:
	if _aim_hits_target():
		return true
	return _held_id() == "wind" and _sand_at(_aim_p()) >= 0

# ---------------------------------------------------------------- 沙地（風吹沙子，沙子吹進眼睛）

const SAND_REACH := 7.0          # 以沙地為中心的半徑
const SAND_CD := 2.5             # 一塊沙地吹過之後，隔多久沙子才落定、可以再吹
const SAND_BLIND := 4.5          # 被沙子吹到之後幾秒看不見
const SAND_IMMUNE := 3.5         # 眼睛好了之後，這麼久之內不會再中
const SAND_SHADER := preload("res://levels/liuchiyu/shaders/oil_sand.gdshader")

var _sand: Array = []            # [{pos: 中心（已經貼地）, r: 半徑, cd: 還要幾秒才能再吹, node: 畫面上的那塊沙, mat: 它的材質, hl: 現在多亮}]
var _sand_immune := {}           # 每個人還要多久才會再中
var _sand_mesh: Mesh

## 每個小關的沙地（座標以那一小關自己的 (0, 0) 為準）：對著它吹風，沙子向四周散開，附近的人好幾秒看不見。
## 放在這裡而不是各小關的 battle.gd：別的小關的沙地也要畫出來（開場的島嶼預覽、從遠處看都看得到），只是吹不到。
const SAND_ZONES := {
	# 第一小關：盆地南側與東北側的巡邏路線旁
	1: [{"pos": Vector3(0.0, 0.0, 5.0), "r": 2.2}, {"pos": Vector3(4.5, 0.0, -3.0), "r": 2.0}],
	# 第三小關：場地中央與騎士落地處
	3: [{"pos": Vector3(0.0, 0.0, 2.5), "r": 2.4}, {"pos": Vector3(0.5, 0.0, 12.0), "r": 2.2}],
}

## 這一小關可以吹的沙地：[{"pos": Vector3(x, 0, z), "r": 半徑}, ...]。小關想自己擺可以覆寫
func _sand_specs() -> Array:
	return SAND_ZONES.get(_stage_no(), [])

## 把沙地鋪在地上（貼著地形起伏、邊緣不規則）。沙紋和顏色都在 oil_sand.gdshader 裡算，
## 每塊沙只有兩百多個三角形、沒有貼圖，幾乎不花效能。
## 這一小關的沙地可以吹；別的小關的也鋪出來，但只是遠遠看得到的景。
func _build_sand() -> void:
	_sand.clear()
	var old := world.get_node_or_null("SandPatches")
	if old:
		old.free()
	var root := Node3D.new()
	root.name = "SandPatches"
	world.add_child(root)
	var specs := _sand_specs()
	for k in specs.size():
		var made := _make_sand(root, ground(specs[k].pos), specs[k].r, float(k) * 7.3 + float(_stage_no()) * 3.1)
		made[0].name = "Sand%d" % (k + 1)
		_sand.append({"pos": made[0].position, "r": specs[k].r, "cd": 0.0, "node": made[0], "mat": made[1], "hl": 0.0})
	# 別的小關的沙地：換算成這一小關的座標再鋪
	var origins = world.get("ZONE_ORIGIN")
	if not (origins is Array):
		return
	for zone in SAND_ZONES:
		if zone == _stage_no() or zone < 1 or zone > origins.size() or _stage_no() < 1 or _stage_no() > origins.size():
			continue
		var shift: Vector2 = origins[zone - 1] - origins[_stage_no() - 1]
		var list: Array = SAND_ZONES[zone]
		for k in list.size():
			var at: Vector3 = list[k].pos + Vector3(shift.x, 0.0, shift.y)
			_make_sand(root, ground(at), list[k].r, float(k) * 7.3 + float(zone) * 3.1)

## 鋪一塊沙：回傳 [節點, 材質]
func _make_sand(root: Node3D, c: Vector3, r: float, seed_v: float) -> Array:
	var mat := ShaderMaterial.new()        # 每塊沙自己一份：變白的程度各自控制
	mat.shader = SAND_SHADER
	mat.set_shader_parameter("seed", seed_v)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 5
	var segs := 28
	var pts: Array = []        # pts[ring][seg] = [位置, 顏色]
	for ri in rings + 1:
		var row: Array = []
		for si in segs:
			var a := TAU * float(si) / segs
			# 邊緣忽遠忽近，輪廓才不會是正圓
			var edge := r * (1.0 + 0.16 * sin(a * 3.0 + seed_v * 1.7) + 0.09 * sin(a * 7.0 + 0.6))
			var rr := edge * float(ri) / rings
			var gp: Vector3 = ground(c + Vector3(cos(a) * rr, 0.0, sin(a) * rr))
			# 中間堆高一點點，像一小堆沙；最外圈貼地
			gp.y += 0.05 + 0.10 * (1.0 - float(ri) / rings)
			# 頂點顏色的紅色 = 離中心多遠（0～1），shader 用它畫深色的邊
			row.append([gp - c, Color(float(ri) / rings, 0.0, 0.0)])
		pts.append(row)
	for ri in rings:
		for si in segs:
			var sj := (si + 1) % segs
			var quad := [pts[ri][si], pts[ri + 1][si], pts[ri + 1][sj], pts[ri][sj]]
			for t in [0, 1, 2, 0, 2, 3]:
				st.set_color(quad[t][1])
				st.set_normal(Vector3.UP)
				st.add_vertex(quad[t][0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = c
	root.add_child(mi)
	return [mi, mat]

func _tick_sand(dt: float) -> void:
	for s in _sand:
		if s.cd > 0.0:
			s.cd -= dt
	for k in _sand_immune.keys():
		_sand_immune[k] -= dt
		if _sand_immune[k] <= 0.0:
			_sand_immune.erase(k)

## 準心 p 現在指著哪一塊沙地（-1 = 沒有）
func _sand_at(p: Vector3) -> int:
	for k in _sand.size():
		if flat_dist(p, _sand[k].pos) <= float(_sand[k].r) + 0.6:
			return k
	return -1

## 點擊沙地時，以沙地中心為圓心，附近敵人都會中招。
func blow_sand(p: Vector3) -> void:
	var k := _sand_at(p)
	if k < 0 or _sand[k].cd > 0.0:
		return
	var s: Dictionary = _sand[k]
	s.cd = SAND_CD
	_sand_burst(s)
	log_event("風揚起沙地%d的沙" % [k + 1])
	if phase != Phase.RUNNING:
		return
	guide_did("sand_boss" if enemies.any(func(f): return f.kind == "knight" and f.alive() and flat_dist(f.pos, _sand[k].pos) <= SAND_REACH) else "sand")
	for f in enemies:
		if f.data.get("hidden", false) or not f.alive() or _sand_immune.has(f):
			continue        # 還沒上場的人（例如還在飛機上的騎士）吹不到
		if flat_dist(s.pos, f.pos) <= SAND_REACH:
			_sand_immune[f] = SAND_BLIND + SAND_IMMUNE
			f.data["blind_t"] = SAND_BLIND
			log_event("%s被沙子吹進眼睛" % f.name)
			on_blinded(f)
	# 家豪不受沙子影響：只有附近的敵人會中招

## 沙子向四周散開（只是畫面效果）。
## 第一版是 260 顆不透明的大白方塊，三塊沙地一起吹的時候整個打架的畫面被蓋住；第二版改成小小的淡圓點，又淡到看不見（評審、美術）。
## 現在是少少幾十道細長的沙流：深一點的沙色、順著飛的方向拉長，細到擋不住後面的人
const SAND_STREAKS := 40
func _sand_burst(s: Dictionary) -> void:
	if _sand_mesh == null:
		var bm := BoxMesh.new()        # 細長的方條：長邊順著飛的方向（跟風的白線同一種做法）
		bm.size = Vector3(0.05, 0.75, 0.05)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.material = m
		_sand_mesh = bm
	var ps := CPUParticles3D.new()
	ps.mesh = _sand_mesh
	ps.amount = SAND_STREAKS
	ps.one_shot = true
	ps.explosiveness = 0.7
	ps.lifetime = 0.9
	ps.local_coords = false
	ps.particle_flag_align_y = true
	ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ps.emission_box_extents = Vector3(float(s.r) * 0.7, 0.2, float(s.r) * 0.7)
	ps.direction = Vector3.FORWARD
	ps.spread = 180.0
	ps.flatness = 1.0
	ps.initial_velocity_min = 7.0
	ps.initial_velocity_max = 11.0
	ps.gravity = Vector3(0.0, -2.0, 0.0)
	ps.scale_amount_min = 0.7
	ps.scale_amount_max = 1.4
	var g := Gradient.new()
	g.set_color(0, Color(0.66, 0.47, 0.22, 0.95))
	g.set_color(1, Color(0.58, 0.40, 0.18, 0.0))
	g.add_point(0.65, Color(0.64, 0.45, 0.21, 0.8))
	ps.color_ramp = g
	ps.position = s.pos + Vector3(0.0, 0.4, 0.0)
	fx_root.add_child(ps)
	ps.emitting = true
	ps.finished.connect(ps.queue_free)

## 拿著風、準心指到沙地（而且沙子已經落定）的時候，那塊沙蓋上一層白（跟滾石、風車、枯樹一樣，不閃），
## 讓玩家知道現在吹下去會有反應。沙本來就是淺色的，共用的那層淡白色蓋上去看不太出來，所以在 shader 裡蓋得稍微重一點。
## 晚上的時候，還能吹的沙地跟其他可以互動的東西一樣圍一圈極光。
func _tick_sand_highlight() -> void:
	if _sand.is_empty():
		return
	var can: bool = not _leaving and selected >= 0 and selected < items.size() and items[selected].id == "wind"
	var k := _sand_at(_aim_p()) if can else -1
	for i in _sand.size():
		var s: Dictionary = _sand[i]
		var want := 1.0 if (i == k and s.cd <= 0.0) else 0.0
		if s.hl != want:
			s.hl = move_toward(s.hl, want, 1.0 / 60.0 * 8.0)        # 很快地亮起來／暗下去，不會一格一格跳
			(s.mat as ShaderMaterial).set_shader_parameter("hl", s.hl)
		if world.has_method("set_glow"):
			world.set_glow(s.node, world.night and s.cd <= 0.0 and not _leaving)

func _won() -> bool:
	return phase == Phase.ENDED and outcome == "win"

# ---------------------------------------------------------------- 打贏的那一刻：畫面上方跳出大大的「過關！」

## 第一、二小關打贏之後不跳結算卡（家豪要自己走去下一關），以前畫面上什麼都沒有，玩家不知道自己贏了。
## 現在打贏的那一刻，畫面上半部跳出一行大字「過關！」，底下一行小字寫接下來要做什麼（_win_line()），
## 停一下自己淡掉；左上角星星紙卡的「過關」同時亮起來（見 _tick_goals）。
## 最後一小關照舊跳共用的結算卡，不另外跳。
const WIN_BANNER_TIME := 3.2     # 停幾秒（第一小關在雷劈枯樹前後淡掉）
const WIN_BANNER_Y := 0.27       # 大字的中心在畫面高度的幾成（不蓋住畫面正中間的特寫）

var _win_layer: CanvasLayer
var _win_big: Label
var _win_sub: Label
var _win_t := -1.0               # 已經顯示幾秒（< 0 = 沒在顯示）
var _win_seen := false           # 這一局打贏之後跳過了沒

var _win_card: PanelContainer

func _tick_win_banner(dt: float) -> void:
	if _won() and not _win_seen and _next_stage() > 0:
		_win_seen = true
		_win_t = 0.0
		ComicPop.clear(self)       # 便條紙出來時，畫面上的狀聲字先全部收掉（評審第 5 輪：過關那一刻畫面上有六樣東西）
		if _win_layer == null:
			_win_layer = CanvasLayer.new()
			_win_layer.layer = 21
			add_child(_win_layer)
			# 評審：半透明的金字直接壓在樹上看不清楚。墊一張黃色便條紙（跟其他介面同一套手帳風）
			_win_card = PanelContainer.new()
			_win_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
			UIStyle.sticky(_win_card, -0.02)
			var sb := UIStyle._box(UIStyle.STICKY, UIStyle.STICKY_EDGE, 6, 3)
			sb.content_margin_left = 48
			sb.content_margin_right = 48
			sb.content_margin_top = 10
			sb.content_margin_bottom = 16
			_win_card.add_theme_stylebox_override("panel", sb)
			var v := VBoxContainer.new()
			v.add_theme_constant_override("separation", 0)
			v.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_win_card.add_child(v)
			_win_big = Label.new()
			_win_big.text = "過關！"
			_win_big.label_settings = UIStyle.ls(76, Color("e2483d"), 10, Color(1, 1, 1))
			_win_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_win_big.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.add_child(_win_big)
			_win_sub = Label.new()
			_win_sub.label_settings = UIStyle.ls(26, UIStyle.INK)
			_win_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_win_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.add_child(_win_sub)
			_win_layer.add_child(_win_card)
		_win_sub.text = _win_line()
	if _win_layer == null:
		return
	_win_layer.visible = _win_t >= 0.0 and not defeat_shown
	if _phase_label:
		_phase_label.modulate.a = 0.0 if _win_t >= 0.0 else 1.0   # 便條紙在的時候，上面的下一步提示先不出來（不要兩個一起跳）
	if _win_t < 0.0:
		return
	_win_t += dt
	var vs := get_viewport().get_visible_rect().size
	var k_in := clampf(_win_t / 0.3, 0.0, 1.0)
	var k_out := clampf((WIN_BANNER_TIME - _win_t) / 0.4, 0.0, 1.0)
	_win_card.reset_size()
	_win_card.position = Vector2((vs.x - _win_card.size.x) * 0.5, vs.y * WIN_BANNER_Y - _win_card.size.y * 0.5)
	_win_card.pivot_offset = _win_card.size * 0.5
	_win_card.scale = Vector2.ONE * (1.0 + 0.5 * pow(1.0 - k_in, 2.0))        # 從大大的縮回來，像蓋印章
	_win_card.modulate.a = minf(k_in, k_out)
	if _win_t >= WIN_BANNER_TIME:
		_win_t = -1.0
		_win_layer.visible = false
		if _phase_label:
			_phase_label.modulate.a = 1.0

# ---------------------------------------------------------------- 輸了的提示、家豪打不動的時候說的話

## 輸了的畫面最下面那一行提示。共用的寫「撒飼料把家豪引開」，這個大關沒有飼料：
## 預設講這個大關的規則，各小關照自己有的神蹟覆寫（例如第二小關講雷劈枯樹、風吹倒）
func _defeat_tip() -> String:
	return "提示：神蹟不能直接對人用，要動場地上的東西：準心指到會變白的，就是可以動的。"

## 家豪打不動守門員、豪王的時候說的話（第二、三小關；旁邊配拿破崙那張圖）
const NOTHING_LINE := "我也無能為力啊……"

# ---------------------------------------------------------------- 準心：深色外框、指著人變紅色 ✕、家豪在畫面外時邊上有箭頭

## 共用的準心（scripts/crosshair.gd）是細細的白圈，在橘色的落葉地上幾乎看不到；指著人（神蹟放不出去）的時候也不會變。
## 共用檔案不能改，所以把它自己畫的那一層藏起來（self_modulate），在它底下掛一層這個大關自己的準心：
## 什麼時候顯示照舊由共用的準心決定（輸了的時候藏起來），這一層跟著它。
##   - 白圈和中心點外面多一圈深色的邊：亮的、橘色的地上都看得清楚
##   - 準心指著人、手上的神蹟不能對人用（按下去會放不出來）：整個變成紅色的 ✕
##   - 家豪跑到畫面外面：畫面邊上出現他的頭像加一個綠色箭頭，指著他在哪個方向
## 只在狀態變了的時候重畫，不會每一畫面建節點
class AimMark extends Control:
	const R := 17.0
	const W := 3.0
	const EDGE := Color(0.10, 0.07, 0.05, 0.85)
	const RING := Color(1, 1, 1, 0.95)
	const LIT := Color(1.0, 0.85, 0.3, 1.0)
	const NO := Color(0.95, 0.2, 0.15)
	const HERO := Color(0.25, 0.95, 0.35)
	const ENEMY := Color("ff3d42")
	const PIC_R := 21.0
	var portrait: Texture2D
	var blocked := false
	var lit := false
	var arrow_on := false
	var arrow_at := Vector2.ZERO
	var arrow_dir := Vector2.RIGHT
	var enemy_heads := PackedVector2Array()

	var cursor := Vector2.ZERO

	func point_at(pos: Vector2) -> void:
		if pos != cursor:
			cursor = pos
			queue_redraw()

	func set_state(b: bool, l: bool, on: bool, at: Vector2, dir: Vector2) -> void:
		var moved := at.distance_squared_to(arrow_at) > 0.25 or (on and dir.dot(arrow_dir) < 0.9999)
		if b == blocked and l == lit and on == arrow_on and not moved:
			return
		blocked = b
		lit = l
		arrow_on = on
		arrow_at = at
		arrow_dir = dir
		queue_redraw()

	func mark_enemies(heads: PackedVector2Array) -> void:
		if heads != enemy_heads:
			enemy_heads = heads
			queue_redraw()

	func _draw_marker(head: Vector2, color: Color) -> void:
		var tip := head - Vector2(0, 7)
		var shape := PackedVector2Array([tip + Vector2(-10, -8), tip, tip + Vector2(10, -8)])
		draw_polyline(shape, EDGE, 9.0, true)
		draw_polyline(shape, color, 5.0, true)

	func _draw() -> void:
		for head in enemy_heads:
			_draw_marker(head, ENEMY)
		var c := cursor
		if blocked:
			var a := 11.0
			for d in [Vector2(a, a), Vector2(a, -a)]:
				draw_line(c - d, c + d, EDGE, 10.0, true)
			for d in [Vector2(a, a), Vector2(a, -a)]:
				draw_line(c - d, c + d, NO, 5.0, true)
			# 評審：只有一個紅 ✕，新手會以為壞了。底下一行小字說為什麼
			var f := UIStyle.font()
			var t := "不能直接對人"
			var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			var bp := c + Vector2(-tw * 0.5, a + 26.0)
			draw_string_outline(f, bp, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, EDGE)
			draw_string(f, bp, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.92, 0.88))
		else:
			var r := R * (1.25 if lit else 1.0)
			var col := LIT if lit else RING
			draw_circle(c, r, Color(col, 0.16))
			draw_arc(c, r, 0.0, TAU, 48, EDGE, W + 4.0, true)
			draw_arc(c, r, 0.0, TAU, 48, col, W, true)
			draw_circle(c, 4.8, EDGE)
			draw_circle(c, 3.0, col)
		if not arrow_on and arrow_at != Vector2.ZERO:
			_draw_marker(arrow_at, HERO)
		if arrow_on:
			var f := arrow_dir
			var s := Vector2(-f.y, f.x)
			# 箭頭尖端在頭像外面、朝著家豪的方向
			var base := arrow_at + f * (PIC_R - 2.0)
			var tip := arrow_at + f * (PIC_R + 17.0)
			var tri := PackedVector2Array([tip, base + s * 12.0, base - s * 12.0])
			var tri_edge := PackedVector2Array([tip + f * 3.5, base + s * 15.5 - f * 2.0, base - s * 15.5 - f * 2.0])
			draw_colored_polygon(tri_edge, EDGE)
			draw_colored_polygon(tri, HERO)
			draw_circle(arrow_at, PIC_R + 4.0, EDGE)
			draw_circle(arrow_at, PIC_R + 2.0, HERO)
			draw_circle(arrow_at, PIC_R - 0.5, Color(1, 1, 1))
			if portrait:
				var side := PIC_R * 1.88
				draw_texture_rect(portrait, Rect2(arrow_at - Vector2(side, side) * 0.5, Vector2(side, side)), false)

const ARROW_MARGIN := 64.0       # 箭頭離畫面邊多遠

var _aim_mark: AimMark

## 視線有沒有從某個人（敵人或家豪）身邊經過（不管地面擋不擋；跟 _aimed_person() 一樣的量法，只是不用沿著地形找落點）
func _ray_near_person() -> bool:
	var o := _eye().global_position
	var d := _aim_ray()
	for f in all_fighters():
		if f == bird and hero_view.following:
			continue
		if not f.alive() or f.data.get("hidden", false):
			continue
		var h: float = maxf(1.9, f.bar_y * 0.85) * FIGURE_SCALE
		var y := 0.25
		while y <= h:
			var q: Vector3 = f.pos + Vector3(0.0, y, 0.0)
			var along := (q - o).dot(d)
			if along > 0.0 and ((q - o) - d * along).length() <= PERSON_R:
				return true
			y += 0.3
	return false

func _tick_aim_mark() -> void:
	if crosshair == null or camera == null:
		return
	if _aim_mark == null:
		_aim_mark = AimMark.new()
		_aim_mark.set_anchors_preset(Control.PRESET_FULL_RECT)
		_aim_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_aim_mark.portrait = _bird_portrait if _bird_portrait else (_dialog.portrait if _dialog else null)
		crosshair.add_child(_aim_mark)
		crosshair.self_modulate.a = 0.0        # 共用準心自己畫的那一層藏起來（它的子節點不受影響）
	if not crosshair.is_visible_in_tree():
		return
	# 先用便宜的算法看視線有沒有經過誰（不用沿著地形找落點），有的話才照施放時一樣的規則算一次
	var blocked := false
	# 只在開打中：準備階段本來就放不出神蹟、打完了也沒有要放，這時候亮紅 ✕ 只會讓人以為壞了（評審）
	if phase == Phase.RUNNING and not _leaving and not _camera_borrowed() \
			and selected >= 0 and selected < items.size() and items[selected].get("no_direct") == true and _ray_near_person():
		blocked = _direct_blocked()
	var lit: bool = bool(crosshair.get("highlight"))
	# 家豪在不在畫面裡
	var on := false
	var at := Vector2.ZERO
	var dir := Vector2.RIGHT
	if bird and bird.alive() and not hero_view.following and not _camera_borrowed() and not defeat_shown:
		var vs := get_viewport().get_visible_rect().size
		var p: Vector3 = bird.pos + Vector3(0.0, bird.air + 0.6, 0.0)
		var behind := _eye().is_position_behind(p)
		var sp := _eye().unproject_position(p)
		at = _eye().unproject_position(p + Vector3.UP * 1.8)
		if behind or sp.x < 0.0 or sp.y < 0.0 or sp.x > vs.x or sp.y > vs.y:
			on = true
			var d := sp - vs * 0.5
			if behind:
				var local: Vector3 = _eye().global_transform.affine_inverse() * p
				d = Vector2(local.x, -local.y)
				if d.length() < 0.001:
					d = Vector2(0.0, 1.0)
			dir = d.normalized()
			var half := vs * 0.5 - Vector2(ARROW_MARGIN, ARROW_MARGIN)
			var t := INF
			if absf(dir.x) > 0.0001:
				t = minf(t, half.x / absf(dir.x))
			if absf(dir.y) > 0.0001:
				t = minf(t, half.y / absf(dir.y))
			at = vs * 0.5 + dir * t
	_aim_mark.visible = not hero_view.busy and not view.busy and not _camera_borrowed() and not defeat_shown
	var pos := _aim_screen()
	_aim_mark.point_at(pos)
	# 用各種敵人的頭頂高度，讓紅箭頭跟著移動及跳躍，畫面外不另外指路。
	var heads := PackedVector2Array()
	var screen := get_viewport().get_visible_rect()
	for f in enemies:
		if not f.alive() or f.data.get("hidden", false) or not f.node.is_visible_in_tree():
			continue
		# 守門員戴著高帽，箭頭再抬高一些。
		var hat := 0.7 if f.kind == "gate" else 0.0
		var head: Vector3 = f.pos + Vector3.UP * (f.air + f.bar_y * FIGURE_SCALE + hat)
		if _eye().is_position_behind(head):
			continue
		var point := _eye().unproject_position(head)
		if screen.has_point(point):
			heads.append(point)
	_aim_mark.mark_enemies(heads)
	_aim_mark.set_state(blocked, lit and not blocked, on, at, dir)

func _input(event: InputEvent) -> void:
	if event is InputEventMouse and view and view.overview:
		_pointer = event.position

## 游標鎖住時的左鍵由共用程式送來這裡；俯看時的由 view_toggle.gd 送來 _click()
func _on_primary_click() -> bool:
	_click()
	return true

## 按下左鍵：施放手上的神蹟；俯看時游標在技能欄上就是換神蹟
func _click() -> void:
	if _leaving or _camera_borrowed() or defeat_shown or hero_view.busy or view.busy:
		return
	if view.overview:
		if _night_slot and _night_slot.is_visible_in_tree() and _night_slot.get_global_rect().has_point(_pointer):
			toast("按住右鍵看機關提示", 1.4)
			return
		if _hotbar.is_visible_in_tree() and _hotbar.get_global_rect().has_point(_pointer):
			select_skill(floori((_pointer.x - _hotbar.global_position.x - 2.0) / Hotbar.S))
			return
	if _won():
		if _has_cast_point() and not _direct_blocked():
			_post_win_click(_aim_p())
	else:
		try_cast()

# ---------------------------------------------------------------- 切換道具時，技能欄上面出現一行小字

## 畫面上盡量不放字：最上面的按鍵說明、「準備中／戰鬥中…」那一行都收起來，
## 能用畫面表達的就用畫面（星星數在左上角、可以互動的東西會變白／晚上會發光）
func _hide_texts() -> void:
	if _phase_label:
		_phase_label.visible = false
	var keys := get_parent().get_node_or_null("HUD/Hint")
	if keys:
		(keys as CanvasItem).visible = false

## 倒下的敵人頭上那條空血條不留著（重試之後活過來會再出現）
func _hide_dead_bars() -> void:
	for f in enemies:
		if f.bar == null:
			continue
		if not f.alive() or f.data.get("hidden", false):        # hidden = 還沒上場（例如還在飛機上的騎士）
			f.bar.visible = false
			f.data["bar_hidden"] = true
		elif f.data.get("bar_hidden", false):
			f.data.erase("bar_hidden")
			f.bar.visible = show_float_bars   # 統一介面預設不顯示頭上血條

# ---------------------------------------------------------------- 家豪和敵人互打：每一下扣得比較少

## 敵人踢家豪：普通踢和重踢都剛好扣一顆心（HIT_FULL），在 _level_setup() 裡統一設定

## 家豪啄中敵人、偷襲：統一規則是敵人一到兩下就倒，所以不再打折（只有敵人踢家豪還是打折）

## 不播開場的黑框道具教學（一進場技能欄上面會浮現一行說明，就夠了）
## 家豪在這個大關只有三顆心（共用設定是五顆；一顆心 = HEART_HP 點血）
const BIRD_HEARTS := 3

# 準備、開打的配樂和所有音效都在 sfx.gd。晚餐插曲沒有散布授權，公開匯出時會排除（export_presets.cfg），沒有它也能正常結算。
const DINNER := "res://levels/liuchiyu/assets/audio/dinner_short.ogg"
var _dinner_song: AudioStreamPlayer

## 只處理本關鏡頭前的預熱樣本。朝向鏡頭的粒子及螢幕特效會忽略父節點縮放，
## 所以直接縮小樣本的四邊形，保留材質預熱，場上的水霧、煙和星光不受影響。
func _watch_warm_group(group: Node) -> void:
	if group.name in [&"WebPerfWarm", &"WebPerfWarmLit"]:
		group.child_entered_tree.connect(_shrink_warm_quad)

func _shrink_warm_quad(sample: Node) -> void:
	if not sample.has_meta(&"warm_key") or not (sample is CPUParticles3D or sample is MeshInstance3D):
		return
	if sample.mesh is QuadMesh:
		var quad := sample.mesh.duplicate() as QuadMesh
		quad.size *= 0.0005
		sample.mesh = quad

## 直接開小關時沒有選關畫面傳來的 stage_id。教學記錄仍沿用同一個章節名稱。
func _chapter_key() -> String:
	return "liuchiyu"

func _level_setup() -> void:
	super()
	camera.child_entered_tree.connect(_watch_warm_group)
	_chapter_sfx = ChapterSfx.new()
	_chapter_sfx.name = "ChapterSfx"
	add_child(_chapter_sfx)
	phase_changed.connect(_sound_phase_changed)
	if ResourceLoader.exists(DINNER):
		_dinner_song = AudioStreamPlayer.new()
		_dinner_song.stream = load(DINNER)
		_dinner_song.volume_db = -15.0
		_dinner_song.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(_dinner_song)
	if bird:
		bird.max_hp = BIRD_HEARTS * HEART_HP
		bird.hp = bird.max_hp
	# 只調整模型和游標辨識範圍，不改移動、攻擊距離或傷害。
	for f in all_fighters():
		f.node.scale *= FIGURE_SCALE
	start_beside_hero = false        # 自己擺（見 _level_reset 的 _behind_bird）
	player.move_speed *= 1.9
	get_viewport().size_changed.connect(_resize_overview)
	show_tutorial = false
	auto_next = false        # 過關後家豪沿著島上的路走到下一小關（自己的流程），不用共用的自動出發
	if SHOW_HANDS and hands == null and camera:
		hands = GodHands.new()
		hands.name = "GodHands"
		camera.add_child(hands)
	# 敵人踢家豪一律扣一顆心（共用設定的重踢是普通踢的兩倍，這裡拉成一樣，才不會出現奇怪的零頭）
	for f in enemies:
		f.kick_damage = HIT_FULL
		f.heavy_damage = HIT_FULL
	_build_sand()
	# 上一小關交代要介紹的新道具（只介紹這一次）
	_gift_id = String(Engine.get_meta("liuchiyu_new_item", ""))
	if _gift_id != "":
		Engine.remove_meta("liuchiyu_new_item")
		_gift_queue.append(_gift_id)
	elif _stage_no() == 2:
		# 從選關地圖直接進北岸，也要介紹雷。
		_gift_queue.append("thunder")
	# 第一小關一開始：先介紹「風」，再介紹「夜晚」。只在第一次進來的時候演，重來不再演
	if _guide_on():
		_start_guide.call_deferred()          # 帶路會帶玩家真的按一次右鍵、吹一次風，不用再播那兩行字幕
	elif _stage_no() == 1 and not Engine.get_meta("liuchiyu_intro_gifts", false):
		Engine.set_meta("liuchiyu_intro_gifts", true)
		_gift_queue.append("wind")
		_gift_queue.append("night")
		_gift_plain = 2             # 一開始這兩行只寫名字，不寫「新的神蹟」（本來就有的，不是新拿到的）
		_night_shown = false
	# 敵人腳下的紅色扇形（偵測範圍）不畫了；他們還是看得到家豪，只是畫面上不顯示
	for f in enemies:
		if f.cone != null:
			f.cone.queue_free()
			f.cone = null

## 共用道具沒有 hint，在這裡補
const ITEM_HINTS := {"feed": "按一下左鍵：撒飼料，把家豪引過去"}
const HINT_TIME := 2.8

var _hint_label: Label
var _hint_t := 0.0
var _hint_sel := -1

func _item_hint(i: int) -> String:
	if i < 0 or i >= items.size():
		return ""
	var h = items[i].get("hint")
	if h is String and h != "":
		return h
	return ITEM_HINTS.get(items[i].id, "")

var _next_slip: PanelContainer

## 打贏之後還要玩家做一件事才會往下走：回傳那句話，做到之前一直掛在畫面下方；空字串＝沒有
func _todo_after_win() -> String:
	return ""

func _tick_next_slip() -> void:
	var t := _todo_after_win()
	if t == "" or (guide and guide.showing()):
		if _next_slip:
			_next_slip.visible = false
		return
	if _next_slip == null:
		var layer := CanvasLayer.new()
		layer.layer = 19               # 說明卡（20）打開時蓋在它底下
		add_child(layer)
		_next_slip = PanelContainer.new()
		UIStyle.slip(_next_slip, Vector2(24, 12))
		_next_slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_next_slip.add_child(UIStyle.mouse_hint("left", t, 27))
		layer.add_child(_next_slip)
	_next_slip.visible = true
	_next_slip.reset_size()
	var vs := get_viewport().get_visible_rect().size
	_next_slip.position = Vector2((vs.x - _next_slip.size.x) * 0.5, vs.y - 30.0 - _next_slip.size.y)

## 每一畫面看一次：選的道具換了，就在畫面最下面中間顯示那個道具的一行說明，過幾秒淡掉
func _tick_item_hint(dt: float) -> void:
	_tick_next_slip()
	if _hotbar == null:
		return
	if _hint_label == null:
		var layer := CanvasLayer.new()
		layer.layer = 20
		add_child(layer)
		_hint_label = Label.new()
		_hint_label.add_theme_font_size_override("font_size", 20)
		_hint_label.add_theme_color_override("font_color", Color(1, 1, 1))
		_hint_label.add_theme_color_override("font_outline_color", Color(0.08, 0.08, 0.08))
		_hint_label.add_theme_constant_override("outline_size", 6)
		_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_hint_label)
		_hint_sel = -1              # 一進場就把手上那個道具的說明浮現一下（取代開場的黑框教學）
	if selected != _hint_sel:
		_hint_sel = selected
		_hint_t = HINT_TIME
		_hint_label.text = _item_hint(selected)
		_hotbar.name_t = HINT_TIME        # 道具名稱也一起浮出來（用數字鍵換的時候共用程式不會顯示）
	if _hint_t > 0.0:
		_hint_t -= dt
	# 位置跟「現在還無法使用」那種提示一樣：畫面最下面中間的一行（那種提示出現的時候這一行先讓位）
	_hint_label.visible = not world.night and not (guide and guide.showing()) and _hint_t > 0.0 and tutorial_step < 0 and _note_t <= 0.0 and not defeat_shown and not _gift_playing() and _gift_wait <= 0.0
	if _hint_label.visible:
		var vs := get_viewport().get_visible_rect().size
		_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_hint_label.size = Vector2(vs.x, 30.0)
		_hint_label.position = Vector2(0.0, vs.y - NOTE_BOTTOM - 30.0)
		_hint_label.modulate.a = clampf(_hint_t / 0.5, 0.0, 1.0)

## 這一關可以用道具互動的東西：[{"pos": 底部的位置, "h": 多高, "r": 準心離它多近算指到}]
## 高的東西（樹、風車）準心通常是指在它身上，視線穿過去落地的點會在它後面很遠；所以要另外算「視線有沒有經過它」
func _aim_targets() -> Array:
	return []

## 準心現在指的地方：視線經過某個可以互動的東西，就當成指著它（回傳它底部的位置）；
## 不然就是視線落地的點；沒落地時取游標在海平面上的位置
func _aim_p() -> Vector3:
	_update_aim()
	var target: Variant = _target_under_pointer()
	if target != null:
		return target
	if aim_point != null:
		return aim_point
	var d := _aim_ray()
	return _eye().global_position + d * (_eye().global_position.y / maxf(-d.y, 0.001))

## 跟拍時可以抬頭，避免點到天空時在遠處施放。
func _has_cast_point() -> bool:
	_update_aim()
	return aim_point != null or _aim_on_interactive()

func try_cast() -> bool:
	if not _has_cast_point():
		toast("準心要指到地面", 1.2)
		return false
	if _direct_blocked():
		toast(DIRECT_MSG, 1.4)        # 雷不能直接劈人、風不能直接吹人
		return false
	return cast(selected, _aim_p())

## 鏡頭現在是不是被過場借走了（這時候神的手收起來）。小關有自己的過場就覆寫，記得 or super()
func _camera_borrowed() -> bool:
	return _cut_t > 0.0 or _follow_pos != null

## 道具真的放出去了，手就動一下
func cast(i: int, p: Vector3) -> bool:
	var ok := super(i, p)
	if ok and hands and items[i].get("hold") != true:
		hands.cast_pulse(items[i].id)
	return ok

func _go_next() -> void:
	if _leaving:
		return
	_leaving = true
	mark_goal(_stage_no(), "clear")      # 出發去下一關 = 這一關過關了（這一幀就換場景，等不到每一畫面的檢查）
	var n := _next_stage()
	_save_state()        # 把這一關的機關現在的樣子記下來，下一關看過來還是這個樣子
	Engine.set_meta("stage_id", "liuchiyu/%d" % n)
	Engine.set_meta("next_scene", "res://levels/liuchiyu/stage_%d/stage.tscn" % n)
	# 第一小關只有風，第二小關多了雷：交代下一小關一進去就介紹這個新道具
	if _stage_no() == 1 and n == 2:
		Engine.set_meta("liuchiyu_new_item", "thunder")
	get_tree().change_scene_to_file.call_deferred("res://levels/liuchiyu/stage_%d/stage.tscn" % n)

## 暫停選單和說明卡只列這一關實際可用的操作。
func help_list() -> Array:
	return _key_rows() + [["WASD", "移動"], ["滑鼠", "轉動視角"], ["空白", "上升"], ["Shift", "下降"], ["H", "說明"], ["R", "重來"], ["M", "地圖"], [PauseMenu.pause_key(), "選單"]]

func _key_rows() -> Array:
	var rows: Array = [["左鍵", "點一下沙地或機關"]]
	if items.size() > 1:
		rows[0][1] = "點一下施放神蹟"
		rows.append(["1～%d" % items.size(), "換神蹟"])
	if _night_shown:
		rows.append(["右鍵", "按住看提示"])
	rows.append(["Enter", "開打"])
	rows.append(["C", "跟著家豪／看全場"])
	rows.append(["Tab", "俯看全場"])
	return rows

# ---------------------------------------------------------------- 提示字（「要開打後才能用」「神不能直接干預凡人」…）

const NOTE_FONT := 20            # 提示字多大（跟技能欄上面那行道具說明一樣）
const POP_INSTEAD := ["偷襲！"]   # 共用程式的這幾句提示改成頭上的漫畫字（見 _sneak）
const NOTE_BOTTOM := 34.0        # 離畫面底邊多遠

var _note_label: Label
var _note_t := 0.0

## 共用程式的提示是畫面正中間一顆大膠囊，在這個大關裡太擋畫面（準心就在那裡）：
## 改成畫面最下面中間小小的一行白字，過一下淡掉。所有 toast() 都走這裡，不再顯示中間那一顆。
func toast(text: String, dur: float) -> void:
	if text in POP_INSTEAD:
		return        # 這幾個事件改成在角色旁邊顯示（見 pop_word），底下不再重複一行小字
	if _note_label == null:
		var layer := CanvasLayer.new()
		layer.layer = 20
		add_child(layer)
		_note_label = Label.new()
		_note_label.add_theme_font_size_override("font_size", NOTE_FONT)
		_note_label.add_theme_color_override("font_color", Color(1, 1, 1))
		_note_label.add_theme_color_override("font_outline_color", Color(0.08, 0.08, 0.08))
		_note_label.add_theme_constant_override("outline_size", 6)
		_note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_note_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# 貼著畫面底邊、左右置中
		_note_label.anchor_left = 0.0
		_note_label.anchor_right = 1.0
		_note_label.anchor_top = 1.0
		_note_label.anchor_bottom = 1.0
		_note_label.offset_top = -NOTE_BOTTOM - 30.0
		_note_label.offset_bottom = -NOTE_BOTTOM
		layer.add_child(_note_label)
	# 共用程式寫的是「雷 要開打後才能用」：這個大關統一說「現在還無法使用」
	if text.ends_with("要開打後才能用"):
		text = "先按 Enter 開始，才能用神蹟"
	_note_label.text = text
	_note_t = dur if text != "" else 0.0
	# 共用的那顆膠囊收起來（不叫 super，它就不會再被打開；一開始可能是開著的，所以這裡關一次）
	if _toast_label:
		_toast_label.text = ""
		_toast_label.visible = false

func _tick_note(dt: float) -> void:
	if _note_label == null:
		return
	if _note_t > 0.0:
		_note_t -= dt
	_note_label.visible = _note_t > 0.0 and not defeat_shown
	_note_label.offset_bottom = -NOTE_BOTTOM - (guide.room() if guide else 0.0)        # 帶路的紙條在的時候站到它上面
	_note_label.offset_top = _note_label.offset_bottom - 30.0
	_note_label.modulate.a = clampf(_note_t / 0.4, 0.0, 1.0)

# ---------------------------------------------------------------- 雷劈在水上：水面爬滿白色的小電光

const ZAP_COUNT := 26            # 一次有幾道小電光
const ZAP_TIME := 0.55           # 電光閃多久
const ZAP_NEAR := 3.2            # 一半的電光集中在落雷點附近這麼大一圈，其他的散在整片水面上

var _zaps: Array = []            # [{node, t, arcs: [MeshInstance3D], rng_k}]
var _zap_mat: StandardMaterial3D

## 雷劈在第 zone 小關的水池（湖、水灘）上：p 是落雷點。水面上冒出一道一道白色的小電光，一閃一閃地亂跳，
## 過一下子消失。只是畫面效果，讓玩家看得出「電傳到水裡了」（有沒有電到人是各小關自己算的）。
func pool_sparks(zone: int, p: Vector3) -> void:
	if not world.has_method("zone_pools") or DisplayServer.get_name() == "headless":
		return
	var pools: Array = world.zone_pools(zone)
	var raw: Array = world.ZONE_POOLS[zone - 1]
	var best := -1
	for i in pools.size():
		if flat_dist(p, pools[i].center) <= float(pools[i].r) * 1.3 + 0.8 and (best < 0 or flat_dist(p, pools[i].center) < flat_dist(p, pools[best].center)):
			best = i
	if best < 0:
		return
	var c: Vector3 = pools[best].center
	var r: float = float(pools[best].r) * 1.25
	var y: float = float(world.pool_water_y(zone - 1, raw[best])) + 0.07
	if _zap_mat == null:
		_zap_mat = StandardMaterial3D.new()
		_zap_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_zap_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_zap_mat.albedo_color = Color(3.2, 3.4, 4.0)        # 很亮的藍白色，會發光
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(p.x) * 97.0 + absf(p.z) * 53.0) + 11
	var holder := Node3D.new()
	fx_root.add_child(holder)
	var arcs: Array = []
	var tries := 0
	while arcs.size() < ZAP_COUNT and tries < ZAP_COUNT * 12:
		tries += 1
		# 前一半集中在落雷點附近，後一半散在整片水上
		var at: Vector3
		if arcs.size() < ZAP_COUNT / 2:
			var a0 := rng.randf() * TAU
			at = p + Vector3(cos(a0), 0.0, sin(a0)) * ZAP_NEAR * sqrt(rng.randf())
		else:
			var a1 := rng.randf() * TAU
			at = c + Vector3(cos(a1), 0.0, sin(a1)) * r * sqrt(rng.randf())
		if not world.in_pool(zone, at.x, at.z):
			continue        # 只畫在水面上（岸上、湖中間的小島不畫）
		# 一道小電光：貼著水面、折來折去的細線，尾巴翹起來一點點
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var dir := rng.randf() * TAU
		var prev := Vector3.ZERO
		var segs := rng.randi_range(3, 5)
		var w := 0.045
		for k in segs:
			dir += rng.randf_range(-1.1, 1.1)
			var up := 0.0 if k < segs - 1 else rng.randf_range(0.12, 0.45)
			var nxt := prev + Vector3(cos(dir), 0.0, sin(dir)) * rng.randf_range(0.25, 0.6) + Vector3(0.0, up, 0.0)
			# 兩片交叉的細長條：平躺的一片（從上面看得到）＋立著的一片（從旁邊看得到）
			var side := Vector3(-sin(dir), 0.0, cos(dir)) * w
			for off in [side, Vector3(0.0, w, 0.0)]:
				var q := [prev - off, prev + off, nxt + off, nxt - off]
				for t in [0, 1, 2, 0, 2, 3]:
					st.add_vertex(q[t])
			prev = nxt
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _zap_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(at.x, y, at.z)
		holder.add_child(mi)
		arcs.append(mi)
	# 落雷點一小團光，照亮水面一下
	var light := OmniLight3D.new()
	light.light_color = Color(0.75, 0.88, 1.0)
	light.light_energy = 5.0
	light.omni_range = 9.0
	light.position = Vector3(p.x, y + 1.2, p.z)
	holder.add_child(light)
	_zaps.append({"node": holder, "t": 0.0, "arcs": arcs, "light": light, "k": rng.randi() % 997})

## 每一畫面：電光一閃一閃（每一道各自亂數決定這一下亮不亮），越後面亮著的越少，時間到就收掉
func _tick_zaps(dt: float) -> void:
	for i in range(_zaps.size() - 1, -1, -1):
		var z: Dictionary = _zaps[i]
		if not is_instance_valid(z.node):
			_zaps.remove_at(i)        # 重試的時候 fx_root 已經把它清掉了
			continue
		z.t += dt
		var left: float = 1.0 - float(z.t) / ZAP_TIME
		if left <= 0.0:
			(z.node as Node).queue_free()
			_zaps.remove_at(i)
			continue
		var tick := int(float(z.t) * 16.0)        # 一秒換 16 次
		for k in z.arcs.size():
			var h := fposmod(sin(float(tick * 31 + k * 17 + int(z.k))) * 43758.5453, 1.0)
			(z.arcs[k] as MeshInstance3D).visible = h < 0.25 + 0.55 * left
		(z.light as OmniLight3D).light_energy = 5.0 * left * (0.6 + 0.4 * fposmod(sin(float(tick * 7)) * 91.7, 1.0))

# ---------------------------------------------------------------- 介紹道具（第一小關：風、夜晚；第二小關多了「雷」）

## 小卡在畫面下方轉一圈，旁邊顯示名稱和用法，最後飛進技能欄。
## 不蓋住畫面中間（準心在那裡）、不把背景變暗、不藏技能欄；Enter 照常是開打。
## （以前是畫面正中央一張大卡片轉一圈、背景變暗，按 Enter 才跳過，新手以為遊戲當掉了）
const GIFT_LINE := 3.4           # 一行字幕停幾秒
const GIFT_FADE := 0.3           # 淡入、淡出各幾秒
const GIFT_GAP := 0.25           # 兩行之間空多久
const GIFT_FLY := 0.55           # 卡片飛回技能欄的時間
const GIFT_ABOVE := 36.0         # 字幕在「提示字」那一行上面多高（提示字出現的時候兩行不會疊在一起）

var _gift_id := ""               # 這一小關一進來要介紹的新道具（上一小關離開時交代的）
var _gift_queue: Array = []      # 排隊等著介紹的（道具的 id；"night" = 按住右鍵的夜晚），一個講完才換下一個
var _night_shown := true         # 「夜晚」那一格現在可不可以露出來（還沒介紹到它之前先藏著）
## 「夜晚」不是技能欄裡的道具，介紹的時候名字和說明寫在這裡
const NIGHT_NAME := "夜晚"
const NIGHT_HINT := "按住右鍵，查看機關和操作提示"
var _gift_plain := 0             # 接下來幾行只寫道具的名字（一開始的風和夜晚，本來就有的，不是新拿到的）
var _gift := {}                  # 正在講的那一行：{t: 講了幾秒, i: 第幾個道具（-1 = 夜晚）}
var _gift_wait := 0.0            # 下一行還要等多久
var _gift_row: HBoxContainer     # 字幕（第一次用的時候建，之後重複用）
var _gift_card: ItemCard
var _gift_name: Label
var _gift_desc: Label

func _gift_playing() -> bool:
	return not _gift.is_empty()

## 建字幕那一行（只建一次）
func _build_gift_row() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_gift_row = HBoxContainer.new()
	_gift_row.add_theme_constant_override("separation", 10)
	_gift_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gift_row.visible = false
	layer.add_child(_gift_row)
	_gift_card = ItemCard.new(null)
	_gift_card.visible = false
	layer.add_child(_gift_card)
	_gift_name = Label.new()
	_gift_name.label_settings = UIStyle.ls(26, Color("f6c445"), 8, Color(0.08, 0.08, 0.08))
	_gift_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_gift_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gift_row.add_child(_gift_name)
	_gift_desc = Label.new()
	_gift_desc.label_settings = UIStyle.ls(22, Color(1, 1, 1), 7, Color(0.08, 0.08, 0.08))
	_gift_desc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_gift_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gift_row.add_child(_gift_desc)

## 開始講一個道具（i < 0 = 夜晚）
func _start_gift(i: int) -> void:
	if _gift_row == null:
		_build_gift_row()
	var night := i < 0
	var gift_name: String = NIGHT_NAME if night else String(items[i].name)
	if _gift_plain > 0:
		_gift_plain -= 1
		_gift_name.text = gift_name
	else:
		_gift_name.text = "新的神蹟：%s" % gift_name
	_gift_desc.text = NIGHT_HINT if night else _item_hint(i)
	_gift_card.frame.border_color = UIStyle.INK if night else UIStyle.accent()
	_gift_card.icon.texture = _night_slot.icon.texture if night else (items[i].icon_tex if items[i].icon_tex != null else items[i].icon)
	_gift_row.reset_size()
	if night:
		_night_shown = true
		if help_popup:
			help_popup.set_pages(_tutorial_pages())        # 說明卡上也多一列「右鍵」
	elif _hotbar:
		_hotbar.name_t = GIFT_LINE  # 技能欄上的道具名稱也一起浮出來
	_gift = {"t": 0.0, "i": i}

## 現在可以介紹夜晚嗎：開打之前（準備階段）可以；開打了就等打贏、家豪安全了再講。
## 夜晚不是打贏這一關必要的東西，不要在家豪被圍的時候跳出來分心（評審：開打 4.5 秒才冒出來）
func _night_ok() -> bool:
	return phase == Phase.PREPARE or (_won() and not defeat_shown)

func _animate_gift(t: float) -> void:
	var vs := get_viewport().get_visible_rect().size
	var i: int = _gift.i
	var fly := smoothstep(GIFT_LINE - GIFT_FLY, GIFT_LINE, t)
	var pop := smoothstep(0.0, GIFT_FADE, t)
	var spin := smoothstep(0.08, 0.78, t)
	var center := Vector2((vs.x - _gift_row.size.x) * 0.5, vs.y - NOTE_BOTTOM - GIFT_ABOVE - 33.0)
	var home := _night_slot.position if i < 0 else _hotbar.global_position + Vector2(7.0 + i * Hotbar.S, 0.0 if i == selected else 7.0)
	_gift_row.position = center + Vector2(68.0, -_gift_row.size.y * 0.5)
	_gift_row.modulate.a = pop * (1.0 - smoothstep(0.0, 0.45, fly))
	_gift_card.rotation = TAU * spin
	_gift_card.scale = Vector2.ONE * lerpf(1.45 * pop + 0.16 * sin(pop * PI), 1.0, fly)
	_gift_card.position = (center - _gift_card.pivot_offset).lerp(home, fly) - Vector2(0, 54.0 * sin(fly * PI))

## 按住右鍵時，暫停介紹，放開後接著播放。
func _tick_gift(dt: float) -> void:
	if world.night or defeat_shown or _leaving:
		if _gift_row:
			_gift_row.visible = false
			_gift_card.visible = false
		return
	if _gift.is_empty():
		if _gift_wait > 0.0:
			_gift_wait -= dt
			return
		# 等技能欄建好、島嶼預覽播完才開始
		if _gift_queue.is_empty() or _hotbar == null:
			return
		if _gift_queue[0] == "night" and not _night_ok():
			return        # 打得正激烈的時候不介紹夜晚（等打贏再講）
		var id: String = _gift_queue.pop_front()
		if id == "night":
			_start_gift(-1)
			return
		for k in items.size():
			if items[k].id == id:
				_start_gift(k)
				return
		return
	_gift.t += dt
	_gift_row.visible = true
	_gift_card.visible = true
	_animate_gift(_gift.t)
	if _gift.t >= GIFT_LINE:
		_gift = {}
		_gift_row.visible = false
		_gift_card.visible = false
		_gift_wait = GIFT_GAP
		if _gift_queue.is_empty():
			_hint_sel = -1              # 都介紹完了，底下那行道具說明再浮出來一次

## 地上那個表示道具範圍的白色大圓圈：這個大關先不顯示（準心和「可以互動的東西變白」就夠了）。
## 想再打開就改成 true。
const SHOW_AIM_RING := false

## 換場時網頁可能延後送來上一關的解鎖事件，或仍在調整內嵌視窗的大小。
## 僅在剛進場且還在準備時同步初始狀態，P、Esc 和選單按鈕始終可用。
var _web_entry_frames := 6 if PauseMenu.web_ui() else 0

func _sync_entry_pause() -> void:
	if phase != Phase.PREPARE or pause_menu.is_open:
		_web_entry_frames = 0
		return
	_web_entry_frames -= 1
	pause_menu._last_win = DisplayServer.window_get_size()
	if pause_menu._js:
		pause_menu._lost_seen = int(pause_menu._js.get("lost"))

func _process(dt: float) -> void:
	if _web_entry_frames > 0:
		_sync_entry_pause()
	_keep_above_sea()
	super(dt)
	if not SHOW_AIM_RING and _preview:
		_preview.visible = false        # 共用程式每一畫面會把它打開，這裡再關掉
	_hide_texts()
	_hide_dead_bars()
	if not _pops.is_empty():
		_place_pops()
	_tick_night()
	if _chapter_sfx:
		_gust_time = maxf(0.0, _gust_time - dt)
		_chapter_sfx.set_weather("wind" if _gust_time > 0.0 else "")
	_tick_gift(dt)
	_tick_zaps(dt)
	_tick_item_hint(dt)
	_tick_note(dt)
	_tick_star_view(dt)
	_tick_win_banner(dt)
	_tick_card_wait(dt)
	_tick_dialog_place(dt)
	_tick_hide_near(dt)
	_tick_aim_mark()
	if hands:
		# 鏡頭被借走（拿星星的小過場、跟著家豪走去下一關）的時候把手收起來
		hands.show_hands(not _camera_borrowed())

func _level_step_ended(dt: float) -> void:
	super(dt)
	if _post_cd > 0.0:
		_post_cd -= dt
	if _won():
		if _next_stage() > 0:
			_walk_exit(dt)
			_step_follow(dt)
	if not _won() or _next_stage() <= 0:
		return
	# 不跳「過關」的結算、也不問要不要去下一關：家豪沿著島上的路走到下一關。
	# 只在畫面最上面那一行留一句接下來要做什麼
	_summary_panel.visible = false
	_phase_label.text = _next_hint()
	# 柵欄要在家豪走過去之前就打開：路可以走了（橋搭好／石階）就開，不用等他走完
	if not _opened and (_can_leave() or (not _exit_path().is_empty() and _exit_open())):
		_opened = true
		if world.has_method("open_barrier"):
			world.open_barrier()

func _level_reset() -> void:
	super()
	ComicPop.clear(self)
	_pops.clear()
	_stun_t = 0.0
	_gust_time = 0.0
	if _follow_pos != null:
		_follow_pos = null
		player.set_physics_process(true)
	if not _start_cam:
		_start_cam = true
		var from := _start_view()
		_aim_camera(from.origin, from.origin - from.basis.z)
	_win_seen = false
	_win_t = -1.0
	_sand_said_t = -100.0
	_card_wait = false
	_card_wait_t = 0.0
	if _win_layer:
		_win_layer.visible = false
	for s in _sand:
		s.cd = 0.0
	_sand_immune.clear()
	_opened = false
	_exit_i = 0
	_crossed = false
	if _cut_t > 0.0:
		_end_star_cut()
	_star_stage = 0
	_star_fx = -1.0
	# 這一小關的星星：重試不會把已經拿到的星星收回去，只是把還沒拿到的放回原位
	_star_done = world.star_taken(_stage_no())
	var sn: Node3D = world.star_node(_stage_no())
	if sn and is_instance_valid(sn) and not _star_done:
		sn.visible = true
		sn.scale = Vector3.ONE
		sn.global_position = world.star_home(_stage_no())
	for f in enemies:
		if _base_vision.has(f):
			f.vision_range = _base_vision[f]
	_base_vision.clear()
	if world and world.has_method("close_barrier"):
		world.close_barrier()

# ---------------------------------------------------------------- 農夫錯開加入（新手先有時間瞄準）

## 哪幾個農夫晚一點才加入：{名字: 開打後第幾秒}。各小關覆寫（沒寫的人一開打就照常）。
## 加入之前他們在忙自己的巡邏：聽不到打鬥聲、也不會轉頭看家豪；聽到的打鬥聲會記著，時間一到就趕過來。
## 家豪也不會去找還在忙的人（不然他會一個一個偷襲，農夫永遠圍不起來，什麼都不做也打得贏）。
## 家豪自己撞上去、或被神蹟打到的話，他當然馬上就打。
func _join_at() -> Dictionary:
	return {}

const JOIN_ALERT := 0.8          # 時間到之後再過多久動身（跟共用程式「聽到打鬥聲」一樣）

## 這個農夫是不是還在忙（還沒到加入的時間、也還沒跟家豪打起來過）
func _busy(f: Fighter) -> bool:
	return f.alive() and not f.aggro and not f.data.get("joined", false) and time < float(_join_at().get(f.name, 0.0))

## 家豪要打誰：共用的「最近的敵人」，但跳過還在忙的人
func nearest_enemy(from: Vector3) -> Fighter:
	var best: Fighter = null
	var bd := INF
	var others := enemies.any(func(f): return f.alive() and not f.target_last and not _busy(f))
	for f in enemies:
		if f.alive() and not _busy(f) and (not f.target_last or not others):
			var d := flat_dist(from, f.pos)
			if d < bd:
				bd = d
				best = f
	return best

## 眼前的農夫打倒了、其他人還在忙：家豪站在原地東張西望（不然他會原地一直擺出衝刺的樣子）
func _tick_bird_custom(_dt: float) -> bool:
	if phase == Phase.RUNNING and bird.alive() and bird.state in ["charge", "return"] \
			and enemies.any(func(f): return _busy(f)) and nearest_enemy(bird.pos) == null:
		bird.set_state("linger")
	return false

## 眼睛進沙子、或是被電到的敵人：看不見、不會追人，站在原地；時間到了才恢復巡邏。
## 還在忙（見 _join_at）的人：偵測扇形先收起來、聽到的打鬥聲先記著
func _tick_enemy(f: Fighter, dt: float) -> void:
	if f.aggro:
		f.data["joined"] = true        # 打起來過就算加入了（被沙子吹到會暫時不追人，不算回去忙）
	if _busy(f):
		if f.alert_t >= 0.0:
			f.data["heard"] = true
			f.alert_t = -1.0
		var half := f.vision_half
		f.vision_half = -1.0
		_tick_blind(f, dt)
		f.vision_half = half
		return
	if f.data.get("heard", false):
		f.data.erase("heard")
		if f.alive() and not f.aggro and f.alert_t < 0.0:
			f.alert_t = JOIN_ALERT        # 忙完了：剛才聽到的打鬥聲，現在才趕過去
	_tick_blind(f, dt)

func _tick_blind(f: Fighter, dt: float) -> void:
	var left: float = f.data.get("blind_t", 0.0)
	if left <= 0.0 or not f.alive():
		super._tick_enemy(f, dt)
		return
	if not _base_vision.has(f):
		_base_vision[f] = f.vision_range
	left -= dt
	f.data["blind_t"] = left
	f.vision_range = BLIND_VISION
	f.aggro = false
	f.alert_t = -1.0
	f.kb_vel = Vector3.ZERO
	if f.state != "blind":
		f.set_state("blind")
		anim(f, "HitRecieve", 0.6)
	if left <= 0.0:
		f.vision_range = _base_vision[f]
		_base_vision.erase(f)
		f.set_state("patrol")
		log_event(f.data.get("blind_end", "%s的眼睛好了" % f.name))
		f.data.erase("blind_end")


# ---------------------------------------------------------------- 本大關的音效

func play_sfx(key: String) -> void:
	if _chapter_sfx:
		_chapter_sfx.play(key)

func _sound_phase_changed(value: String) -> void:
	if _chapter_sfx == null:
		return
	_chapter_sfx.reset()
	_chapter_sfx.set_music(value, outcome == "win")
	if value == "running":
		play_sfx("start")
	elif value == "ended":
		play_sfx("win" if outcome == "win" else "lose")

func _hit_enemy(f: Fighter, dmg: float, from: Vector3) -> void:
	var before := f.hp
	super(f, dmg, from)
	if f.hp < before:
		play_sfx("peck")

func hit_bird(dmg: float, heavy: bool, from: Vector3, by: Fighter = null) -> void:
	var before := bird.hp
	super(dmg, heavy, from, by)
	if bird.hp < before:
		play_sfx("hurt")
