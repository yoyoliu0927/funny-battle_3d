extends SceneTree
## 卡關提示：機器人只照提示玩，看過不過得了關。
##   Godot --headless --audio-driver Dummy --path . -s res://levels/fort/tests/hints_check.gd -- --stage=3 --style=ask|wait [--react=1.0]
## ask＝一直按 X 要答案；wait＝從不按 X，只等提示自己變清楚。react＝看到答案後幾秒（真實時間）才動手。
## 每局輸了就按 R 重來，最多 6 局。印 HINTS: PASS／FAIL。

const DT := 1.0 / 60.0

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.get_slice("=", 1)
	return d

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var st := int(_arg("stage", "3"))
	var style := _arg("style", "ask")
	var react := float(_arg("react", "1.0"))
	var sc: Node = (load("res://levels/fort/stage_%d/stage.tscn" % st) as PackedScene).instantiate()
	root.add_child(sc)
	for i in 5:
		await process_frame
	var b: Node = sc.get_node("Battle")
	if b._intro_i >= 0:
		b.skip_intro()
	if b.tut:
		b.tut.stop(true)                 # 跳過開場教學：只看提示夠不夠
	b.set_process(false)
	b.set_physics_process(false)
	var h: Node = b.hints
	h.set_process(false)
	var won := 0
	var notes := []
	for round_no in range(1, 7):
		b.reset()
		var held := 0.0
		var acc := 0.0
		var shown := {}
		var prep := 0.0
		var real := 0.0
		while real < 240.0 and b.outcome == "":
			real += DT
			h.tick(DT)
			var lv: int = h.level()
			if lv > 0:
				shown["%s%d" % [h._id, lv]] = true
			if lv in [1, 2] and style == "ask":
				h.ask()
			held = held + DT if lv == 3 else 0.0
			if held >= react:
				held = 0.0
				if h.now.has("key"):
					b.cannon_target = b._snap_cannon_target(b._ground(h.now.at))
					b.cannon_fire_req = true
				else:
					b.selected = b.skill_index(String(h.now.item))
					b.cast(b.selected, h.now.at)
			if b.phase == 0:
				prep += DT
				if (h._id == "" and prep > 1.0) or (round_no == 1 and prep > 3.0) or prep > 60.0:
					b.start()
				continue
			if b._cut_t >= 0.0:
				b._end_cut()
			b._tick_cooldowns(DT * Engine.time_scale)
			acc += DT * Engine.time_scale
			while acc >= DT and b.outcome == "":
				acc -= DT
				b._step(DT)
		notes.append("第%d局 %s %.0f秒 提示%s" % [round_no, b.outcome if b.outcome != "" else "沒有結果", real, ",".join(shown.keys())])
		if "--log" in OS.get_cmdline_user_args():
			for e in b.events:
				print("    %.1f %s" % [e.t, e.text])
		if b.outcome == "win":
			won = round_no
			break
		b.defeat_shown = true            # 晚餐畫面（測試裡不用真的播）
		h.tick(DT)
		b.defeat_shown = false
	Engine.time_scale = 1.0
	for n in notes:
		print("  ", n)
	print("HINTS: %s 第%d小關 %s 慢%.1f秒 %s" % ["PASS" if won > 0 else "FAIL", st + 1, style, react, "第 %d 局過關" % won if won > 0 else "6 局都沒過"])
	quit(0 if won > 0 else 1)
