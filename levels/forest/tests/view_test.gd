extends SceneTree
## 視角（hero_view.gd）和拍立得特寫（photo_inset.gd）的測試。五個大關共用（要塞要加 --nointro）：
## Godot --headless --audio-driver Dummy --path . -s res://levels/forest/tests/view_test.gd -- --stage=ice/stage_12 "--cast=banana,-6,-6.8;banana,-2,-7.8"
## 印 VIEW: PASS／FAIL。在背景開視窗、加 --out=<資料夾> 會截圖。按鍵是塞事件進去的，不碰真的滑鼠鍵盤。
const STILL := preload("res://levels/heaven/tests/still_player.gd")
var bt
var hv
var out := ""
var stage := "forest/stage_1"
var casts := ""
var mode := "all"                # all；--run=free／follow 只跑那一種視角的一局
var fails := 0

func _initialize() -> void:
	_go.call_deferred()

func _ok(name: String, ok: bool, detail := "") -> void:
	if not ok:
		fails += 1
	print("[%s] %s %s %s" % ["PASS" if ok else "FAIL", stage, name, detail])

func _wait(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await process_frame

func _until(cond: Callable, sec := 8.0) -> void:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await process_frame

func _snap(name: String) -> void:
	if out == "":
		return
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [stage.replace("/", "_"), name]))

func _key(code: int) -> void:
	for down in [true, false]:
		var k := InputEventKey.new()
		k.physical_keycode = code
		k.keycode = code
		k.pressed = down
		root.push_input(k, true)

## 北方的關開打會自動跟著家豪：要測自由飛的時候按一下 WASD
func _free_after_start() -> void:
	if not bt.has_method("_auto_follow_begin"):
		return
	await _until(func(): return hv.following)
	Input.action_press("move_left")
	await _until(func(): return not hv.following)
	Input.action_release("move_left")

func _look_away() -> void:
	bt.player.global_rotation.y += PI
	bt.player.get_node("Head").rotation.x = 0.35

func _cast_all() -> void:
	for c in casts.split(";", false):
		var p := c.split(",")
		var i: int = bt.skill_index(p[0])
		bt.cooldowns[i] = 0.0
		var at := Vector3.ZERO
		if p[1] == "cannon":
			at = bt.world.cannon_bait_spot()
		else:
			at = Vector3(float(p[1]), 0, float(p[2]))
		bt.cast(i, bt.ground(at) if bt.has_method("ground") else bt._ground(at))

func _cam() -> Camera3D:
	return root.get_viewport().get_camera_3d()

## 飛的時候一格一格量：不能歪斜、不能跳
func _fly_c(tag: String) -> void:
	var last := _cam().global_transform
	_key(KEY_C)
	_ok(tag + " 按 C 會飛", hv.busy)
	var roll := 0.0
	var step := 0.0
	var turn := 0.0
	var n := 0
	while hv.busy and n < 3000:
		await process_frame
		if _cam() != hv._cam and _cam() != bt.camera:
			break
		var x := _cam().global_transform
		roll = maxf(roll, absf(x.basis.x.y))
		step = maxf(step, x.origin.distance_to(last.origin))
		turn = maxf(turn, (-x.basis.z).angle_to(-last.basis.z))
		last = x
		n += 1
	_ok(tag + " 不歪斜、不跳", roll < 0.001 and step < 2.5 and turn < 0.6, "（一格最多 %.2f 公尺、%.0f 度，%d 格）" % [step, rad_to_deg(turn), n])
	await process_frame
	_ok(tag + " 看得到家豪", hv.on_screen(hv.hero_pos.call()))

