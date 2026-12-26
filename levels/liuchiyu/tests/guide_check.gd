extends SceneTree
## 霧山楓燃「帶路」的自動檢查：一個完全沒玩過、只會照紙條做的玩家，三小關都要打得贏、三顆星都拿得到。
##   Godot --headless --audio-driver Dummy --path . -s res://levels/liuchiyu/tests/guide_check.gd
## 三種玩家（-- --style=…）：
##   ask（預設）＝每一步都按 X 要到答案，再照著做　think＝只看線索、自己想通（不按 X）　wait＝不按 X 也想不通，只等提示自己升階，輸了就重來
## 只測某一關：-- --stage=2　玩家反應幾秒：-- --react=2.0　印出每一步：-- --log
## 截圖：-- --shots=<資料夾>（不能加 --headless；每一步拍一張，瞄準好、按下去之前再拍一張）
## 真的把鏡頭轉到圈圈中央、按左鍵（不直接呼叫道具），所以也會量到「圈圈指的地方點下去有沒有用」。
## 全部通過印出 LIUCHIYU GUIDE: ALL PASS，結束代碼是 0。

const DT := 1.0 / 60.0
var bt
var fails := 0

func _initialize() -> void:
	_go.call_deferred()

func _arg(name: String, def := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
		if a == "--" + name:
			return "1"
	return def

func _check(name: String, ok: bool, detail := "") -> void:
	if not ok:
		fails += 1
	print("[%s] %s %s" % ["PASS" if ok else "FAIL", name, detail])

func _go() -> void:
	Engine.set_meta("liuchiyu_guide_force", true)
	for n in ([1, 2, 3] if _arg("stage") == "" else [int(_arg("stage"))]):
		await _play(n)
	print("LIUCHIYU GUIDE: %s" % ("ALL PASS" if fails == 0 else "FAILED (%d)" % fails))
	quit(fails)

func _play(n: int) -> void:
	for key in ["liuchiyu_goals", "liuchiyu_stars", "liuchiyu_isle", "liuchiyu_new_item", "liuchiyu_intro_gifts", "liuchiyu_cam", "next_scene"]:
		if Engine.has_meta(key):
			Engine.remove_meta(key)
	Engine.set_meta("stage_id", "")
	var path := "res://levels/liuchiyu/stage_%d/stage.tscn" % n
	if _arg("shots") == "":
		change_scene_to_file(path)
	else:                                  # 截圖：換成不鎖游標的玩家（背景跑不搶滑鼠）
		if current_scene:
			current_scene.queue_free()
			await process_frame
		var sc := (load(path) as PackedScene).instantiate()
		sc.get_node("Player").set_script(load("res://levels/forest/tests/still_player.gd"))
		root.add_child(sc)
		current_scene = sc
	for i in 6:
		await process_frame
	bt = current_scene.get_node("Battle")
	bt.set_physics_process(false)
	bt.set_process(false)
	bt._coach = null
	var g = bt.guide
	_check("第%d關有帶路" % n, g != null)
	if g == null:
		return
	g.set_process(false)
	var hv = bt.hero_view
	hv.set_process(false)
	var react := float(_arg("react", "1.6"))
	var real := 0.0              # 真實時間
	var acc := 0.0
	var seen := ""               # 紙條上現在這一步，和看到它多久了
	var held := 0.0
	var wrong := 0
	var clicks := 0
	var shot := ""
	var shots := 0
	var blank := 0.0             # 開打後，畫面上沒有任何指示最久幾秒
	var blank_max := 0.0
	var worst := 0.0             # 圈圈離畫面中心最遠多少（轉鏡頭要轉多少）
	var hidden := []             # 鏡頭飛到了，圈起來的東西還是被擋住、看不到的步驟
	var limit := 300.0
	var style := _arg("style", "ask")
	var tries := 1
	var asked := 0
	while real < limit and not bt._leaving:
		if bt.defeat_shown:
			if style == "ask" or tries >= 4:
				break
			if _arg("log") != "":
				print("   —— 第 %d 次輸了（戰局 %.1f 秒）" % [tries, bt.time])
			g.tick(DT)                   # 讓它記下「輸了一次」
			tries += 1
			bt.reset()
			held = 0.0
			seen = ""
			continue
		real += DT
		acc += DT * Engine.time_scale
		while acc >= DT:
			acc -= DT
			bt._physics_process(DT)
		bt._process(DT * Engine.time_scale)
		hv._process(DT * Engine.time_scale)
		g.tick(DT)
		if bt._won() and bt._star_done and (n == 3 or bt._exit_i >= 1):
			break
		var on: bool = g.showing() and not g.now.is_empty()
		if bt.phase == bt.Phase.RUNNING and not g.showing():
			blank += DT * Engine.time_scale
			blank_max = maxf(blank_max, blank)
		else:
			blank = 0.0
		if not on:
			held = 0.0
			seen = ""
			continue
		var m: Dictionary = g.now
		if "%s%d" % [m.id, g.level()] != seen:
			seen = "%s%d" % [m.id, g.level()]
			held = 0.0
			if _arg("log") != "":
				print("   %6.1f 秒（戰局 %.1f）%s：%s" % [real, bt.time, seen, _strip_text(g)])
		held += DT
		if held < react or hv.busy:
			if _arg("shots") != "" and held >= react * 0.6 and not hv.busy and shot != seen:
				shot = seen
				await _snap("%d_%02d_%s" % [n, shots, seen])
				shots += 1
			continue
		if m.has("key"):
			if m.id == "peek":
				g.did("peek")
			elif m.id == "start":
				bt.start()
			held = 0.0
			continue
		var known: bool = g.knows(String(m.id))      # 做過的事：看到「記得嗎？」就會了
		if style == "ask" and g.level() < 3 and not known:
			g.ask()
			asked += 1
			held = 0.0
			seen = ""
			continue
		if style == "wait" and g.level() < 3 and not known:
			continue
		if style == "think" and g.level() < 3 and not known and held < react + 2.0:
			continue                       # 看完線索，想兩秒
		var k: int = bt.skill_index(m.item)
		if bt.selected != k:
			bt.select_skill(k)
			held = react + 1.4           # 換好道具，再半秒多才按
			continue
		var cam: Camera3D = bt.player.get_node("Head/Camera3D") if bt.player.has_node("Head/Camera3D") else bt.camera
		if g.level() == 3 and (g._off_screen(m.at) or bt.world.view_blocked(cam.global_position, m.at)):
			hidden.append(seen)
			if _arg("log") != "":
				print("   看不到 %s：畫面外 %s，目標 %s，鏡頭 %s" % [seen, g._off_screen(m.at), m.at, cam.global_position])
			if _arg("shots") != "":
				await _snap("%d_hidden_%s" % [n, seen])
		worst = maxf(worst, rad_to_deg((-cam.global_basis.z).angle_to(m.at - cam.global_position)))
		_aim(cam, m.at)
		if not m.hit.call() and g.level() < 3:       # 還沒圈起來的時候瞄不到：那就再要一點提示
			g.ask()
			asked += 1
			held = react * 0.5
			continue
		if not m.hit.call():
			wrong += 1
			if wrong < 6:
				print("   指著圈圈中央卻點不到：%s" % seen)
			held = 0.0
			continue
		clicks += 1
		bt._click()
		held = 0.0
	Engine.time_scale = 1.0
	if bt._won() and not bt._star_done:
		for i in 60 * 30:
			bt._physics_process(DT)
			bt._process(DT)
			if bt._star_done or bt._leaving:
				break
	bt._tick_goals()
	var marks: PackedStringArray = []
	var stars := 0
	for goal in bt._stage_goals():
		marks.append(("★" if goal[1] else "☆") + goal[0])
		stars += 1 if goal[1] else 0
	_check("第%d關%s 玩家打得贏" % [n, style], bt._won(), "（第 %d 次，要了 %d 次提示，%s，真實 %.0f 秒、戰局 %.1f 秒，家豪 %.1f/%.1f，點了 %d 下）" % [tries, asked, bt.outcome, real, bt.time, bt.bird.hp, bt.bird.max_hp, clicks])
	_check("第%d關三顆星" % n, stars == 3, "　".join(marks))
	print("     發現 %d/%d" % [g.found(), g.finds.size()])
	_check("第%d關圈圈中央都點得到" % n, wrong == 0, "點不到 %d 次" % wrong)
	_check("第%d關圈起來的東西都看得到" % n, hidden.is_empty(), str(hidden))
	print("     沒有指示最久 %.1f 秒；最多要轉 %.0f 度" % [blank_max, worst])
	await create_timer(1.3).timeout

func _snap(name: String) -> void:
	for i in 2:
		await process_frame
	RenderingServer.force_draw()
	DirAccess.make_dir_recursive_absolute(_arg("shots"))
	root.get_viewport().get_texture().get_image().save_jpg(_arg("shots").path_join(name + ".jpg"), 0.85)

func _strip_text(g) -> String:
	var out := ""
	for l in g._row.find_children("*", "Label", true, false):
		out += l.text + " "
	return out + "／" + g._why.text

func _aim(cam: Camera3D, at: Vector3) -> void:
	var d := at - cam.global_position
	bt.player.global_rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
	bt.player.get_node("Head").rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	d = at - cam.global_position
	bt.player.global_rotation.y = atan2(-d.x, -d.z)
	bt.player.get_node("Head").rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
