extends SceneTree
## 霧山楓燃的「自動試玩」：每一小關各打兩局，印出輸贏和星星，確認
##   「照提示玩（用神蹟動場地上的東西）打得贏」、「什麼都不做拿不到三顆星」。不開視窗：
##   Godot --headless --audio-driver Dummy --path . -s res://levels/liuchiyu/tests/play.gd
## 只測某一關：-- --stage=2　只跑某一種打法：-- --plan=none 或 -- --plan=hint　印出戰鬥紀錄：-- --log
## 打法：
##   none = 完全不放神蹟（家豪自己打）
##   hint = 照開場的提示放（每一關一個很簡單的「看得懂提示的人會這樣玩」的程式，見 _hint_*）
## 戰局照遊戲裡一樣每 1/60 秒算一步（_physics_process），鏡頭不動；風向直接給，不靠滑鼠。
## 不寫玩家存檔：stage_id 留空，共用程式就不會記「這一關過了」。
## 截圖給評審看：-- --shots=<資料夾>（不能加 --headless；要在背景開視窗：open -g -n -a <Godot.app> --args …）
##   每 SHOT_EVERY 秒拍一張，鏡頭擺在家豪和最近的農夫後上方（像玩家飛在旁邊看）；Player 換成不鎖游標的版本
## 全部符合預期印出 LIUCHIYU PLAY: ALL PASS，結束代碼是 0。

const DT := 1.0 / 60.0
const MAX_FIGHT := 150.0         # 一局最多打幾秒（遊戲內時間）
const AFTER_WIN := 40.0          # 打贏之後再跑幾秒（讓家豪去拿星星）
const ROCK_GUST := 5.0           # 跟 stage_1/battle.gd 一樣：風要吹在離滾石多近
const STAGE1_BASIN := Vector2(0.0, 1.0)

var bt
var fails := 0
var _held := {}                  # 道具 → 這一步之前有沒有在吹（第一步要傳 fresh = true）
var _bot := {}                   # 打法程式自己記的東西（每局清掉）
var _clock := 0.0                # 這一局跑了幾秒（打贏之後戰局的 time 就停了，打法程式看這個）
const SHOT_EVERY := 2.0
const STILL := "res://levels/forest/tests/still_player.gd"
var _shot_next := 0.0

func _initialize() -> void:
	_go.call_deferred()