## 打一局，一格一格看：主畫面有沒有被切走、家豪在不在畫面裡、照片有沒有蓋到他
func _run(tag: String) -> void:
	var total := 0
	var away := 0
	var lost := 0
	var cover := 0
	var shots := 0
	var step := 0.0
	var spin := 0.0
	var fired := 0
	var back_cut := false
	var was := false
	var said := []
	var last := _cam().global_transform
	var snap_at := 0.8
	var pics := 0
	var t0 := Time.get_ticks_msec()
	while bt.phase == bt.Phase.RUNNING and bt.bird.state != "lifted" and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
		if bt.phase != bt.Phase.RUNNING or bt.bird.state == "lifted":
			break
		var c := _cam()
		var cu = bt.get("_closeup")
		if cu is Node and cu.active:      # 大砲發射：主角就是家豪，照樣整個畫面播
			fired += 1
			back_cut = true
			if fired == 25:
				await _snap(tag + "_cannon")
			continue
		if bt.has_method("_camera_borrowed") and bt._camera_borrowed():
			last = c.global_transform
			continue
		if back_cut:                    # 大砲特寫播完切回來那一刀不算跳
			back_cut = false
			last = c.global_transform
		total += 1
		if c != bt.camera:
			away += 1
			last = c.global_transform
			continue
		var h: Vector3 = bt.bird.node.global_position
		if not hv.on_screen(h):
			lost += 1
		step = maxf(step, c.global_position.distance_to(last.origin) / maxf(root.get_process_delta_time() * 60.0, 1.0))     # 電腦卡一下的那一格本來就會走比較遠
		spin = maxf(spin, (-c.global_basis.z).angle_to(-last.basis.z))
		last = c.global_transform
		var ins = bt.get("_inset")
		if ins == null:
			if out != "" and bt.time > snap_at:
				snap_at = bt.time + 2.2
				await _snap("%s_t%02d" % [tag, int(bt.time * 10.0)])
				last = _cam().global_transform
			continue
		if ins.live and not was:
			shots += 1
			said.append("%.1f %s" % [bt.time, ins._cards[ins._now].label.text])
		elif ins.live and said.size() > 0 and not String(said.back()).ends_with(ins._cards[ins._now].label.text):
			shots += 1
			said.append("%.1f %s" % [bt.time, ins._cards[ins._now].label.text])
		was = ins.live
		var hp := c.unproject_position(h + Vector3(0, 0.8, 0))
		for cd in ins._cards:
			if cd.root.visible and Rect2(cd.root.position, cd.root.size).has_point(hp) and cd.state == "live":
				cover += 1
		if out != "" and (bt.time > snap_at or (ins.live and pics < shots and ins._cards[ins._now].t > 0.35)):
			if ins.live and pics < shots:
				pics = shots
				await _snap("%s_photo%d" % [tag, shots])
			elif bt.time > snap_at:
				snap_at = bt.time + 2.2
				await _snap("%s_t%02d" % [tag, int(bt.time * 10.0)])
			last = _cam().global_transform
	_ok(tag + " 開打後主畫面沒有被切走", away == 0, "（%d／%d 格被切走）" % [away, total])
	_ok(tag + " 家豪一直在畫面裡", lost <= total / 50, "（%d／%d 格不在）" % [lost, total])
	_ok(tag + " 照片沒蓋到家豪", cover <= total / 50, "（%d 格蓋到）" % cover)
	_ok(tag + " 鏡頭不跳", step < 1.2 and spin < 0.35, "（一格最多 %.2f 公尺、%.0f 度）" % [step, rad_to_deg(spin)])
	print("  %s 照片 %d 張：%s　大砲特寫 %d 格　結果 %s" % [tag, shots, said, fired, bt.outcome])

