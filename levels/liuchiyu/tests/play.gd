extends SceneTree
## 霧山楓燃的「自動試玩」：每一小關各打兩局，印出輸贏和星星，確認
##   「照提示玩（用神蹟動場地上的東西）打得贏」、「什麼都不做拿不到三顆星」。不開視窗：
##   Godot --headless --audio-driver Dummy --path . -s res://levels/liuchiyu/tests/play.gd
## 只測某一關：-- --stage=2　只跑某一種打法：-- --plan=none 或 -- --plan=hint　印出戰鬥紀錄：-- --log
## 打法：
##   none = 完全不放神蹟（家豪自己打）
##   hint = 照開場的提示放（每一關一個很簡單的「看得懂提示的人會這樣玩」的程式，見 _hint_*）
## 戰局照遊戲裡一樣每 1/60 秒算一步（_physics_process），鏡頭不動；直接點擊機關的世界座標。
## 不寫玩家存檔：stage_id 留空，共用程式就不會記「這一關過了」。
## 截圖給評審看：-- --shots=<資料夾>（不能加 --headless；要在背景開視窗：open -g -n -a <Godot.app> --args …）
##   每 SHOT_EVERY 秒拍一張，鏡頭擺在家豪和最近的農夫後上方（像玩家飛在旁邊看）；Player 換成不鎖游標的版本
## 全部符合預期印出 LIUCHIYU PLAY: ALL PASS，結束代碼是 0。

const DT := 1.0 / 60.0
const MAX_FIGHT := 150.0         # 一局最多打幾秒（遊戲內時間）
const AFTER_WIN := 40.0          # 打贏之後再跑幾秒（讓家豪去拿星星）
const ROCK_GUST := 5.0           # 跟 stage_1/battle.gd 一樣：風要吹在離滾石多近

var bt
var fails := 0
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

# ---------------------------------------------------------------- 神蹟的操作

func _blow(p: Vector3) -> void:
	var i: int = bt.skill_index("wind")
	if i < 0:
		return
	bt.select_skill(i)
	if bt.phase == bt.Phase.RUNNING:
		bt.cast(i, p)
	else:
		bt._post_win_click(p)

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
##   開打後 START_AT 秒才開始動手（先觀察場地）；每做完一件事（劈一下、吹倒一棵樹、吹一下滾石／沙地）要等 GAP 秒才做下一件；
##   看到農夫踩進水灘之類的機會，要 REACT 秒才反應過來。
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

func _hint_1() -> void:
	if not _ready_to_act():
		return
	if bt._won():
		if bt.world.tree_in_reach(bt.world.dead_tree_pos()) and bt.world.tree_struck() and bt._star_done:
			_blow(bt.world.dead_tree_pos())
			_acted()
		return
	if not bt._mill_blown:
		_blow(bt.world.windmill_pos())
		_acted()
		return
	for f in _farmers():
		if f.data.get("blind_t", 0.0) > 0.0 or bt._sand_immune.has(f):
			continue
		for sand in bt._sand:
			if sand.cd <= 0.0 and bt.flat_dist(f.pos, sand.pos) <= 7.0:
				_blow(sand.pos)
				_acted()
				return
	if not bt._rock_rolling:
		_blow(Vector3(bt._rock_pos.x, 0.0, bt._rock_pos.y))
		_acted()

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
				_blow(t.pos)
			_acted()
			return
	if fs.is_empty() and not bt._gate.is_empty() and bt._gate.fall < 0.0:
		_bolt(w.gate_tree_mid())
		_acted()

## 切換雷和風，各點火山一次。
func _hint_3() -> void:
	var w = bt.world
	if bt._bombs.is_empty():
		if not _ready_to_act():
			return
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
						_blow(sd.pos)
						_acted(0.6)
						return
		if bt._boss_cut >= 0.0:
			return
		if bt._won():
			if bt._star_done or not bt._bridge.is_empty():
				return
		elif _farmers().is_empty():
			var boss = bt._nearest_foe(bt.bird.pos)
			if not boss or not boss.data.get("landed", false) or not bt._knight_can_hurt(boss):
				return
		_bolt(w.volcano_top())
		_acted()
	elif _ready_to_act() and not bt._bombs[0].has("target"):
		_blow(w.volcano_top())
		_acted()
