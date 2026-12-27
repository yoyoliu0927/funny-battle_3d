extends SceneTree
## 北方的關（冰雪、丹穴山）：按開始後自動跟著家豪，WASD／空白／Shift 接手自由飛，按 C 才再跟著，重來回到準備時的鏡頭。
## Godot --headless --audio-driver Dummy --path . -s res://levels/ice/tests/auto_follow.gd -- --stage=ice/stage_12
## 印 AUTOFOLLOW: PASS／FAIL。開視窗、加 --out=<資料夾> 會截圖。
const STILL := preload("res://levels/heaven/tests/still_player.gd")
var bt
var hv
var stage := "ice/stage_9"
var out := ""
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

func _until(cond: Callable, sec := 6.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await process_frame
	return cond.call()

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

func _settled() -> bool:
	return hv.following and not hv.busy

func _go() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stage="):
			stage = a.substr(8)
		if a.begins_with("--out="):
			out = a.substr(6)
			DirAccess.make_dir_recursive_absolute(out)
	Engine.set_meta("stage_id", "")
	var sc := (load("res://levels/%s/stage.tscn" % stage) as PackedScene).instantiate()
	sc.get_node("Player").set_script(STILL)
	root.add_child(sc)
	current_scene = sc
	bt = sc.get_node("Battle")
	await _wait(0.6)
	hv = bt.hero_view
	if bt.tut_on():
		bt.tut.stop()
	bt._demo_playing = false
	await _until(func(): return not hv.busy)
	await _wait(0.3)
	var keys := ["move_left", "move_right", "move_forward", "move_back", "fly_up", "fly_down"]
	var prep: Vector3 = bt.camera.global_position
	_ok("準備時還是看全場", not hv.following)
	for i in keys.size():
		bt.start()
		var ok: bool = await _until(_settled)
		_ok("第 %d 次開始：自動跟著家豪" % (i + 1), ok and bt.camera.current and hv.on_screen(hv.hero_pos.call()), "phase %d" % bt.phase)
		if i == 0:
			await _snap("1_auto")
		if bt.phase == bt.Phase.RUNNING:
			var p0: Vector3 = bt.camera.global_position
			Input.action_press(keys[i])
			await process_frame
			await process_frame
			_ok("按 %s 接手自由飛，鏡頭不跳" % keys[i], not hv.following and bt.player.is_physics_processing() and bt.camera.global_position.distance_to(p0) < 0.8,
				"（移 %.2f 公尺）" % bt.camera.global_position.distance_to(p0))
			Input.action_release(keys[i])
			await _wait(0.5)
			_ok("放開之後不會自己黏回去", not hv.following)
			if i == 0:
				await _snap("2_free")
			if bt.phase == bt.Phase.RUNNING and hv._can():
				_key(KEY_C)
				_ok("按 C 再跟著", await _until(_settled, 3.0))
		bt.reset()
		await _wait(0.2)
		_ok("重來：回到準備時的鏡頭", not hv.following and not hv.busy and bt.camera.current and bt.player.is_physics_processing() and bt.camera.global_position.distance_to(prep) < 0.3,
			"（差 %.2f 公尺）" % bt.camera.global_position.distance_to(prep))
	await _snap("3_reset")
	# 按住 W 的時候按開始：玩家正在飛，不要搶
	Input.action_press("move_forward")
	bt.start()
	await _wait(0.4)
	Input.action_release("move_forward")
	await _wait(0.8)
	_ok("正在飛的時候按開始：不搶鏡頭", not hv.following and not hv.busy)
	bt.reset()
	await _wait(0.3)
	# 準備時自己按了 C：照原本的，重來之後還是跟著
	_key(KEY_C)
	await _until(_settled)
	bt.start()
	await _wait(0.5)
	bt.reset()
	await _wait(0.3)
	_ok("準備時自己按 C：重來之後還是跟著", hv.following)
	print("AUTOFOLLOW %s: %s" % [stage, "PASS" if fails == 0 else "FAIL (%d)" % fails])
	quit(fails)