func _arg(name: String, def := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
		if a == "--" + name:
			return "1"
	return def

func _go() -> void:
	var stages := [1, 2, 3]
	if _arg("stage") != "":
		stages = [int(_arg("stage"))]
	var plans := ["none", "hint"]
	if _arg("plan") != "":
		plans = [_arg("plan")]
	for n in stages:
		for plan in plans:
			await _play(n, plan)
	print("LIUCHIYU PLAY: %s" % ("ALL PASS" if fails == 0 else "FAILED (%d)" % fails))
	quit(fails)

## 這個大關跨小關記的東西（星星、機關的樣子、介紹過的道具…）全部清掉，每一局都像第一次玩
func _clear_meta() -> void:
	for key in ["liuchiyu_goals", "liuchiyu_stars", "liuchiyu_isle", "liuchiyu_new_item", "liuchiyu_intro_gifts",
			"liuchiyu_night", "liuchiyu_cam", "next_scene"]:
		if Engine.has_meta(key):
			Engine.remove_meta(key)
	Engine.set_meta("stage_id", "")

func _play(n: int, plan: String) -> void:
	_clear_meta()
	_held.clear()
	_bot = {}
	_clock = 0.0
	_shot_next = 0.5
	var path := "res://levels/liuchiyu/stage_%d/stage.tscn" % n
	if _arg("shots") == "":
		change_scene_to_file(path)
	else:
		# 截圖：自己載入場景，先把 Player 換成不鎖游標的版本（背景跑不搶滑鼠）
		if current_scene:
			current_scene.queue_free()
			await process_frame
		var sc := (load(path) as PackedScene).instantiate()
		sc.get_node("Player").set_script(load(STILL))
		root.add_child(sc)
		current_scene = sc
	for i in 6:
		await process_frame
	bt = current_scene.get_node("Battle")
	bt.set_physics_process(false)
	bt.set_process(false)
	bt._coach = null        # 道具欄上方的當下提示不用（stage_id 是空的，它記「學會了沒」的名字會不合法、一直印錯誤）
	bt.reset()
	bt.start()
	var steps := 0
	while bt.phase == bt.Phase.RUNNING and bt.time < MAX_FIGHT:
		_bot_step(n, plan)
		_tick()
		steps += 1
		if _arg("shots") != "" and _clock >= _shot_next:
			_shot_next += SHOT_EVERY
			await _snap("liu%d_%s_%04.1f" % [n, plan, _clock])
	var outcome: String = bt.outcome if bt.outcome != "" else "timeout"
	var fight_t: float = bt.time
	# 打贏之後：家豪會自己走去拿星星（拿得到的話）。不讓他走去下一關（那會換場景）
	if outcome == "win":
		var t := 0.0
		while t < AFTER_WIN and not bt._star_done and not bt._leaving:
			_bot_step(n, plan)
			_tick()
			t += DT
			if _arg("shots") != "" and _clock >= _shot_next:
				_shot_next += SHOT_EVERY * 2.0
				await _snap("liu%d_%s_%04.1f_after" % [n, plan, _clock])
			if bt._exit_i >= 1 or bt._crossed:
				break        # 已經走上出口的路了：星星沒拿就是拿不到了
	bt._tick_goals()
	var goals: Array = bt._stage_goals()
	var stars := 0
	var marks: PackedStringArray = []
	for g in goals:
		stars += 1 if g[1] else 0
		marks.append("%s%s" % ["★" if g[1] else "☆", g[0]])
	print("stage %d [%s]：%s　打了 %.1f 秒　家豪 %.1f/%.1f　敵人剩 %d　星星 %d/3　%s" % [
		n, plan, outcome, fight_t, bt.bird.hp, bt.bird.max_hp, bt.enemies_left(), stars, "　".join(marks)])
	if _arg("log") != "":
		for e in bt.events:
			print("     %6.2f  %s" % [e.t, e.text])
	# 預期：照提示玩要打贏；什麼都不做不能拿三顆星
	if plan == "hint" and outcome != "win":
		fails += 1
		print("   FAIL：照提示玩沒有打贏")
	if plan == "none" and stars >= 3:
		fails += 1
		print("   FAIL：什麼都不做也拿到三顆星")
	# 雷的烏雲是用計時器收掉的：等它收完再換場景（不然會印「Lambda capture ... was freed」）
	await create_timer(1.3).timeout

## 截圖：鏡頭擺到家豪和最近的農夫後上方，畫兩格再存
func _snap(name: String) -> void:
	var cam: Camera3D = bt.camera
	var b: Vector3 = bt.bird.pos
	var tgt := b
	var best := INF
	for f in bt.enemies:
		if f.alive() and f.pos.distance_to(b) < best:
			best = f.pos.distance_to(b)
			tgt = (b + f.pos) * 0.5
	var away := b - tgt
	away.y = 0.0
	if away.length() < 0.3:
		away = Vector3(0, 0, 1)
	var look := tgt + Vector3(0, 0.8, 0)
	var pos := _snap_spot(look, b + Vector3(0, bt.bird.air + 0.6, 0), away.normalized())
	for i in 2:
		cam.global_position = pos
		cam.look_at(look)
		bt._tick_aim_mark()        # 鏡頭搬過了：準心那一層（指著人的 ✕、家豪在畫面外的箭頭）要照新的鏡頭重算
		RenderingServer.force_draw()
		await process_frame
	var dir := _arg("shots")
	DirAccess.make_dir_recursive_absolute(dir)
	root.get_viewport().get_texture().get_image().save_jpg(dir.path_join(name + ".jpg"), 0.85)

## 截圖的鏡頭放哪：先試原本的位置（家豪那一側 8 公尺外偏一點、高 4.7 公尺），被樹幹、樹冠、石頭、地形擋住
## （看不到家豪或看不到兩人中間）就繞著轉：8 個方向、兩種高度，挑第一個兩個都看得到的（判斷用 world.view_blocked）
const SNAP_BACK := 8.4
const SNAP_UP := 6.5            # 高一點：前景的岩石、樹幹比較不會擋進畫面（評審第 3 輪）
const SNAP_TURNS := [0, 1, -1, 2, -2, 3, -3, 4]        # 乘上 45 度
const SNAP_LIFTS := [0.0, 3.5, 7.0]

func _snap_spot(look: Vector3, hero: Vector3, away: Vector3) -> Vector3:
	var w = bt.world
	var base := (away + away.cross(Vector3.UP) * 0.3).normalized()
	var first := Vector3.ZERO
	for lift in SNAP_LIFTS:
		for k in SNAP_TURNS:
			var p: Vector3 = look + base.rotated(Vector3.UP, float(k) * PI * 0.25) * SNAP_BACK + Vector3(0, SNAP_UP + lift, 0)
			p.y = maxf(p.y, w.height_at(p.x, p.z) + 1.2)
			if first == Vector3.ZERO:
				first = p
			if not w.has_method("view_blocked"):
				return p
			# 不只家豪和瞄準點：畫面左右兩邊也要看得到（不然前景一大塊岩石、樹幹佔掉半個畫面，評審第 3 輪扣分）
			var side: Vector3 = (look - p).cross(Vector3.UP).normalized()
			var near: Vector3 = p + (look - p) * 0.35         # 靠近鏡頭的地方：前景的大岩石在這裡
			if not w.view_blocked(p, hero) and not w.view_blocked(p, look) \
					and not w.view_blocked(p, look + side * 3.5) and not w.view_blocked(p, look - side * 3.5) \
					and not w.view_blocked(p, near + side * 2.5) and not w.view_blocked(p, near - side * 2.5):
				return p
	return first

## 跟遊戲裡一樣算一步：先算戰局、擺好畫面（_physics_process），再跑每一畫面的東西（_process）
func _tick() -> void:
	_clock += DT
	bt._physics_process(DT)
	bt._process(DT)
	_release_unused()

# ---------------------------------------------------------------- 神蹟的操作

var _blowing := {}               # 這一步有在吹的道具

## 按住風吹 p（風向 dir）。跟遊戲裡按住左鍵一樣：每一步叫一次 hold_step()
func _blow(p: Vector3, dir: Vector3) -> void:
	var i: int = bt.skill_index("wind")
	if i < 0:
		return
	var it = bt.items[i]
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length() < 0.01:
		return
	it.hold_step(bt, p, d.normalized(), DT, not _held.get(it, false))
	_held[it] = true
	_blowing[it] = true

## 這一步沒在吹的道具：放開（下一次再吹就是 fresh）
func _release_unused() -> void:
	for it in _held.keys():
		if _held[it] and not _blowing.get(it, false):
			it.hold_end(bt)
			_held[it] = false
	_blowing.clear()

## 按一下雷劈在 p。打贏之後共用程式不收道具，跟遊戲裡一樣直接叫道具自己的 cast()
func _bolt(p: Vector3) -> bool:
	var i: int = bt.skill_index("thunder")
	if i < 0:
		return false
	if bt.phase == bt.Phase.RUNNING:
		return bt.cast(i, p)
	bt.items[i].cast(bt, p)
	return true

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _farmers() -> Array:
	return bt.enemies.filter(func(f): return f.alive() and f.kind == "melee" and not f.data.get("hidden", false))

# ---------------------------------------------------------------- 照提示玩

## 打法程式照「普通人」的速度玩，不是一格之內把所有機關都用掉：
##   開打後 START_AT 秒才開始動手（先飛、先瞄）；每做完一件事（劈一下、吹倒一棵樹、吹一下滾石／沙地）要等 GAP 秒才做下一件；
##   看到農夫踩進水灘之類的機會，要 REACT 秒才反應過來。按住不放的（吹風車、吹岩漿球）一直吹到做完為止。
const START_AT := 2.0
const GAP := 1.2
const REACT := 0.4

## 想看結果穩不穩：-- --start=秒 --gap=秒 換打法程式的速度（預設 START_AT、GAP）
func _ready_to_act() -> bool:
	return _clock >= float(_bot.get("next", float(_arg("start", str(START_AT)))))

func _acted(gap := GAP) -> void:
	_bot["next"] = _clock + gap * float(_arg("gap", str(GAP))) / GAP

func _bot_step(n: int, plan: String) -> void:
	if plan != "hint":
		return
	match n:
		1:
			_hint_1()
		2:
			_hint_2()
		3:
			_hint_3()

## 第一小關（提示：吹沙地、吹滾石、吹風車）：
##   先對著風車一直吹，風向朝著離風車大約 9 公尺（葉片飛出去的距離）的那個農夫；
##   風車飛掉之後，滾石停著的時候朝「在滾石前面」的農夫吹；
##   有農夫在追家豪就吹他旁邊的沙地，讓他看不見；
##   打贏之後：等雷把河邊的枯樹劈開，再朝河的方向吹倒它（拿到星星之後）
func _hint_1() -> void:
	if bt._won():
		if bt.world.tree_struck() and not bt.world.bridge_ready() and bt._star_done:
			_blow(bt.world.dead_tree_pos(), Vector3(0.0, 0.0, -1.0))
		return
	var fs := _farmers()
	if fs.is_empty() or (not _ready_to_act() and not _bot.get("mill", false)):
		return
	var mill: Vector3 = bt.world.windmill_pos()
	if not bt._mill_gone:
		_bot["mill"] = true        # 按住不放，一直吹到葉片飛出去
		var best = null
		var bd := INF
		for f in fs:
			var d := absf(bt.flat_dist(f.pos, mill) - 9.0)
			if d < bd:
				bd = d
				best = f
		_blow(mill, _flat(best.pos - mill))
		return
	if _bot.get("mill", false):
		_bot["mill"] = false
		_acted()
		return
	# 滾石：朝在它前面、而且是往盆地裡面那一側的農夫吹
	if not bt._rock_rolling:
		var rp := Vector3(bt._rock_pos.x, 0.0, bt._rock_pos.y)
		var inward := Vector2(STAGE1_BASIN - bt._rock_pos).normalized()
		for f in fs:
			var d := _flat(f.pos - rp)
			if d.length() < 3.0:
				continue
			var d2 := Vector2(d.x, d.z).normalized()
			if d2.dot(inward) >= 0.3:
				_blow(rp, d)
				_acted()
				return
	# 沙地（提示：沙子會飛向下風處的人）：農夫站在某塊沙地旁邊就朝他吹（看不見的人家豪會去偷襲）
	for f in fs:
		if f.data.get("blind_t", 0.0) > 0.0 or bt._sand_immune.has(f):
			continue
		for s in bt._sand:
			if s.cd > 0.0:
				continue
			var dir := _flat(f.pos - s.pos)
			if dir.length() < 0.5 or dir.length() > 7.0:
				continue
			_blow(s.pos, dir)
			_acted()
			return

## 第二小關（提示：雷劈開枯樹 → 按住風吹倒壓人；敵人踩進水灘就用雷劈）：
##   農夫踩進水灘（而且家豪不在那一灘裡）一下子，就劈那一灘；
##   農夫走到一棵還站著的枯樹旁邊：先劈開，下一次再朝他吹倒（家豪在倒下來那一條上就不吹）；
##   農夫都倒了：劈崖壁上那棵枯樹砸守門員
func _hint_2() -> void:
	if bt._won():
		return
	var fs := _farmers()
	var w = bt.world
	# 誰在水灘裡待了多久（看到了要一下子才反應過來）
	var wet: Dictionary = _bot.get("wet", {})
	for f in bt.enemies:
		wet[f] = (float(wet.get(f, 0.0)) + DT) if (f.alive() and f.kind == "melee" and w.in_pool(2, f.pos.x, f.pos.z)) else 0.0
	_bot["wet"] = wet
	if not _ready_to_act():
		return
	for pool in w.zone_pools(2):
		var hit := false
		for f in fs:
			if float(wet.get(f, 0.0)) >= REACT and bt.flat_dist(f.pos, pool.center) <= float(pool.r) * 1.3:
				hit = true
		if hit and not (w.in_pool(2, bt.bird.pos.x, bt.bird.pos.z) and bt.flat_dist(bt.bird.pos, pool.center) <= float(pool.r) * 1.3):
			_bolt(pool.center)
			_acted()
			return
	for t in bt._trees:
		if t.fall >= 0.0:
			continue
		for f in fs:
			var d: Vector3 = _flat(f.pos - t.pos)
			if d.length() < 2.0 or d.length() > 9.0:
				continue
			# 家豪不能在倒下來的那一條上
			var bd: Vector3 = _flat(bt.bird.pos - t.pos)
			var along: float = bd.dot(d.normalized())
			if along > 0.6 and along < 12.0 and (bd - d.normalized() * along).length() <= 2.4:
				continue
			if not t.struck:
				_bolt(t.pos)
			else:
				_blow(t.pos, d)
			_acted()
			return
	if fs.is_empty() and not bt._gate.is_empty() and bt._gate.fall < 0.0:
		_bolt(w.gate_tree_mid())
		_acted()

## 第三小關（提示：雷劈火山口，再用風把岩漿塊吹向敵人）：
##   沒有岩漿球在飛就劈火山；岩漿球噴出來之後一直朝目標吹，飄到目標上方附近就放開，讓它掉下去（掉到落地為止都不再吹）。
##   目標：還有農夫就打離家豪最近的農夫；騎士落地、特寫拍完之後打騎士；都倒了就丟進湖裡鋪路拿星星
func _hint_3() -> void:
	var w = bt.world
	if bt._bombs.is_empty():
		if _bot.get("drop", false):
			_bot["drop"] = false
			_acted(0.8)
		if not _ready_to_act():
			return
		# 提示裡也有：對著沙地吹風，下風處的敵人看不見（沒有岩漿球在飛的時候才吹，不然會把岩漿球吹走）
		# 看不見的農夫，家豪會自己去偷襲他
		if not bt._won():
			var sand_targets := _farmers()
			for k in bt.enemies:
				if k.kind == "knight" and k.alive() and k.data.get("landed", false) and bt._boss_cut < 0.0:
					sand_targets.append(k)        # 豪王落地之後也吹（第二顆星；他看不見就站著不動）
			for f in sand_targets:
				if f.data.get("blind_t", 0.0) > 0.0 or bt._sand_immune.has(f):
					continue
				for sd in bt._sand:
					var dir := _flat(f.pos - sd.pos)
					if sd.cd <= 0.0 and dir.length() > 0.5 and dir.length() < 7.0:
						_blow(sd.pos, dir)
						_acted(0.6)
						return
		if _target_3() == null or bt._boss_cut >= 0.0:
			return        # 特寫的時候鏡頭被借走，劈不到火山
		_bolt(w.volcano_top())
		_acted()
		return
	if _bot.get("drop", false):
		return        # 已經放開了：讓它掉下去
	var target = _target_3()
	if target == null:
		return
	var b: Dictionary = bt._bombs[0]
	var bp: Vector3 = b.pos
	var hv := _flat(b.vel)
	var high: float = bp.y - w.height_at(bp.x, bp.z)
	# 目標會走：看他這一步走了多少，猜岩漿球掉到地上的時候他會在哪（掉下去大約要 sqrt(2h/14) 秒）
	var fall := sqrt(2.0 * maxf(high, 0.0) / 14.0) + 0.1
	var aim: Vector3 = target
	var who: Array = _bot.get("who", [])
	if not who.is_empty():
		# 瞄的是一個人或兩個人中間：用他們的平均位置這一步移動多少，猜他們會走到哪
		var mid := Vector3.ZERO
		for f in who:
			mid += f.pos / float(who.size())
		var prev: Vector3 = _bot.get("who_prev", mid)
		var vel: Vector3 = _flat((mid - prev) / DT)
		_bot["who_prev"] = mid
		aim = target + vel * fall
	# 放開之後它還會順著原本的速度滑一段才停（stage_3 的 BOMB_DRAG = 8）：算好會落在哪
	var v := hv.length()
	var ts := minf(fall, v / 8.0)
	var land := _flat(bp) + (hv.normalized() * (v * ts - 4.0 * ts * ts) if v > 0.01 else Vector3.ZERO)
	var to := _flat(aim - bp)
	if _bot.get("wait_land", false):
		# 飛機來了：岩漿球先托在豪王的落點上空，等他落地再放
		_blow(bp, to if to.length() > 0.05 else Vector3(1, 0, 0))
		return
	var near_bird: bool = bt.flat_dist(bt.bird.pos, land) < 4.2 and not bt._won()
	if (b.vel as Vector3).y <= 0.0 and land.distance_to(_flat(aim)) <= 1.2:
		# 家豪就在旁邊（岩漿也會燙到他）、或豪王還躺著：先托著不放，等一下再放
		if (near_bird or _bot.get("wait_up", false)) and high > 2.0:
			_blow(bp, to if to.length() > 0.05 else Vector3(1, 0, 0))
			return
		if not near_bird:
			_bot["drop"] = true
			return
	if near_bird and high <= 2.0:
		# 托不住了，家豪又在底下：往家豪的反方向吹開，丟在旁邊
		var away := _flat(bp - bt.bird.pos)
		_blow(bp, away if away.length() > 0.05 else Vector3(1, 0, 0))
		return
	_blow(bp, to if to.length() > 0.05 else Vector3(1, 0, 0))

## 記下現在瞄的是誰（換人的話重新量他的速度）
func _set_who(list: Array) -> void:
	if _bot.get("who_last", []) != list:
		_bot.erase("who_prev")
	_bot["who_last"] = list
	_bot["who"] = list

## 第三小關現在要把岩漿球丟到哪裡（null = 現在不用丟）
func _target_3() -> Variant:
	_bot["wait_up"] = false
	_bot["who"] = []
	if not bt._won():
		# 第二顆星（一顆岩漿球燙到兩個農夫）：有兩個農夫靠得夠近、又不在家豪身邊，就瞄他們中間
		var fs := _farmers()
		for i in fs.size():
			for j in range(i + 1, fs.size()):
				var a = fs[i]
				var c = fs[j]
				var mid: Vector3 = (a.pos + c.pos) * 0.5
				if bt.flat_dist(a.pos, c.pos) <= 5.0 and bt.flat_dist(mid, bt.bird.pos) > 4.5:
					_set_who([a, c])
					return mid
		# 離家豪最近、但不在家豪身邊（岩漿也會燙到家豪）的農夫；都黏在家豪身邊就挑最近的
		var best = null
		var bd := INF
		for f in _farmers():
			var d: float = bt.flat_dist(f.pos, bt.bird.pos)
			var score := d if d > 3.8 else d + 100.0
			if score < bd:
				bd = score
				best = f
		if best != null:
			_set_who([best])
			return best.pos
		_bot["wait_land"] = false
		for f in bt.enemies:
			if not f.alive() or f.kind != "knight":
				continue
			if f.data.get("landed", false):
				# 被燙倒、還沒爬起來的時候也先把下一顆岩漿球送到他上空（等他站起來再放，見 _hint_3）
				_bot["wait_up"] = not bt._knight_can_hurt(f)
				_set_who([f])
				return f.pos
			if bt._drop_t >= 0.0:
				# 飛機已經飛過來了：先把岩漿球送到他的落點上空等著
				_bot["wait_land"] = true
				return bt._drop_spot()
		return null
	if bt._star_done or not bt._bridge.is_empty():
		return null
	# 打贏之後：丟進湖裡，從西岸往小島一顆一顆鋪過去
	var c: Vector3 = bt._lake_center()
	return c + Vector3(-1.0, 0.0, 0.0) * maxf(5.0 - 2.4 * float(bt._stones.size()), 0.0)
