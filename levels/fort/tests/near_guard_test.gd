extends SceneTree
## 2-3（指揮官的院子）：用飼料把家豪帶到一個還沒發現他的守衛旁邊，家豪應該順手偷襲那個守衛，
##   而不是掉頭跑去找遠處的指揮官。
##   Godot --headless --audio-driver Dummy --path . -s res://levels/fort/tests/near_guard_test.gd
## 印 NEAR_GUARD: PASS／FAIL。

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var sc: Node = (load("res://levels/fort/stage_3/stage.tscn") as PackedScene).instantiate()
	root.add_child(sc)
	for i in 5:
		await process_frame
	var b: Node = sc.get_node("Battle")
	b.start()
	# 直接把家豪擺到第 1 個守衛背後 1.5 公尺（模擬飼料帶過去、剛吃完），守衛還沒發現他
	var g = b.farmers[0]
	var back := Vector3(sin(g.yaw), 0, cos(g.yaw))
	b.bird.pos = b._ground(g.pos - back * 1.5)
	b.bird.set_state("linger")
	b.bird.t = 99.0
	var picked: String = ""
	var sneaked := false
	for i in 60 * 3:
		b._step(1.0 / 60.0)
		if i == 2:
			picked = b.bird.target.name if b.bird.target else "（無）"
		if g.hp < g.max_hp:
			sneaked = true
			break
	print("家豪選的目標：%s（守衛是 %s，aggro=%s）" % [picked, g.name, g.aggro])
	print("守衛血量 %.1f／%.1f" % [g.hp, g.max_hp])
	var ok: bool = picked == g.name and sneaked
	print("NEAR_GUARD: %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)
