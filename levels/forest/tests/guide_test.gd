extends SceneTree
## 「帶著做」新手引導的自動測試（五個大關共用）：機器人照著紙條做，確認
##   照做＝每一步自己往下、不用按 Enter；X＝整段跳過；直接按 Enter＝馬上開打，都不會被引導擋住。
##   Godot --headless --audio-driver Dummy --path . -s res://levels/forest/tests/guide_test.gd -- --stage=ice/stage_9 [--out=截圖資料夾] [--only=do]
const STILL := preload("res://levels/heaven/tests/still_player.gd")
var bt
var stage := ""
var out := ""
var only := ""
var fails := 0
var checks := 0
var shots := 0
var trail: Array = []

func _initialize() -> void:
	_go.call_deferred()

func _ok(what: String, yes: bool, more := "") -> void:
	checks += 1
	print("[%s] %s %s %s" % ["PASS" if yes else "FAIL", stage, what, more])
	if not yes:
		fails += 1

func _wait(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await process_frame

func _snap(what: String) -> void:
	if out == "":
		return
	RenderingServer.force_draw(true)
	await process_frame
	shots += 1
	root.get_viewport().get_texture().get_image().save_png(out.path_join("%s_%02d_%s.png" % [stage.replace("/", "_"), shots, what]))

func _key(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame

func _load() -> void:
	if current_scene:
		current_scene.free()
	var sc := (load("res://levels/%s/stage.tscn" % stage) as PackedScene).instantiate()
	sc.get_node("Player").set_script(STILL)
	root.add_child(sc)
	current_scene = sc
	bt = sc.get_node("Battle")
	await _wait(0.5)
	for m in ["skip_intro", "_end_intro"]:
		if bt.has_method(m) and bt.guide_wait():
			bt.call(m)
	await _wait(0.3)
	trail.clear()

## 清掉「這次開遊戲已經教過」的記號，才能重新載入再測
func _forget() -> void:
	for n in ["_ice_tut_seen", "_forest_tut_seen", "_tut_done", "_guide_done"]:
		var d = bt.get(n)
		if d is Dictionary:
			d.clear()

func _look(p: Vector3) -> void:
	var pl: Node3D = bt.player
	var eye: Vector3 = bt.camera.global_position
	var d := p - eye
	pl.rotation = Vector3(0, atan2(-d.x, -d.z), 0)
	(pl.get_node("Head") as Node3D).rotation.x = atan2(d.y, Vector2(d.x, d.z).length())

## 照著紙條做一個動作
func _act() -> void:
	if bt.hero_view.busy:                 # 鏡頭還在飛
		return
	var g = bt.tut
	var s: Dictionary = g.steps[g.i]
	match String(g._phase_now):
		"pick":
			await _key(KEY_1 + g._item_no(String(s.item)))
		"aim":
			_look(g._target)
		"fly":
			bt.player.global_position += Vector3(0, 0.8, 0)
		"drop":
			if s.get("hold", false):
				for k in 20:                      # 按住左鍵：直接叫道具每一格的持續施放
					if bt.tut_on() and g._target != null:
						_look(g._target)
						bt._update_aim()
						_hold(1.0 / 60.0)
					await process_frame
			else:
				bt.try_cast()
		"key":
			match String(s.key):
				"Tab":
					bt.force_top = true
					await _wait(0.3)
					bt.force_top = false
				"rmb_hold":                      # 測試沒有鎖游標，按不到右鍵：直接當作按過了
					s.done = func(): return true
				"lmb":
					_look(g._target)
					await _wait(0.3)
					bt.cannon_fire_req = true

func _hold(dt: float) -> void:
	var it = bt.items[bt.selected]
	var p = bt.aim_point
	if p == null:
		return
	var dir: Vector3 = ((p as Vector3) - bt.camera.global_position) * Vector3(1, 0, 1)
	bt.blow_sand(p, dir.normalized())
	bt.on_wind(p, dir.normalized(), dt)

func _do_it() -> void:
	await _load()
	_ok("一進關就有引導", bt.tut_on())
	if not bt.tut_on():
		return
	var g = bt.tut
	await _wait(0.4)
	var last := ""
	var t0 := Time.get_ticks_msec()
	var prep_steps := 0
	while bt.tut_on() and Time.get_ticks_msec() - t0 < 70000:
		var now := "%d%s" % [g.i, g._phase_now]
		if now != last and g._phase_now != "":
			last = now
			trail.append(now)
			var t9 := Time.get_ticks_msec()
			while bt.hero_view.busy and Time.get_ticks_msec() - t9 < 2500:
				await process_frame
			await _wait(0.12)
			await _snap(now)
		if not bt.tut_on():
			break
		if g._phase_now == "start":
			if bt.phase == 0:
				prep_steps = g.i
				await _wait(0.4)
				await _key(KEY_ENTER)
		elif g._phase_now != "":
			await _act()
		await _wait(0.12)
		if bt.phase == 2 or bt.defeat_shown:
			break
	var run_steps: Array = g.steps.filter(func(s): return s.get("run", false))
	_ok("照做：準備的步驟都自己往下了", prep_steps == g.steps.size() - run_steps.size() - 1, "走過 %s" % [trail])
	_ok("照做：沒有「沒放到圈圈裡」", not ("miss" in " ".join(trail)) and g._miss < 0.0)
	if not run_steps.is_empty():
		_ok("照做：開打後的步驟也教完了", not bt.tut_on() and bt.phase != 2 or g.i >= g.steps.size(), "停在 %d／%d" % [g.i, g.steps.size()])
	await _wait(0.2)
	_ok("教完速度恢復正常", is_equal_approx(Engine.time_scale, 1.0) or bt.phase != 1, "%.2f" % Engine.time_scale)
	var t1 := Time.get_ticks_msec()
	while bt.phase == 1 and not bt.defeat_shown and Time.get_ticks_msec() - t1 < 25000:
		await process_frame
	print("RESULT %s 只照引導做：%s" % [stage, bt.outcome if bt.outcome != "" else "還在打"])

func _skip_it() -> void:
	_forget()
	await _load()
	_ok("可以重看", bt.tut_on())
	await _wait(0.2)
	await _key(KEY_X)
	_ok("按 X 整段跳過", not bt.tut_on() and not bt.tut._strip.visible and not bt.tut._board.visible)
	await _key(KEY_ENTER)
	await _wait(0.2)
	_ok("跳過後照常開打", bt.phase == 1)

func _enter_it() -> void:
	_forget()
	await _load()
	await _wait(1.0)               # 剛進關 1 秒內的 Enter 不算（entry_help.gd）
	await _key(KEY_ENTER)
	await _wait(0.3)
	_ok("教到一半直接按 Enter 就開打", bt.phase == 1)
	var g = bt.tut
	_ok("開打後不再教準備的步驟", not bt.tut_on() or bool(g.steps[g.i].get("run", false)))

func _go() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stage="):
			stage = a.substr(8)
		if a.begins_with("--out="):
			out = a.substr(6)
			DirAccess.make_dir_recursive_absolute(out)
		if a.begins_with("--only="):
			only = a.substr(7)
	Engine.set_meta("stage_id", "")
	for m in ["ice_tut_force", "forest_tut_force", "liuchiyu_tut_force", "fort_tut_force"]:
		Engine.set_meta(m, true)
	await _do_it()
	if only != "do":
		await _skip_it()
		await _enter_it()
	var need := 4 if only == "do" else 9      # 關卡的程式壞掉時，檢查跑到一半就停了：項目不夠也算沒過
	if checks < need:
		fails += 1
		print("[FAIL] %s 只跑了 %d 項檢查（至少要 %d 項），關卡沒有正常載入" % [stage, checks, need])
	print("GUIDE %s: %s" % [stage, "PASS" if fails == 0 else "FAIL (%d)" % fails])
	if out != "":
		FileAccess.open(out.path_join("DONE"), FileAccess.WRITE).store_string("ok")
	quit(fails)
