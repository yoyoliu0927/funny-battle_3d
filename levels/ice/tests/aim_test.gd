extends SceneTree
## 綠圈準不準（冰羽踏雪、丹穴山海）：紅線附近每 0.2 公尺取一點，準備階段會亮綠圈的點，
## 和什麼都不放時工人真正走過的軌跡比對。
##   只跌倒不會滑的地方（雪地、草地、石地）不能有綠圈；沒人踩得到的綠圈不能超過 6%（剩下的在紅線最末端）
##   Godot --headless --audio-driver Dummy --path . -s res://levels/ice/tests/aim_test.gd -- --stage=heaven/stage_1
const STILL := preload("res://levels/heaven/tests/still_player.gd")
const STEP := 0.2

func _initialize() -> void:
	_go.call_deferred()

func _seg(bt, p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var t := clampf(Vector2(p.x - a.x, p.z - a.z).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
	return bt.flat_dist(a.lerp(b, t), p)

func _go() -> void:
	var stage := "ice/stage_9"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stage="):
			stage = a.substr(8)
	Engine.set_meta("stage_id", "")
	var sc := (load("res://levels/%s/stage.tscn" % stage) as PackedScene).instantiate()
	sc.get_node("Player").set_script(STILL)
	root.add_child(sc)
	current_scene = sc
	var bt = sc.get_node("Battle")
	await process_frame
	await process_frame
	bt.set_process(false)
	bt.set_physics_process(false)
	if bt.tut:
		bt.tut.stop()
	bt.reset()
	var bi: int = bt.skill_index("banana")
	bt.selected = bi
	var routes: Array = []
	var box := Rect2()
	for f in bt.enemies:
		if f.data.get("guard", f.get_meta("guard", false)):
			continue
		var r: Array = bt.planned_route(f)
		for v in r:
			var q := Vector2(v.x, v.z)
			box = Rect2(q, Vector2.ZERO) if routes.is_empty() and v == r[0] else box.expand(q)
		routes.append(r)
	box = box.grow(0.8)
	var green: Array = []
	var x := box.position.x
	while x <= box.end.x:
		var z := box.position.y
		while z <= box.end.y:
			var p: Vector3 = bt.ground(Vector3(x, 0, z))
			var near := INF
			for r in routes:
				for i in range(1, r.size()):
					near = minf(near, _seg(bt, p, r[i - 1], r[i]))
			if near < 0.8:
				bt.aim_point = p
				bt.aim_error = bt.placement_error(bi, p)
				bt._update_slide_preview()
				if bt.aim_error == "" and bt._aim_on_route:
					green.append(p)
			z += STEP
		x += STEP
	bt.start()
	var steps: Array = []               # [位置, 踩得到嗎]
	for k in 60 * 25:
		if bt.phase != 1:
			break
		bt._step(1.0 / 60.0)
		for f in bt.enemies:
			if bt.moved_this_step(f) >= 0.004 and f.can_slip:
				steps.append(f.pos)
	# 局還沒走完就輸了：剩下的紅線當成走得到
	var rest: Array = []
	for f in bt.enemies:
		if f.state == "rush":
			var prev: Vector3 = f.pos
			for i in range(int(f.data.ri), f.data.rush.size()):
				rest.append([prev, f.data.rush[i]])
				prev = f.data.rush[i]
	var trip := 0
	var miss := 0
	for p in green:
		var hit = null
		for q in steps:
			if bt.flat_dist(q, p) < 0.55:
				hit = q
				break
		if hit != null:
			if not bt.world.on_ice(hit.x, hit.z):
				trip += 1
		elif not rest.any(func(s): return _seg(bt, p, s[0], s[1]) < 0.55):
			miss += 1
	var ok := green.size() > 50 and trip == 0 and miss <= green.size() * 0.06
	print("AIM %s: %s 綠圈 %d 點，只跌倒 %d，踩不到 %d" % [stage, "PASS" if ok else "FAIL", green.size(), trip, miss])
	quit(0 if ok else 1)