## 開打後、自由飛行：家豪還在畫面裡、但快到邊緣了，就要提醒
func _early_tip() -> void:
	bt.reset()
	await _wait(0.3)
	hv._go(hv.pose.call())
	await _until(func(): return not hv.busy)
	bt.start()
	await _free_after_start()
	# 站在家豪旁邊 9 公尺、平平地看他（「看全場」有的關卡幾乎在正上方，轉左右沒有用）
	var at: Vector3 = hv.hero_pos.call()
	var eye := at + Vector3(0, 3.5, 9.0)
	hv._place_player(Transform3D(Basis.looking_at(at + Vector3(0, 0.6, 0) - eye), eye))
	var t0 := Time.get_ticks_msec()
	var off_at := 0                 # 家豪第一次偏掉（快到邊緣）是什麼時候
	var seen := -1.0
	var word := ""
	while Time.get_ticks_msec() - t0 < 2500 and seen < 0.0:
		# 每一格轉一點，讓家豪一直停在離右邊緣 6% 的地方
		for k in 6:
			var c := bt.camera as Camera3D
			var vs := root.get_visible_rect().size
			var q: Vector3 = hv.hero_pos.call() + Vector3(0, 0.6, 0)
			var x := c.unproject_position(q).x if not c.is_position_behind(q) else vs.x
			bt.player.global_rotation.y += clampf((vs.x - vs.y * 0.065 - x) / vs.x, -1.0, 1.0) * 0.9
		await process_frame
		if off_at == 0 and not hv._sees(true):
			off_at = Time.get_ticks_msec()
		if hv.tip_on():
			seen = (Time.get_ticks_msec() - off_at) / 1000.0
			word = hv._tip_text.text
	var hp: Vector3 = hv.hero_pos.call()
	_ok("家豪快跑出畫面就提醒", seen > 0.0 and seen < 1.2, "（%.1f 秒：%s）%s" % [seen, word, "" if seen > 0.0 else
		" 家豪在 %s／%s，能不能提醒 %s，phase %d" % [bt.camera.unproject_position(hp + Vector3(0, 0.6, 0)), root.get_visible_rect().size, hv._can(), bt.phase]])
	if out != "":
		await _wait(0.25)            # 紙條淡入完再拍
	await _snap("early_tip")

## 跟拍途中、C 飛到一半、自由飛行時，關卡自己的過場來借鏡頭：過場要播得出來，播完要回到原本的視角
func _borrow() -> void:
	var cuts := {}
	if bt.has_method("_collect_star"):
		cuts["拿星星"] = [func(): bt._star_done = false; bt._collect_star(true), func(): return bt._cut_t > 0.0, Callable()]
	if bt.has_method("_begin_closeup"):
		cuts["雷劈枯樹"] = [bt._begin_closeup, func(): return bt._closeup, bt._end_closeup]
	if bt.has_method("_start_gate_cut"):
		cuts["樹砸守門員"] = [bt._start_gate_cut, func(): return bt._gate_cut >= 0.0, bt._end_gate_cut]
	if bt.has_method("_start_boss_cut"):
		cuts["魔王登場"] = [bt._start_boss_cut, func(): return bt._boss_cut >= 0.0, bt._end_boss_cut]
	if stage.begins_with("fort") and not bt.towers.is_empty():
		cuts["炮塔升起"] = [func(): bt._start_cut(bt.towers[0]), func(): return bt._cut_t >= 0.0, bt._end_cut]
	for n in cuts:
		var c: Array = cuts[n]
		for how in ["跟著", "飛到一半", "自由"]:
			if hv.following:
				hv._take_over()
			await _wait(0.2)
			if how != "自由":
				_key(KEY_C)
				await _wait(0.2)
				if how == "跟著":
					await _until(func(): return not hv.busy)
			c[0].call()
			await _wait(0.5)
			var cam := _cam()
			_ok("%s／%s：過場有播、鏡頭沒有被搶" % [n, how], c[1].call() and cam != hv._cam and not hv.busy, "（鏡頭離家豪 %.1f 公尺）" % cam.global_position.distance_to(hv.hero_pos.call()))
			if c[2].is_valid():
				c[2].call()
			await _until(func(): return not c[1].call())
			await _wait(0.4)
			_ok("%s／%s：播完回到原本的視角" % [n, how], _cam() == bt.camera and hv.following == (how != "自由")
				and bt.player.is_physics_processing() == (how == "自由") and (how == "自由" or hv.on_screen(hv.hero_pos.call())))

