extends SceneTree
## 霧山楓燃畫面提示的自動檢查（不開視窗，只檢查程式的狀態，看不到實際畫面）：
##   Godot --headless --audio-driver Dummy --path . -s res://levels/liuchiyu/tests/ui_check.gd
## 加上 -- --webui 可一併測試網頁換場時的暫停選單。
## 檢查：
##   - 打贏第一小關的那一刻：「過關」那顆星馬上亮、畫面上方跳出「過關！」
##   - 道具介紹是畫面下方的字幕：開打之後照樣自己一行一行換完，不用按鍵、戰局照常在跑
##   - 第三小關豪王登場：登場後鏡頭固定、四句台詞自己換完，不用按 Enter
##   - 準心指著人變成紅色 ✕；家豪在畫面外面的時候畫面邊上有箭頭
##   - 輸了的提示不會講到「飼料」（這個大關沒有飼料）
## 全部通過印出 LIUCHIYU UI: ALL PASS，結束代碼是 0。

const DT := 1.0 / 60.0

var bt
var fails := 0

func _initialize() -> void:
	_go.call_deferred()

func _check(name: String, ok: bool, detail := "") -> void:
	if not ok:
		fails += 1
	print("[%s] %s %s" % ["PASS" if ok else "FAIL", name, detail])

func _clear_meta() -> void:
	for key in ["liuchiyu_goals", "liuchiyu_stars", "liuchiyu_isle", "liuchiyu_new_item", "liuchiyu_intro_gifts",
			"liuchiyu_night", "liuchiyu_cam", "next_scene"]:
		if Engine.has_meta(key):
			Engine.remove_meta(key)
	Engine.set_meta("stage_id", "")        # 不寫玩家存檔

func _load(n: int) -> void:
	change_scene_to_file("res://levels/liuchiyu/stage_%d/stage.tscn" % n)
	for i in 6:
		await process_frame
	bt = current_scene.get_node("Battle")
	bt.set_physics_process(false)
	bt.set_process(false)
	bt._coach = null        # 道具欄上方的當下提示不用（stage_id 是空的，它記「學會了沒」的名字會不合法、一直印錯誤）
	bt.reset()

func _tick(n := 1) -> void:
	for i in n:
		bt._physics_process(DT)
		bt._process(DT)

class WebInputState extends RefCounted:
	var lost := 0
	var err := 0

func _check_web_entry(n: int) -> void:
	_clear_meta()
	change_scene_to_file("res://levels/liuchiyu/stage_%d/stage.tscn" % n)
	await scene_changed
	bt = current_scene.get_node("Battle")
	var menu = bt.pause_menu
	var browser := WebInputState.new()
	menu._js = browser
	browser.lost += 1
	menu._last_win = DisplayServer.window_get_size() * 2
	for i in 10:
		await process_frame
	_check("第%d關換場時解鎖或縮放不會誤暫停" % n, not menu.is_open and not bt.player.looking)
	if menu.is_open:
		menu.close()
	_key(KEY_P, true)
	_key(KEY_P, false)
	_check("第%d關按 P 可以暫停" % n, menu.is_open)
	_key(KEY_P, true)
	_key(KEY_P, false)
	_check("第%d關再按 P 可以繼續" % n, not menu.is_open)
	bt.start()
	browser.lost += 1
	await process_frame
	await process_frame
	_check("第%d關開打後瀏覽器解鎖仍會暫停" % n, menu.is_open)
	menu.close()

func _go() -> void:
	if "--webui" in OS.get_cmdline_user_args():
		for n in [1, 2, 3]:
			await _check_web_entry(n)
	await _stage1()
	await _stage1_todo()
	await _stage2_gift()
	await _stage3()
	await _tips()
	print("LIUCHIYU UI: %s" % ("ALL PASS" if fails == 0 else "FAILED (%d)" % fails))
	quit(fails)

