extends SceneTree
## 鳥叫在實際打的時候有沒有用：家豪衝向一個「已經看到她」的人，快到的時候在那個人身後放鳥叫。
## 要看到：他轉頭（背對家豪）、家豪這一下是偷襲（重擊）。
## Godot --headless --path . --script res://levels/forest/tests/chirp_check.gd
const DT := 1.0 / 60.0
var bt
var fails := 0

func ok(c: bool, what: String) -> void:
	print("  ", "ok    " if c else "FAIL  ", what)
	if not c:
		fails += 1

func _initialize() -> void:
	_go.call_deferred()

func who(n: String):
	for f in bt.enemies:
		if f.name == n:
			return f
	return null

func _go() -> void:
	change_scene_to_file("res://levels/forest/stage_1/stage.tscn")
	for i in 6:
		await process_frame
	bt = current_scene.get_node("Battle")
	bt.set_physics_process(false)
	bt.set_process(false)
	for d in [4.0, 2.2, 1.3]:
		await _case(d)
	print("CHIRP: ALL PASS" if fails == 0 else "CHIRP: FAILED (%d)" % fails)
	quit(1 if fails > 0 else 0)

## 家豪離伐木2 還有 dist 公尺時放鳥叫
func _case(dist: float) -> void:
	print("== 家豪離他 %.1f 公尺時放鳥叫" % dist)
	bt.reset()
	bt.start()
	var c = who("伐木2")
	for f in bt.enemies:                     # 其他人放遠、不參一腳
		if f != c:
			f.pos = bt.ground(Vector3(-14, 0, 12))
			f.set_state("dead")
	# 家豪從伐木2 正前方走過去（讓他看得到）
	var fwd := Vector3(sin(c.yaw), 0, cos(c.yaw))
	bt.bird.pos = bt.ground(c.pos + fwd * 6.0)
	bt.bird.set_state("charge")
	var guard := 0
	while bt.flat_dist(bt.bird.pos, c.pos) > dist and guard < 900:
		guard += 1
		bt._step(DT)
	print("     放的時候：伐木2 %s　aggro %s　看得到家豪 %s　家豪 %s" % [c.state, c.aggro, bt.sees_bird(c), bt.bird.state])
	var away: Vector3 = c.pos - bt.bird.pos
	away.y = 0.0
	bt.cooldowns[bt.skill_index("decoy")] = 0.0
	var placed: bool = bt.cast(bt.skill_index("decoy"), bt.ground(c.pos + away.normalized() * 2.5))
	ok(placed, "放得下鳥叫")
	# 2.5 秒內：他有沒有轉頭（出招到一半的話，出完招才轉）、轉頭時有沒有背對家豪
	var hp0: float = c.hp
	var n0: int = bt.sneaks
	var turned := false
	var back := false
	for i in int(2.5 / DT):
		bt._step(DT)
		if c.state == "lure" and not turned:
			turned = true
			var facing := Vector3(sin(c.yaw), 0, cos(c.yaw))
			var to_bird: Vector3 = bt.bird.pos - c.pos
			to_bird.y = 0.0
			back = facing.dot(to_bird.normalized()) < 0.0
	ok(turned, "他轉頭看鳥叫")
	ok(back, "轉頭時背對家豪")
	ok(bt.sneaks > n0, "家豪偷襲成功（偷襲 %d 次，他剩 %.1f／%.1f）" % [bt.sneaks - n0, c.hp, hp0])
