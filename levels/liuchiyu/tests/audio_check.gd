extends SceneTree
## 音效整合驗證：施放、天氣、暫停、重試、勝敗及換關。
## Godot --headless --path . -s res://levels/liuchiyu/tests/audio_check.gd -- --autotest

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(label: String, good: bool) -> void:
	print("[%s] %s" % ["PASS" if good else "FAIL", label])
	if not good:
		failures += 1

func run() -> void:
	Engine.set_meta("stage_id", "liuchiyu/1")
	change_scene_to_file("res://levels/liuchiyu/stage_1/stage.tscn")
	for i in 8:
		await process_frame
	var bt = current_scene.get_node("Battle")
	var audio = bt._chapter_sfx
	check("音效管理器已掛入關卡", audio != null and audio._voices.size() == 8)
	for key in audio.SOUNDS:
		var clip: AudioStreamWAV = audio.SOUNDS[key]
		check("音效資料 " + key, clip.get_length() > 0.1 and clip.data.size() > 100)
	bt.start()
	check("開打提示音", audio._voices.any(func(v): return v.playing and v.stream == audio.SOUNDS.start))
	# 停掉自動打鬥，只用公開道具入口測試聲音；不動玩家存檔。
	bt.set_physics_process(false)
	bt.set_process(false)
	var before: float = bt.bird.hp
	bt.hit_bird(1.0, false, Vector3.ZERO)
	check("受傷音且傷害保持原值", bt.bird.hp == before - 1.0 and audio._voices.any(func(v): return v.playing and v.stream == audio.SOUNDS.hurt))
	var thunder = load("res://levels/liuchiyu/items/thunder_item.gd").new()
	thunder.cast(bt, Vector3(9, 0, 9))
	check("施放閃電發出雷聲", audio._voices.any(func(v): return v.playing and v.stream == audio.SOUNDS.thunder))
	audio.set_weather("wind")
	await create_timer(0.3).timeout
	check("按住風吹持續聲", audio._loops.wind.playing and not audio._loops.rain.playing)
	audio.set_weather("rain")
	await create_timer(0.3).timeout
	check("切換天氣不殘留風聲", audio._loops.rain.playing and not audio._loops.wind.playing)
	audio.set_weather("")
	await create_timer(0.3).timeout
	check("放開停止雨聲", not audio._loops.rain.playing)
	audio.set_weather("wind")
	await create_timer(0.3).timeout
	paused = true
	await process_frame
	await process_frame
	check("暫停時音效也暫停", audio._loops.wind.stream_paused)
	paused = false
	await process_frame
	await process_frame
	check("恢復遊戲時恢復音效", not audio._loops.wind.stream_paused)
	audio.set_plane(true)
	await create_timer(0.3).timeout
	check("飛機引擎循環", audio._loops.plane.playing)
	bt.reset()
	check("重試收掉所有循環和殘音", audio._voices.all(func(v): return not v.playing) and audio._loops.values().all(func(v): return not v.playing))
	bt._end("win")
	check("過關提示音", audio._voices.any(func(v): return v.playing and v.stream == audio.SOUNDS.win))
	bt.reset()
	bt._end("lose")
	check("失敗提示音", audio._voices.any(func(v): return v.playing and v.stream == audio.SOUNDS.lose))
	var old_audio: WeakRef = weakref(audio)
	change_scene_to_file("res://levels/liuchiyu/stage_2/stage.tscn")
	for i in 5:
		await process_frame
	check("換關釋放舊音效播放器", old_audio.get_ref() == null)
	print("AUDIO: %s" % ("ALL PASS" if failures == 0 else "FAILED"))
	quit(failures)