func _mouse(at: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = at
	ev.pressed = down
	root.push_input(ev, true)

func _click_world(p: Vector3) -> void:
	var at: Vector2 = bt.camera.unproject_position(p)
	_move(at)
	_mouse(at, true)
	_mouse(at, false)

func _move(at: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	root.push_input(ev, true)

func _tab(down: bool) -> void:
	_key(KEY_TAB, down)

func _key(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = down
	root.push_input(ev, true)

func _stage1() -> void:
	_clear_meta()
	await _load(1)
	var vs: Vector2 = bt.get_viewport().get_visible_rect().size
	# 左上角清單的標題跟森林、要塞一樣叫「目標」
	_tick()
	var title = bt._star_rows.get_child(0) if bt._star_rows and bt._star_rows.get_child_count() > 0 else null
	_check("左上角清單的標題是「目標」", title != null and String(title.text) == "目標")
	# 說明卡的鍵：夜晚還沒介紹之前不列右鍵（技能欄旁邊也還沒有那一格）
	_check("夜晚介紹之前說明卡不列右鍵", not _has_key(bt._key_rows(), "右鍵") and not bt._night_shown)
	_check("只有一個神蹟的時候說明卡不列換神蹟的鍵", not _has_key(bt._key_rows(), "1～"))
	# 模擬預熱時掛到鏡頭前的霧氣，確認只縮小預熱的副本。
	var warm := Node3D.new()
	warm.name = "WebPerfWarm"
	bt.camera.add_child(warm)
	var smoke := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.6, 2.6)
	smoke.mesh = quad
	smoke.set_meta(&"warm_key", "P|測試")
	warm.add_child(smoke)
	_check("預熱的煙霧不會變成大方塊，原本粒子大小不變", smoke.mesh.size.x < 0.002 and quad.size.is_equal_approx(Vector2(2.6, 2.6)))
	warm.free()
	# 準備階段：風、夜晚依序播放，不用按鍵
	_tick(30)
	_check("準備階段介紹「風」（字幕）", bt._gift_playing() and bt._gift_row != null and bt._gift_row.visible)
	if bt._gift_playing():
		var card = bt._gift_card
		_check("風的圖示出現在旋轉中的道具卡", card.visible and card.icon.texture == bt.items[0].icon and card.rotation > 0 and card.rotation < TAU)
		var stamp: float = bt._gift.t
		_tab(true)
		_tab(false)
		_tick(10)
		_check("自由查看暫時收起介紹，不消耗動畫時間", not card.visible and bt._gift.t == stamp)
		_tab(true)
		_tab(false)
		bt.world.night = true
		bt._tick_gift(0.5)
		_check("看右鍵提示時暫停道具介紹", not card.visible and bt._gift.t == stamp)
		bt.world.night = false
		_tick()
		_check("返回後繼續播放卡片", card.visible and bt._gift.t > stamp)
	if bt._gift_row:
		var mid: float = bt._gift_row.position.y + bt._gift_row.size.y * 0.5
		_check("道具介紹不蓋住畫面中間", mid > vs.y * 0.7, "（字幕中心在畫面高度的 %.0f%%）" % (mid / vs.y * 100.0))
	var start_x: float = bt._gift_card.position.x
	_tick(155)
	_check("風的卡片飛入左下角道具欄", bt._gift_card.visible and bt._gift_card.position.x < start_x - 20)
	_tick(55)
	_check("第二張卡片顯示夜晚圖示", bt._gift_card.visible and bt._gift_card.icon.texture == bt._night_slot.icon.texture)
	var t := 0.0
	while (bt._gift_playing() or not bt._gift_queue.is_empty()) and t < 15.0:
		_tick()
		t += DT
	_check("準備階段就把風和夜晚講完，不用按鍵", not bt._gift_playing() and bt._gift_queue.is_empty(), "（%.1f 秒）" % t)
	_check("介紹完夜晚那一格露出來、說明卡多一列右鍵", bt._night_shown and _has_key(bt._key_rows(), "右鍵"))
	# 開打之後才輪到夜晚：打得正激烈的時候不講，打贏才講
	_clear_meta()
	await _load(1)
	bt.start()
	t = 0.0
	while t < 12.0 and bt.phase == bt.Phase.RUNNING:
		_tick()
		t += DT
		if bt._gift_playing() and int(bt._gift.i) < 0:
			break
	_check("開打之後夜晚的介紹不會在打架中跳出來", not (bt._gift_playing() and int(bt._gift.i) < 0) and not bt._night_shown, "（看了 %.1f 秒）" % t)
	# 經過視窗輸入流程，測 C、Tab 切換、單擊和重來後的鏡頭。
	bt.reset()
	bt.start()
	var pose: Transform3D = bt.camera.global_transform
	_tab(true)
	_tab(false)
	_check("輕按 Tab 進入自由查看", bt._exploring and bt.player.is_physics_processing() and bt.player.looking)
	bt.player.global_position += Vector3(2, 1, -3)
	_mouse(vs * 0.5, true)
	_mouse(vs * 0.5, false)
	_check("查看時不會誤吹", bt.casts.is_empty())
	_tab(true)
	_tab(false)
	_check("再按 Tab 回到同一個俯視位置", not bt._exploring and not bt.player.looking and bt.camera.global_transform.is_equal_approx(pose))
	_tab(true)
	bt._tab_down_ms = Time.get_ticks_msec() - 500
	_tab(false)
	_check("長按 Tab 放開即返回", not bt._exploring and not bt.player.is_physics_processing())
	var rock: Vector3 = bt._aim_targets()[0].pos + Vector3.UP
	var from: Vector2 = bt.camera.unproject_position(rock)
	_mouse(from, true)
	_tick()
	_check("點下就啟動滾石", bt._rock_rolling and bt.casts.size() == 1)
	_move(bt.camera.unproject_position(bt.world.windmill_pos()))
	_tick(24)
	_check("按著移到別的機關不會再施放", bt.casts.size() == 1 and not bt._mill_blown)
	_mouse(from, false)
	_check("施放時鏡頭不移動", bt.camera.global_transform.is_equal_approx(pose))
	_click_world(bt.world.windmill_pos() + Vector3.UP * 4.0)
	_tick(80)
	_check("單擊風車後放手，葉片仍會自動飛出", bt._mill_gone)
	for follow in [true, false]:
		_key(KEY_C, true)
		_key(KEY_C, false)
		for j in 100:
			bt._hero_view._process(DT)
		_check("C 切換跟拍家豪" if follow else "C 返回全場", bt._hero_view.following == follow and not bt._hero_view.busy and bt.camera.global_transform.is_equal_approx(pose) != follow)
		if follow:
			_check("跟拍時家豪不會擋住準心", bt._aimed_person() != bt.bird and bt._aim_screen() == vs * 0.5)
			_tab(true)
			_tab(false)
			_tab(true)
			_tab(false)
			for j in 100:
				bt._hero_view._process(DT)
			_check("從跟拍進入 Tab 查看後回到家豪身後", bt._hero_view.following and not bt._exploring and not bt._hero_view.busy)
	bt.reset()
	_check("重來恢復全場", not bt.player.is_physics_processing() and bt.camera.global_transform.is_equal_approx(pose))
	# 準心：開打後指著農夫 → 紅色 ✕；指著空地 → 一般的圈
	bt.reset()
	bt.start()
	var f = bt.enemies[0]
	bt._pointer = bt.camera.unproject_position(f.pos + Vector3.UP)
	_tick()
	_check("三位農夫頭上都有紅箭頭", bt._aim_mark.enemy_heads.size() == 3)
	_check("準心指著農夫變成紅色 ✕", bt._aim_mark != null and bt._aim_mark.blocked)
	bt._pointer = vs * 0.1
	_tick()
	_check("準心指著沒有人的地方不是 ✕", bt._aim_mark != null and not bt._aim_mark.blocked)
	# 家豪在畫面外：鏡頭背對他
	var b: Vector3 = bt.bird.pos
	bt._aim_camera(b + Vector3(0.0, 3.0, 4.0), b + Vector3(0.0, 1.0, 14.0))
	_tick()
	_check("鏡頭背後的敵人不顯示紅箭頭", bt._aim_mark.enemy_heads.is_empty())
	_check("家豪在畫面外時邊上有箭頭", bt._aim_mark != null and bt._aim_mark.arrow_on)
	bt._aim_camera(b + Vector3(0.0, 3.0, 8.0), b + Vector3(0.0, 0.5, 0.0))
	_tick()
	_check("看得到家豪時沒有箭頭", bt._aim_mark != null and not bt._aim_mark.arrow_on)
	# 偷襲：被偷襲的人頭上跳漫畫字（共用的 2D 爆炸框，scripts/ui/comic_pop.gd），底下不再一行小字。
	# 漫畫字自己照真的畫面時間淡掉；前面一口氣跑的那十幾秒戰局跳出來的字，先等它們收掉
	await create_timer(1.6).timeout
	bt._sneak(bt.enemies[1])
	var pop = _pop_of("偷襲！")
	_check("偷襲的時候跳「偷襲！」漫畫字（2D 爆炸框）", pop != null and pop.c is Control and pop.c.get_parent() is CanvasLayer and pop.who == bt.enemies[1])
	_check("「偷襲！」不再是底下的小字", bt._note_label == null or not bt._note_label.visible or bt._note_label.text != "偷襲！")
	bt._sneak(bt.enemies[1])
	var same := 0
	for e3 in bt._pops:
		if is_instance_valid(e3.c) and e3.text == "偷襲！":
			same += 1
	_check("同一個人頭上同一個字不會疊兩個", same == 1)
	await create_timer(1.6).timeout        # 漫畫字自己算時間（真的畫面時間），等它淡掉
	_check("漫畫字過一下就收掉", _pop_of("偷襲！") == null)
	# 對話框：家豪在畫面下半部、在對話框那一段的時候，對話框移到上面
	var bp: Vector3 = bt.bird.pos
	bt._aim_camera(bp + Vector3(0.0, 3.0, 8.0), bp + Vector3(0.0, 4.5, 0.0))        # 往家豪上面看：他在畫面下方
	var hs: Vector2 = bt.camera.unproject_position(bp + Vector3(0.0, 1.3, 0.0))
	bt._dlg_hold = 0.0
	_tick()
	_check("家豪在畫面下方時對話框移到上面", hs.y > vs.y * bt.DLG_LOW and bt._dlg_top and bt._dialog.anchor_top == 0.0, "（家豪的頭在畫面高度的 %.0f%%）" % (hs.y / vs.y * 100.0))
	bt._aim_camera(bp + Vector3(0.0, 8.0, 7.0), bp + Vector3(0.0, -2.0, 0.0))       # 往家豪下面看：他在畫面上方
	_tick(int((bt.DLG_HOLD + 0.1) / DT))
	_check("家豪回到畫面上方時對話框移回下面", not bt._dlg_top and bt._dialog.anchor_top == 1.0)
	# 開打中：擋在鏡頭前面很近的那一棵樹先藏起來，不擋了再放回去
	var w0 = bt.world
	var tree = null
	for k in w0._occ:
		for o in w0._occ[k]:
			if int(o[4]) >= 0 and int(o[4]) < w0.ROCK_ID and float(o[1]) < 1.5 and float(o[3]) - float(o[2]) > 5.0:
				tree = o
				break
		if tree != null:
			break
	if tree != null:
		var tc: Vector2 = tree[0]
		var away2 := (tc - Vector2(bp.x, bp.z)).normalized()
		var cam_at := Vector3(tc.x + away2.x * 3.0, float(tree[2]) + 2.0, tc.y + away2.y * 3.0)
		bt._aim_camera(cam_at, bp + Vector3(0.0, 0.6, 0.0))
		bt._hide_t = 0.0
		bt._tick_hide_near(DT)
		# （沒有畫面的時候 MultiMesh 的資料讀不回來，所以只看它記的「藏了哪幾個」，看不到真的縮成一點）
		var hid: Array = w0.hidden_occluders()
		_check("開打中，擋在鏡頭前面最近的那棵樹藏起來", not hid.is_empty() and int(hid[0]) == int(tree[4]), "（藏了 %s）" % str(hid))
		bt._aim_camera(bp + Vector3(0.0, 9.0, 0.5), bp)
		bt._hide_t = 0.0
		bt._tick_hide_near(DT)
		_check("不擋了就放回去", w0.hidden_occluders().is_empty())
	# 星星：第一小關的第二顆是「用沙子讓農夫看不見」，跟過關分開
	_check("第一小關第二顆星是用神蹟做到的事", String(bt._stage_goals()[1][0]) == "用沙子讓農夫看不見" and not bt._stage_goals()[1][1])
	# 沙子：一陣沙吹到三個人，台詞只說一次；「看不見！」也只跳一個（同一個字不重複）
	bt.reset()
	bt.start()
	_tick()
	var said := 0
	for e in bt.enemies:
		if bt._dialog:
			bt._dialog.text = ""
		bt.on_blinded(e)
		if bt._dialog and bt._dialog.text != "":
			said += 1
	var blind_pops := 0
	for e2 in bt._pops:
		if is_instance_valid(e2.c) and e2.text == "看不見！":
			blind_pops += 1
	_check("一陣沙吹到好幾個人，台詞只說一次", said == 1, "（說了 %d 次）" % said)
	# 第 5 輪評審之後：同一個字畫面上只留一個（scripts/ui/comic_pop.gd），三個人一起中招只跳一次「看不見！」
	_check("被沙子吹到時跳一個「看不見！」（同一個字不重複）", blind_pops == 1, "（%d 個）" % blind_pops)
	var blind = _pop_of("看不見！")
	bt.pop_word("偷襲！", bt.enemies[0])
	var sneak = _pop_of("偷襲！")
	if blind != null and sneak != null:
		var first: Rect2 = blind.c.get_global_rect()
		var second: Rect2 = sneak.c.get_global_rect()
		_check("戰鬥提示保持小尺寸，兩個同時出現也不重疊", blind.c.visible and sneak.c.visible and first.size.y <= 45 and second.size.y <= 45 and not first.intersects(second))
		var clear := true
		for unit in bt.all_fighters():
			var torso: Vector2 = bt.camera.unproject_position(unit.pos + Vector3.UP)
			if first.has_point(torso) or second.has_point(torso):
				clear = false
		_check("看不見和偷襲兩個提示都避開人物", clear)
	else:
		_check("看不見和偷襲可以同時顯示", false)
	_check("沙子吹到農夫就拿到第二顆星（跟過關分開）", bt.goal_done(1, "feat") and not bt.goal_done(1, "clear") and bt._stage_goals()[1][1])
	_tick(int((bt.SAND_SAY_GAP + 0.2) / DT))
	var first_line: String = bt.SAND_LINES[0]
	bt._dialog.text = ""
	bt.on_blinded(bt.enemies[0])
	_check("隔一陣子再吹到，換一種說法", bt._dialog.text != "" and not bt._dialog.text.ends_with(first_line), "（%s）" % bt._dialog.text)
	# 沙：少少幾十道細長、深一點的沙流，順著飛的方向拉長
	bt._sand_burst(bt._sand[0])
	var ps: CPUParticles3D = null
	for c in bt.fx_root.get_children():
		if c is CPUParticles3D and c.mesh == bt._sand_mesh:
			ps = c
	var bm := bt._sand_mesh as BoxMesh
	_check("沙是少量、細長、順著飛的方向的沙流", ps != null and ps.amount <= 60 and bm != null and bm.size.y >= bm.size.x * 8.0 and ps.particle_flag_align_y)
	_check("沙的顏色看得出來（不是淡到看不見的白）", ps != null and ps.color_ramp.get_color(0).a >= 0.8 and ps.color_ramp.get_color(0).v < 0.8)
	# 擋視線：一棵樹正中間穿過去要算擋住；從家豪正上方往下看不算
	var w = bt.world
	var occ = null
	for k in w._occ:
		for o in w._occ[k]:
			if float(o[3]) - float(o[2]) > 4.0 and float(o[1]) < 1.5:
				occ = o
				break
		if occ != null:
			break
	if occ != null:
		var c2: Vector2 = occ[0]
		var y: float = (float(occ[2]) + float(occ[3])) * 0.5
		_check("視線穿過樹幹算擋住", w.view_blocked(Vector3(c2.x - 5.0, y, c2.y), Vector3(c2.x + 5.0, y, c2.y)))
	_check("從家豪正上方看不算擋住", not w.view_blocked(bt.bird.pos + Vector3(0, 9, 0.5), bt.bird.pos + Vector3(0, 0.6, 0)))
	# 打贏：所有農夫倒下的那一刻
	bt.reset()
	bt.start()
	_tick(5)
	for e in bt.enemies:
		e.hp = 0.0
		e.set_state("dead")
	_tick(2)
	_check("第一小關打贏了", bt._won())
	_check("打贏的那一刻「過關」星星就亮", bt.goal_done(1, "clear") and bt._stage_goals()[0][1])
	_check("打贏的那一刻跳出「過關！」", bt._win_layer != null and bt._win_layer.visible)
	_tick(int((bt.WIN_BANNER_TIME + 0.3) / DT))
	_check("「過關！」幾秒後自己收掉", bt._win_layer != null and not bt._win_layer.visible)
	_check("第一小關的「過關」只有一個（沒有共用的結算卡）", not bt._summary_panel.visible)
	_check("打贏之後才介紹夜晚", bt._night_shown)
	await create_timer(1.3).timeout        # 雷的烏雲是用計時器收掉的：等它收完再換場景

func _has_key(rows: Array, key: String) -> bool:
	for r in rows:
		if String(r[0]).begins_with(key):
			return true
	return false

func _pop_of(text: String):
	for e in bt._pops:
		if is_instance_valid(e.c) and e.text == text:
			return e
	return null

## 第二小關一進來介紹「雷」：字幕講到一半按 Enter 就是開打（以前 Enter 會被拿去跳過介紹卡）
func _stage2_gift() -> void:
	_clear_meta()
	Engine.set_meta("liuchiyu_new_item", "thunder")
	await _load(2)
	_tick(10)
	_check("第二關的農夫和兩位守門員都有紅箭頭", bt._aim_mark.enemy_heads.size() == 5)
	_check("第二小關介紹新的神蹟「雷」", bt._gift_playing() and bt._gift_name != null and bt._gift_name.text == "新的神蹟：雷")
	_check("雷的卡片有圖示", bt._gift_card != null and bt._gift_card.visible and bt._gift_card.icon.texture == bt.items[0].icon)
	var ev := InputEventAction.new()
	ev.action = "battle_start"
	ev.pressed = true
	for k in 12:
		bt._entry._process(0.1)       # 剛進關 1 秒內的 Enter 不算（entry_help.gd），先過了再按
	bt._input(ev)
	bt._unhandled_input(ev)
	_check("介紹中按 Enter 直接開打", bt.phase == bt.Phase.RUNNING)
	_tick(10)
	_check("開打後介紹照樣講完（不停住）", bt._gift_playing() and bt.time > 0.1)

	# 前景枯樹不能搶走後排樹幹及水灘的落雷。
	for i in bt._trees.size():
		var trunk: Vector3 = bt._trees[i].pos + Vector3.UP * 3.0
		_move(bt.camera.unproject_position(trunk))
		_check("點中第 %d 棵樹幹" % (i + 1), bt.flat_dist(bt._aim_p(), trunk) < 0.1)
	for pool in bt.world.zone_pools(2):
		_move(bt.camera.unproject_position(pool.center))
		_check("點中水灘 %s" % pool.center, bt.flat_dist(bt._aim_p(), pool.center) < 0.1)
	var wind_slot: Vector2 = bt._hotbar.global_position + Vector2(128, 44)
	_mouse(wind_slot, true)
	_mouse(wind_slot, false)
	_check("點選道具格切換到風，不會誤放雷", bt._held_id() == "wind" and bt.casts.is_empty())

	bt.select_skill(bt.skill_index("thunder"))
	var tree: Vector3 = bt._trees[bt.BRIDGE_TREE].pos + Vector3.UP * 3.0
	_click_world(tree)
	_tick(15)
	bt.select_skill(bt.skill_index("wind"))
	_click_world(tree)
	_check("雷、風各點一次海岸的樹就搭橋", bt._trees[bt.BRIDGE_TREE].bridge)

func _stage3() -> void:
	_clear_meta()
	await _load(3)
	bt.start()
	var top: Vector3 = bt.world.volcano_top()
	bt.select_skill(bt.skill_index("thunder"))
	_click_world(top)
	_tick(50)
	bt.select_skill(bt.skill_index("wind"))
	_click_world(top)
	_check("雷、風各點一次火山口，岩漿球自動飛向敵人", not bt._bombs.is_empty() and bt._bombs[0].has("target"))
	bt.reset()
	var pose: Transform3D = bt.camera.global_transform
	bt.start()
	for e in bt.enemies:
		if e.kind != "knight":
			e.hp = 0.0
			e.set_state("dead")
	var knight = null
	for e in bt.enemies:
		if e.kind == "knight":
			knight = e
	var t := 0.0
	while not knight.data.get("landed", false) and t < 10.0:
		_tick()
		t += DT
	_check("農夫倒下後只剩豪王的紅箭頭", bt._aim_mark.enemy_heads.size() == 1)
	_check("豪王從飛機上跳下來", knight.data.get("landed", false), "（%.1f 秒）" % t)
	var landed_t := t
	var cut_end := -1.0
	var moved := 0.0                       # 特寫結束到台詞說完之間，豪王走了多遠
	var last: Vector3 = knight.pos
	while t < landed_t + 12.0 and bt.phase == bt.Phase.RUNNING:
		_tick()
		t += DT
		if cut_end < 0.0 and bt._boss_cut < 0.0:
			cut_end = t - landed_t
		if cut_end >= 0.0:
			moved += bt.flat_dist(knight.pos, last)
		last = knight.pos
		if bt._boss_line >= bt.BOSS_LINES.size() and not bt._boss_talking():
			break
	_check("豪王登場後保持俯視", pose.is_equal_approx(bt.camera.global_transform))
	_check("豪王登場緩衝時間結束", cut_end >= 0.0 and cut_end <= bt.BOSS_CUT_TIME + 0.2, "（%.1f 秒）" % cut_end)
	_check("四句台詞不用按 Enter 自己說完", bt._boss_line >= bt.BOSS_LINES.size() and not bt._boss_talking(), "（%.1f 秒）" % (t - landed_t))
	_check("台詞還在說的時候戰局照常在跑（豪王會走過來）", moved > 1.0, "（走了 %.1f 公尺）" % moved)
	# 豪王的臉：對話框、右上角敵人欄都是頭盔騎士（不是草帽農夫、不是共用的高帽老闆）
	_check("豪王有自己的頭像", knight.portrait != null and knight.portrait != bt._make_farmer_portrait())
	var face_ok := false
	for row in bt._enemy_rows:
		if row.fighter == knight:
			face_ok = row.face.portrait == knight.portrait
	_check("右上角敵人欄的豪王是頭盔騎士", face_ok)
	bt._sand_said_t = -100.0
	bt.on_blinded(knight)
	_check("豪王被沙子吹到說自己的台詞", bt._dialog.portrait == knight.portrait and bt._dialog.text.contains("頭盔"), "（%s）" % bt._dialog.text)
	# 第三小關的第二顆星：用沙子讓豪王看不見；他會站著不動
	_check("豪王被沙子吹到就拿到第二顆星", bt.goal_done(3, "feat") and String(bt._stage_goals()[1][0]) == "用沙子讓豪王看不見")
	var kp: Vector3 = knight.pos
	knight.data["blind_t"] = 2.0
	_tick(30)
	_check("看不見的豪王站著不動、不打人", bt.flat_dist(knight.pos, kp) < 0.05 and knight.state == "blind")
	_tick(int(2.0 / DT))
	_check("豪王的眼睛會好（頭上的紅葉子不會一直轉）", knight.data.get("blind_t", 0.0) <= 0.0 and knight.state != "blind")
	# 最後一關：打贏之後才拿到星星，過關卡要重做（第三顆星要亮）
	knight.hp = 0.0
	knight.set_state("dead")
	_tick(2)
	_check("第三小關打贏了", bt._won())
	var before = bt._win_paper
	var stars_before: Array = bt._result_stars()
	bt._collect_star(false)
	_tick()
	var stars_after: Array = bt._result_stars()
	_check("拿到星星之後過關卡重做、第三顆星亮", not stars_before[2].got and stars_after[2].got and bt._win_paper != before and bt._summary_panel.visible)
	await _stage3_fetch()

## 最後一關打贏的時候家豪要去拿星星（石頭路已經接好）：這段時間不出過關卡、按 Enter 不會離開，拿到之後才出卡片
func _stage3_fetch() -> void:
	_clear_meta()
	await _load(3)
	bt.start()
	_tick()
	bt._bridge.clear()
	bt._bridge.append(bt.ground(bt.bird.pos))
	bt._bridge.append(bt.ground(bt._lake_center()))
	for e in bt.enemies:
		e.hp = 0.0
		e.set_state("dead")
	_tick(2)
	_check("最後一關打贏、家豪去拿星星的時候先不出過關卡", bt._won() and not bt._summary_panel.visible and bt._card_wait)
	var ev := InputEventAction.new()
	ev.action = "battle_start"
	ev.pressed = true
	bt._unhandled_input(ev)
	_check("這時候按 Enter 不會離開", bt.is_inside_tree() and bt._won())
	var t := 0.0
	while not bt._summary_panel.visible and t < 20.0:
		_tick()
		t += DT
	_check("拿到星星（小特寫播完）之後才出過關卡，第三顆星亮", bt._summary_panel.visible and bt._star_done and bt._result_stars()[2].got, "（等了 %.1f 秒）" % t)
	await create_timer(1.3).timeout

func _tips() -> void:
	for n in [1, 2, 3]:
		_clear_meta()
		await _load(n)
		var tip: String = bt._defeat_tip()
		_check("第%d小關輸了的提示不講飼料" % n, not tip.contains("飼料") and tip != "", "（%s）" % tip)

## 第一小關打贏之後：吹倒枯樹才會往下走，做到之前紙條和箭頭要一直在
func _stage1_todo() -> void:
	_clear_meta()
	await _load(1)
	bt.start()
	for e in bt.enemies:
		e.hp = 0.0
		e.set_state("dead")
	_tick(int(20.0 / DT))
	bt._tick_next_slip()
	_check("打贏 20 秒後還看得到「吹倒枯樹」的紙條和箭頭", bt._next_slip != null and bt._next_slip.visible and bt._tree_mark.visible)
	_click_world(bt.world.dead_tree_pos() + Vector3.UP * 2.0)
	bt._tick_next_slip()
	_check("樹倒了就收掉", bt._next_slip != null and not bt._next_slip.visible and not bt._tree_mark.visible)