func _go() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
			DirAccess.make_dir_recursive_absolute(out)
		if a.begins_with("--stage="):
			stage = a.substr(8)
		if a.begins_with("--cast="):
			casts = a.substr(7)
		if a.begins_with("--run="):
			mode = a.substr(6)
	Engine.set_meta("stage_id", "")
	Engine.set_meta("liuchiyu_intro_gifts", true)
	if stage.begins_with("fort"):          # 說明頁會把遊戲暫停：先當作都看過了（寫在測試自己的 HOME）
		load("res://levels/fort/fort_progress.gd").mark_known(["controls", "controls_more", "auto", "feed", "banana", "rock", "vision", "first_strike",
			"bomber", "cannon", "turret", "respawn", "commander", "commander_rage", "wind", "first_cast", "tip_height"])
	var sc := (load("res://levels/%s/stage.tscn" % stage) as PackedScene).instantiate()
	sc.get_node("Player").set_script(STILL)
	root.add_child(sc)
	current_scene = sc
	bt = sc.get_node("Battle")
	if "cuts_in_tests" in bt:
		bt.cuts_in_tests = true
	await _wait(0.6)
	hv = bt.hero_view
	if bt.has_method("_end_intro"):
		bt._end_intro()
		await _wait(0.1)
	if bt.has_method("tut_on") and bt.tut_on():     # 引導在進場鏡頭播完才開始，所以要等進場結束再關
		bt.tut.stop()
		await _until(func(): return not hv.busy)
	var ft = bt.get("_tut")
	if ft != null and ft.has_method("is_open") and ft.is_open():
		ft.close()
	await _wait(0.2)
	if "_demo_playing" in bt:
		bt._demo_playing = false
	if mode == "borrow":
		await _borrow()
		print("VIEW %s（%s）: %s" % [stage, mode, "PASS" if fails == 0 else "FAIL (%d)" % fails])
		quit(fails)
		return
	if mode == "all":
		_ok("一進關是原本的自由飛行", bt.camera.current and not hv.following)
		await _wait(2.8)
		_ok("看得到的時候不提醒", not hv.tip_on())
		_look_away()
		await _until(func(): return hv.tip_on())
		_ok("準備時偏掉會提醒", hv.tip_on())
	if mode != "free":
		await _fly_c("換成跟著")
		_ok("跟著：在家豪背後", hv.following and (-bt.camera.global_basis.z * Vector3(1, 0, 1)).normalized().dot(Vector3(sin(hv.facing.call()), 0, cos(hv.facing.call()))) > 0.9)
		_ok("跟著：滑鼠還是 player.gd 在管", bt.player.is_processing_unhandled_input() and not bt.player.is_physics_processing())
		await _wait(1.1)
		if bt.has_method("_aimed_person"):
			_ok("跟著：準心沒有指在家豪身上（不然不能施法）", bt._aimed_person() != bt.bird)
		await _snap("follow_prep")
	_cast_all()
	if mode == "free":
		await _snap("free_prep")
	bt.start()
	if mode == "free":
		await _free_after_start()
	await _run("跟著" if mode != "free" else "自由")
	await _until(func(): return bt.phase == bt.Phase.ENDED, 4.0)
	await _wait(0.8)
	await _snap(("follow" if mode != "free" else "free") + "_end")
	bt.reset()
	await _wait(0.4)
	if mode == "all":
		_ok("重來之後還是跟著", hv.following and hv.on_screen(hv.hero_pos.call()))
		# WASD 接手：從現在的位置開始，不跳
		var p0 := bt.camera.global_position as Vector3
		Input.action_press("move_left")
		await process_frame
		await process_frame
		_ok("按 WASD 馬上接手自由飛", not hv.following and bt.player.is_physics_processing() and bt.camera.global_position.distance_to(p0) < 0.6,
			"（移 %.2f 公尺）" % bt.camera.global_position.distance_to(p0))
		Input.action_release("move_left")
		await _wait(0.2)
		await _fly_c("再跟著")
		await _fly_c("看全場")
		_ok("看全場之後是自由飛行", not hv.following and bt.player.is_physics_processing() and bt.camera.current)
		await _snap("all_view")
		# 飛到一半按 WASD
		_key(KEY_C)
		await _wait(0.15)
		var p1 := _cam().global_position
		Input.action_press("move_right")
		await process_frame
		await process_frame
		_ok("飛到一半也能接手", not hv.busy and not hv.following and bt.camera.current and bt.camera.global_position.distance_to(p1) < 1.0)
		Input.action_release("move_right")
		await _early_tip()
	print("VIEW %s（%s）: %s" % [stage, mode, "PASS" if fails == 0 else "FAIL (%d)" % fails])
	if out != "":
		FileAccess.open(out.path_join("DONE_%s_%s" % [stage.replace("/", "_"), mode]), FileAccess.WRITE).store_string("ok")
	quit(fails)
