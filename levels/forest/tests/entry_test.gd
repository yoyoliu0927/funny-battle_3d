extends SceneTree
## 剛進關的保護和圈圈判定（五個大關共用）：
##   剛載入多按的 Enter 不開打、一秒後照常；滑鼠沒鎖住會提示；
##   第一步的圈圈：放在圈裡任何地方＝放在正中間；放在圈外會提醒，不會當成做到了
##   Godot --headless --audio-driver Dummy --path . -s res://levels/forest/tests/entry_test.gd -- --stage=ice/stage_9
const STILL := preload("res://levels/heaven/tests/still_player.gd")
var bt
var stage := ""
var fails := 0
var checks := 0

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

func _enter() -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_ENTER
		e.physical_keycode = KEY_ENTER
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
	for n in ["_ice_tut_seen", "_forest_tut_seen", "_tut_done", "_guide_done"]:
		var d = bt.get(n)
		if d is Dictionary:
			d.clear()
	await process_frame
	for m in ["skip_intro", "_end_intro"]:
		if bt.has_method(m) and bt.has_method("guide_wait") and bt.guide_wait():
			bt.call(m)

func _go() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stage="):
			stage = a.substr(8)
	Engine.set_meta("stage_id", "")
	for m in ["ice_tut_force", "forest_tut_force", "liuchiyu_tut_force", "fort_tut_force"]:
		Engine.set_meta(m, true)
	await _load()
	await _wait(0.2)
	await _enter()
	_ok("剛進關多按的 Enter 不會開打", bt.phase == 0)
	await _wait(1.3)
	await _ring()
	bt.reset()
	await process_frame
	await _enter()
	_ok("過一下子（或重來之後）按 Enter 照常開打", bt.phase == 1)
	await _mouse()
	print("SUM %s %d 項，%d 項沒過" % [stage, checks, fails])
	quit(1 if fails > 0 else 0)

func _mouse() -> void:
	await _load()
	bt.player.set("looking", true)
	Engine.set_meta("mouse_hint_force", true)
	await _wait(0.9)
	var h = bt._entry
	if bt.player.get("looking") == true:
		_ok("滑鼠沒鎖住：提示點一下畫面", h._slip.visible)
	paused = true
	await _wait(0.1)
	_ok("暫停時不提示", not h._slip.visible)
	paused = false
	Engine.remove_meta("mouse_hint_force")
	await _wait(0.6)
	_ok("電腦版不提示", not h._slip.visible)

func _ring() -> void:
	var g = bt.get("tut")
	if g == null or not bt.tut_on():
		return
	await _wait(0.2)
	var s: Dictionary = g.steps[g.i]
	if not s.has("item") or s.get("run", false) or s.has("done"):
		return
	bt.select_skill(g._item_no(String(s.item)))
	var c: Vector3 = g._at(s)
	var r := float(s.get("r", 1.2))
	var bad := 0
	for k in 8:
		var a := k * TAU / 8.0
		if g._flat(g.snap(c + Vector3(cos(a), 0, sin(a)) * r * 0.95), c) > 0.001:
			bad += 1
	_ok("圈圈邊邊會吸到正中間", bad == 0)
	var out := c + Vector3(r + 0.15, 0, 0)
	_ok("圈外不會被吸走", g._flat(g.snap(out), out) < 0.001)
	var i0: int = g.i
	if bt.placement_error(bt.selected, out) != "":
		out = c - Vector3(r + 0.15, 0, 0)
	if bt.cast(bt.selected, out):
		await _wait(0.4)
		_ok("放在圈外：不算做到，提醒按 R", g.i == i0 and g._miss >= 0.0 and g._shown == "miss")
	bt.reset()
	await _wait(0.2)
	# 跟玩家一樣：鏡頭對著圈邊、按左鍵
	bt.player.global_position = c + Vector3(0, 9, 7)
	bt.select_skill(g._item_no(String(s.item)))
	var edge: Vector3 = bt.world.ray_ground(c + Vector3(r * 0.8, 6, 0), Vector3.DOWN, 40.0)
	var d: Vector3 = edge - bt.camera.global_position
	bt.player.rotation = Vector3(0, atan2(-d.x, -d.z), 0)
	bt.player.get_node("Head").rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	var n0: int = g._used(String(s.item)).size()
	if bt.try_cast():
		var used: Array = g._used(String(s.item))
		_ok("鏡頭對著圈邊按左鍵：放在正中間", used.size() > n0 and g._flat(used.back().pos, c) < 0.05)
	else:
		_ok("鏡頭對著圈邊按左鍵：放在正中間", false, "放不下去")
	bt.reset()
	await _wait(0.2)
	if bt.cast(bt.selected, g.snap(c + Vector3(0, 0, r * 0.9))):
		await _wait(1.2)
		_ok("放在圈裡：往下一步", g.i > i0 or not bt.tut_on())
