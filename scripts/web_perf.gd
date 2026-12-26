extends Node
## 效能小幫手（所有場景共用，不是 autoload）
##
## 主場景（scenes/intro.tscn）一開始就呼叫 `WebPerf.install(get_tree())`，
## 它把自己掛在 root 底下（不是場景的一部分），換場景時不會被刪掉。選關地圖、關卡、暫停選單也會再呼叫一次，只會裝一份。
## 別的腳本要找它：`WebPerf.find(get_tree())`（可能還沒裝好，會是 null）。
##
## 做的事：
## 1. 換場景不再重編著色器（所有平台）：Compatibility 渲染器（網頁版）第一次畫某種材質要先編著色器，
##    舊場景一拿掉，材質和著色器被釋放，編好的結果也跟著丟掉，下一次進來又要從頭編——
##    這就是「轉場很卡」「按回地圖好像沒反應」的主因。這裡把「每一種」著色器留一份：
##    - ShaderMaterial：同一段著色器程式碼只留一個 Shader。之後又 new 出內容一樣的 Shader，就把材質換成留著的那一個
##      （已經編好了）。.gdshader 檔一直被留著，load() 也會直接拿到同一個。
##    - StandardMaterial3D 這類內建材質：引擎照「設定組合」共用著色器，每一種組合留一個材質，那種著色器就不會被丟掉。
##    只留每一種一份（整個遊戲幾百種），不是每個材質都留，記憶體不會一直長。
##    剛進樹的節點先排隊，這一幀最後（畫之前）才一起看：很多腳本是 add_child 之後才設材質。
## 2. 網頁版、高解析度螢幕（Retina、Windows 放大 150%）：3D 用「螢幕像素 ÷ 縮放倍率」的解析度畫
##    （跟一般螢幕一樣多的像素），介面和文字照樣用全解析度，所以字還是清楚的。原本要畫 4 倍的像素。
##    網頁版另外：太陽影子切片 4 → 2、點光源和聚光燈不開影子（Compatibility 渲染器每個有影子的燈都要多畫一輪）。
## 3. 畫質（所有平台）：玩家在選單裡選（主島按 P 的選單、戰局暫停選單的「畫質」，按 Q 輪流換），或交給「自動」：
##      最高：跟下載版一樣（只有網頁版有這一級）：3D 用螢幕的全解析度、太陽影子 4 切片 4096、點光源和聚光燈也有影子、
##            4 倍反鋸齒（MSAA）。最吃效能，「自動」不會選它
##      高：網頁版照第 2 點；電腦版就是原本的樣子
##      中：不畫影子（繪製次數大約少一半）
##      低：不畫影子、3D 解析度 75%、關掉光暈（glow）和反鋸齒
## 4. 「自動」（預設）：照這台電腦的效能在「高／中／低」裡挑，邊玩邊調：
##    - 一開始先看顯示卡和 CPU 猜一個（手機、軟體繪圖 → 低；Intel 內顯 → 中；獨立顯卡、Apple M 系列 → 高；
##      看不出來就看 CPU 核心數）。之後開遊戲直接用上次調好的等級。
##    - 邊玩邊看 FPS（每秒算一次）：連續 4 秒低於 40 → 降一級；降了之後真的變順，就記住「這台電腦跑不動那一級」，
##      以後不會再自動升回去。降了也沒有變順（瓶頸不在畫面，或瀏覽器省電模式把 FPS 鎖在 30）→ 退回原本的等級，
##      這次開遊戲不再自動調。連續 20 秒都很順（≥55 FPS）→ 試著升一級（不會超過記住的那一級）。
##    - 開場、換場景後的前 4 秒、卡一下的那一秒（載入、編著色器）不算；電腦版視窗不在最前面的時候也不算。
##    設定存在 user://settings.cfg 的 [graphics]：quality（auto／ultra／high／mid／low）、auto_lv（自動現在用哪一級）、
##    auto_cap（自動最高只能到哪一級）。等級的數字：0 最高、1 高、2 中、3 低。
##
## 5. 預熱（所有平台，無頭模式除外）：換場景時把「這個場景之後才會出現的材質」先畫一次，見下面「5. 預熱」那一段。
##    開機那一次，網頁的載入畫面等預熱做完才收（標題畫面一出來就是順的）。
## 6. 網頁版：開機時把「整個遊戲的著色器清單」交給網頁，讓瀏覽器在背景平行先編好，見下面「6. 著色器清單」那一段。
##    網頁版另外照畫質限制畫布解析度（縮放倍率最多：高 2、中 1.5、低 1 倍，見 _update_dpr_cap）。
## 7. 按 F4：畫面左上角顯示效能數字（FPS、最慢一格、繪製次數、畫質、顯示卡），給測試的人截圖回報，再按一次收起來。
##    其他腳本想看現在的畫質等級：WebPerf.level(get_tree())（0 最高～3 低；還沒裝好當作「高」）。
## 8. 網頁版：瀏覽器把遊戲畫面收走（WebGL context lost）時，「自動」畫質降一級存起來，見下面第 8 段。
##
## 測試用參數（放在 `--` 後面）：--perf-web（桌面版也套用網頁版的設定）、--perf-keep=0（不留著色器）、--perf-warm=0（不預熱）、
##   --perf-low=0／1／2／3（直接用這一級畫質：0 最高、1 高、2 中、3 低，不自動調、不存檔）、--perf-pack=0（不交著色器清單）

const NODE_NAME := "WebPerf"
const SCRIPT_PATH := "res://scripts/web_perf.gd"
const SETTINGS_PATH := "user://settings.cfg"

const QUALITIES := ["auto", "ultra", "high", "mid", "low"]   # 選單裡輪流切換的順序（電腦版沒有 ultra）
const LEVEL_NAMES := ["最高", "高", "中", "低"]                 # 等級 0～3
const AUTO_BEST := 1       # 「自動」最多到「高」
const AUTO_WORST := 3
const LOW_SCALE := 0.75    # 「低」的 3D 解析度
const OFF_META := &"webperf_off"   # 燈和環境上的記號：這是畫質設定關掉的，調回來時要再打開

var web := false
var keep_shaders := true
var quality := "auto"      # 玩家選的：auto／ultra／high／mid／low
var low := 1               # 現在用的等級：0 最高、1 高、2 中、3 低
var hint := -1             # 「自動」照硬體猜的等級（還沒猜是 -1）
var gpu_name := ""         # 顯示卡名稱（猜等級時順便記下來，測試和除錯用）

const SLOW_FPS := 40.0     # 低於這個 FPS 算「慢」
const SLOW_FOR := 4        # 連續慢了幾秒才降
const FAST_FPS := 55.0     # 高於這個 FPS 算「很順」
const FAST_FOR := 20       # 連續順了幾秒才試著升
const STALL := 0.3         # 這一秒裡有一格超過這麼久：算「卡一下」（載入、編著色器），這一秒不算
const SETTLE := 4.0        # 換場景、換畫質後先等幾秒才開始算
const MAX_KEEP := 1500     # 保險：最多留這麼多份（正常整個遊戲只有幾百種）

var _forced := false       # 用 --perf-low 指定了等級
var _headless := false
var _auto_level := -1      # 存檔裡「自動」上次用的等級（沒有是 -1）
var _floor := AUTO_BEST    # 「自動」最高只能到哪一級（試過跑不動的那一級的下一級）
var _stuck := false        # 降了也沒有變順：這次開遊戲不再自動調
var _scene: Node = null
var _dpr_t := 0.0
var _last_us := 0          # 上一格的時間（微秒）：FPS 用真的時間算
var _settle := SETTLE
var _win_t := 0.0          # 這一秒已經過了多久
var _win_n := 0            # 這一秒畫了幾格
var _win_worst := 0.0      # 這一秒最久的一格
var _win_dts := PackedFloat32Array()   # 這一秒每一格花的時間（FPS 用中位數算，偶爾卡一下的幾格不會拉低）
var _slow_n := 0           # 連續慢了幾秒
var _fast_n := 0           # 連續順了幾秒
var _fps_hist: Array = []  # 最近幾秒的 FPS（不含卡一下的那幾秒）
var _check := {}           # 剛降一級：{before 降之前的 FPS, level 降之前的等級, floor 降之前的上限}，看降了有沒有變順
var _scale_key := -1.0     # 上次設的 3D 解析度（一樣就不重設）
var _scale_touched := false
var _msaa_touched := false
var _msaa_was := Viewport.MSAA_DISABLED
var _msaa_default := -1    # 一開始的反鋸齒（專案設定，網頁版是關的）
var _atlas := 0            # 網頁版現在的太陽影子貼圖大小（0＝沒動過）

var warm := true           # 換場景時預熱（--perf-warm=0 關掉）
var _warm_wait := -1       # 換場景後再等幾格才開始預熱（-1＝這個場景已經處理過）
var _warm_tries := 0       # 等鏡頭出現最多等幾格
var _warm_queue: Array = []   # 還沒放上去的預熱物件（一格放一批）
var _warm_live: Array = []    # 已經放上去的：[節點, 再畫幾格就收]
var _warm_cam: Camera3D = null
var _warm_on := false         # 正在預熱（鏡頭找到了、東西還沒放完或還沒收）
var _warm_light: Light3D = null
var _warm_total := 0          # 這個場景的預熱一共幾個（載入畫面報進度用）

var _shaders := {}         # 著色器程式碼的 hash -> 留著的 Shader
var _base := {}            # 內建材質的設定組合 -> 留著的材質
var _other: Array = []     # 其他有檔案的材質（粒子材質等）留一份
var _other_keys := {}
var _known := {}           # 這個場景已經看過的材質（instance id）
var _pending: Array = []   # 剛進樹、等這一幀最後一起看的節點
var _flush_queued := false
var _scene_id := 0

## 裝上（重複呼叫沒關係）
static func install(tree: SceneTree) -> void:
	if tree == null or tree.root.has_node(NODE_NAME) or tree.has_meta(&"webperf_pending"):
		return
	tree.set_meta(&"webperf_pending", true)   # 同一幀裡又呼叫一次（還沒真的加進去）：不要裝兩份
	var n := Node.new()
	n.set_script(load(SCRIPT_PATH))
	n.name = NODE_NAME
	tree.root.add_child.call_deferred(n)

## 網頁版的載入畫面（assets/web/loading_shell.html）：引擎啟動之後還蓋在遊戲上面，
## 等遊戲把第一個畫面蓋好（選關地圖蓋完、標題畫面畫出來）叫 shell_ready() 才淡出。
## 中間選關地圖分好幾格蓋（level_select.gd 的 _breathe），網頁不會整段卡住，載入畫面的動畫照常動，Chrome 也不會跳「頁面沒有回應」。
static var _shell_up := true

## 載入畫面還蓋著嗎（只有網頁版、開機那一段是 true）
static func shell_up() -> bool:
	return _shell_up and OS.has_feature("web")

## 載入畫面上的進度（地圖蓋到第幾塊）
static func shell_progress(done: int, total: int) -> void:
	if shell_up():
		JavaScriptBridge.eval("window.jiahaoBuild && window.jiahaoBuild(%d, %d)" % [done, total])

## 第一個畫面好了：叫載入畫面淡出（之後再叫也沒事）。
## 預熱（第 5 點）還在做的話先不淡出，等它做完再收：預熱那幾格在編著色器、很頓，藏在載入畫面後面，
## 標題畫面一出來就是順的（不然玩家一進來的第一眼就在卡）。
static func shell_ready() -> void:
	if not shell_up():
		return
	var wp = find(Engine.get_main_loop() as SceneTree)
	if wp != null and wp.warm:
		if not wp._shell_hold:
			wp._shell_hold = true
			wp._shell_t = 0.0
			wp._shell_after = SHELL_AFTER_FRAMES
		return
	_shell_close()

static func _shell_close() -> void:
	if shell_up():
		_shell_up = false
		JavaScriptBridge.eval("window.jiahaoGameReady && window.jiahaoGameReady()")

const SHELL_MAX_WAIT := 25.0      # 預熱再久也只等這麼久（保險）
const SHELL_AFTER_FRAMES := 3     # 預熱做完再多畫幾格（剛拿掉預熱物件那一格）才收
var _shell_hold := false
var _shell_t := 0.0
var _shell_after := 0

## 載入畫面在等預熱：做完（或等太久）就收掉，等的時候在載入畫面上報進度
func _shell_tick(dt: float) -> void:
	if not _shell_hold:
		return
	_shell_t += dt
	if warming() and _shell_t < SHELL_MAX_WAIT:
		var total := _warm_total
		if total > 0:
			JavaScriptBridge.eval("window.jiahaoWarm && window.jiahaoWarm(%d, %d)" % [total - _warm_queue.size(), total])
		return
	_shell_after -= 1
	if _shell_after > 0 and _shell_t < SHELL_MAX_WAIT:
		return
	_shell_hold = false
	_shell_close()

## 先不要看 FPS（開機分格蓋地圖、合成音效這類故意卡一下的時候）：不然會被當成這台電腦跑不動而降畫質
func hold_watch() -> void:
	_settle = maxf(_settle, SETTLE)
	_reset_watch()

## 現在的畫質等級（0 最高、1 高、2 中、3 低）。還沒裝好當作「高」
static func level(tree: SceneTree) -> int:
	var wp = find(tree)
	return int(wp.low) if wp != null else 1

## 找到裝好的那一個（還沒裝好是 null）
static func find(tree: SceneTree) -> Node:
	if tree == null:
		return null
	return tree.root.get_node_or_null(NODE_NAME)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100000      # 在場景的 _process 之後才跑（_hold_suns 要蓋過場景自己設的影子距離）
	if get_tree().has_meta(&"webperf_pending"):
		get_tree().remove_meta(&"webperf_pending")
	var args := OS.get_cmdline_user_args()
	web = OS.has_feature("web") or "--perf-web" in args
	keep_shaders = not "--perf-keep=0" in args
	_headless = DisplayServer.get_name() == "headless"
	warm = not "--perf-warm=0" in args and not _headless
	_load_settings()
	for a in args:
		if a.begins_with("--perf-low="):
			low = clampi(int(a.substr(11)), 0, 3)
			_forced = true
	print("WebPerf: 畫質 %s（顯示卡：%s）" % [quality_label(), gpu_name if gpu_name != "" else "?"])
	_send_shader_pack()
	_hook_context_lost()
	get_tree().node_added.connect(_on_node_added)
	# 裝上之前就已經在樹裡的東西也看一次（例如直接從關卡場景開始跑）
	for n in get_tree().root.find_children("*", "", true, false):
		_on_node_added(n)
	_apply()

func _process(_dt: float) -> void:
	# 用真的經過的時間，不用 _process 的 dt：dt 會被 Engine.time_scale 放大縮小
	# （按住 F 快轉 3 倍時 dt 也大 3 倍，FPS 會被算成只剩三分之一 → 誤以為跑不動而降畫質、卡一下）
	var now_us := Time.get_ticks_usec()
	var dt := clampf((now_us - _last_us) / 1e6, 0.0, 5.0) if _last_us > 0 else 0.0
	_last_us = now_us
	var cur := get_tree().current_scene
	if cur != _scene:
		_scene = cur
		_settle = SETTLE
		_reset_watch()
		_fps_hist.clear()
		_warm_stop()
		_warm_wait = 2           # 新場景的 _ready 跑完、鏡頭設好之後才放
		_warm_tries = 0
		if cur != null:
			_want_shaders(cur.scene_file_path)
	_warm_tick()
	_shell_tick(dt)
	_stats_tick(dt)
	if _settle > 0.0:
		_settle -= dt
		if _settle <= 0.0:
			_apply()              # 場景自己在 _ready 之後才打開的影子、光暈，再照畫質調一次
	else:
		_watch_fps(dt)
	_hold_suns()
	# 視窗搬到另一個螢幕、瀏覽器縮放改變時，縮放倍率會變
	_dpr_t -= dt
	if _dpr_t <= 0.0:
		_dpr_t = 1.0
		_update_scale()

## 有些場景每一格自己設太陽影子的距離（選關地圖拉近拉遠）：記下它要的距離（調回來時用），再縮回去。
## 這個節點的 process_priority 很大，在場景的 _process 之後才跑，所以畫面上用的是縮短的。
func _hold_suns() -> void:
	for i in range(_suns.size() - 1, -1, -1):
		var d = _suns[i]
		if not is_instance_valid(d) or not (d as DirectionalLight3D).has_meta(SUN_DIST_META):
			_suns.remove_at(i)
			continue
		var sd := d as DirectionalLight3D
		if not is_equal_approx(sd.directional_shadow_max_distance, float(sd.get_meta(SUN_SET_META, -1.0))):
			sd.set_meta(SUN_DIST_META, sd.directional_shadow_max_distance)   # 場景自己改了距離：記下它要的
			_apply_sun(sd)

## 這一級畫質要不要管太陽影子的距離（_sun_dist）
func _sun_managed() -> bool:
	return low >= 2 or (web and low == 1)

## 場景要畫到 want 公尺，這一級畫質實際畫到哪裡：
## 中、低：0.5 公尺（等於不畫影子，但不用關 shadow_enabled，見 _tune_light）。
## 網頁版「高」：場景設得很遠（超過 SUN_WEB_LONG，選關地圖、農莊、標題畫面設 90～幾百公尺）才縮到 SUN_WEB_HIGH。
##   Compatibility 渲染器裡，在太陽影子範圍內的每個東西都要多畫好幾次（影子兩個切片各一次、再加一次「有影子的太陽」的打光），
##   整張地圖的每棵樹、每個箱子都多畫三次（農莊 2160 → 不畫影子 1035 次）。只畫近的：家豪和身邊的東西照樣有影子。
##   關卡（arena_world 照場地大小設 45～80 公尺，整個場地都要有影子）、劇情不動。
## 最高、電腦版的高：照場景自己設的。
func _sun_dist(want: float) -> float:
	if low >= 2:
		return minf(want, SUN_OFF_DIST)
	if web and low == 1 and want > SUN_WEB_LONG:
		return SUN_WEB_HIGH
	return want

func _apply_sun(d: DirectionalLight3D) -> void:
	var v := _sun_dist(float(d.get_meta(SUN_DIST_META)))
	d.directional_shadow_max_distance = v
	d.set_meta(SUN_SET_META, v)
	_sun_casters(d, low >= 2)

## 中、低：太陽的影子縮到半公尺還不夠——引擎照樣把影子那一輪畫一遍（關卡裡的三角形多一倍：霧山 2 703k → 344k、
## 森林 2 406k → 194k）。所以也把「誰會投影子」（shadow_caster_mask）設成沒有：那一輪什麼都不用畫。
## 跟縮距離一樣，著色器不用換、不用重編（shadow_enabled 還是開著）。調回高、最高時還原
const SUN_MASK_META := &"webperf_sun_mask"
func _sun_casters(d: DirectionalLight3D, off: bool) -> void:
	if not "shadow_caster_mask" in d:
		return
	if off and not d.has_meta(SUN_MASK_META):
		d.set_meta(SUN_MASK_META, d.shadow_caster_mask)
		d.shadow_caster_mask = 0
	elif not off and d.has_meta(SUN_MASK_META):
		d.shadow_caster_mask = int(d.get_meta(SUN_MASK_META))
		d.remove_meta(SUN_MASK_META)

func _on_node_added(n: Node) -> void:
	if n is Light3D:
		_tune_light(n as Light3D)
	elif n is WorldEnvironment:
		_tune_env(n as WorldEnvironment)
	if keep_shaders and (n is GeometryInstance3D or n is WorldEnvironment or (n is CanvasItem and (n as CanvasItem).material != null)):
		_pending.append(n)
		if not _flush_queued:
			_flush_queued = true
			_flush.call_deferred()

# ---------------------------------------------------------------- 1. 換場景不再重編著色器

func _flush() -> void:
	_flush_queued = false
	var cs := get_tree().current_scene
	var sid := cs.get_instance_id() if cs else 0
	if sid != _scene_id:
		_scene_id = sid
		_known.clear()
	var list := _pending
	_pending = []
	for n in list:
		if is_instance_valid(n):
			_look_node(n)

func _look_node(n: Node) -> void:
	if n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		if g.material_override:
			g.material_override = _look(g.material_override)
		if g.material_overlay:
			g.material_overlay = _look(g.material_overlay)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh:
				for i in mi.mesh.get_surface_count():
					var so := mi.get_surface_override_material(i)
					if so:
						var so2 := _look(so)
						if so2 != so:
							mi.set_surface_override_material(i, so2)
					var sm := mi.mesh.surface_get_material(i)
					if sm:
						_look(sm)       # 網格自己的材質（多半是匯入的模型）：留一份就好，不換
		elif n is MultiMeshInstance3D:
			var mm := (n as MultiMeshInstance3D).multimesh
			if mm and mm.mesh:
				for i in mm.mesh.get_surface_count():
					var m := mm.mesh.surface_get_material(i)
					if m:
						_look(m)
		elif n is GPUParticles3D:
			var pm := (n as GPUParticles3D).process_material
			if pm:
				_look(pm)
	elif n is WorldEnvironment:
		var env := (n as WorldEnvironment).environment
		if env and env.sky and env.sky.sky_material:
			env.sky.sky_material = _look(env.sky.sky_material)
	elif n is CanvasItem:
		var ci := n as CanvasItem
		if ci.material:
			ci.material = _look(ci.material)

## 看一個材質：回傳要用的材質（通常是原本那個；ShaderMaterial 可能換掉裡面的 Shader，材質本身不變）
func _look(m: Material) -> Material:
	if m == null:
		return m
	var id := m.get_instance_id()
	if _known.has(id):
		return m
	_known[id] = true
	if m.next_pass:
		_look(m.next_pass)
	if kept_count() >= MAX_KEEP:
		return m
	if m is ShaderMaterial:
		var sm := m as ShaderMaterial
		var sh := sm.shader
		if sh == null:
			return m
		var key := sh.code.hash()
		var kept: Shader = _shaders.get(key)
		if kept == null:
			_shaders[key] = sh
		elif kept != sh and kept.code == sh.code:
			sm.shader = kept          # 同一段程式碼：換成已經編好的那一個（參數名字一樣，值會留著）
	elif m is BaseMaterial3D:
		var k := _base_key(m as BaseMaterial3D)
		if not _base.has(k):
			_base[k] = m
	elif m.resource_path != "":
		var ok := "%s|%s" % [m.get_class(), m.resource_path]
		if not _other_keys.has(ok) and _other.size() < 64:
			_other_keys[ok] = true
			_other.append(m)
	return m

## 內建材質會影響著色器的設定（顏色、數值是 uniform，不影響）
const _BASE_PROPS := [
	"transparency", "alpha_antialiasing_mode", "blend_mode", "cull_mode", "depth_draw_mode", "no_depth_test",
	"shading_mode", "diffuse_mode", "specular_mode", "disable_ambient_light", "disable_fog", "disable_receive_shadows",
	"vertex_color_use_as_albedo", "vertex_color_is_srgb", "albedo_texture_force_srgb", "albedo_texture_msdf",
	"normal_enabled", "emission_enabled", "emission_operator", "rim_enabled", "clearcoat_enabled", "anisotropy_enabled",
	"ao_enabled", "heightmap_enabled", "subsurf_scatter_enabled", "backlight_enabled", "refraction_enabled", "detail_enabled",
	"uv1_triplanar", "uv2_triplanar", "uv1_world_triplanar", "billboard_mode", "billboard_keep_scale", "grow",
	"use_point_size", "fixed_size", "texture_filter", "texture_repeat", "proximity_fade_enabled", "distance_fade_mode",
	"use_particle_trails", "shadow_to_opacity", "metallic_texture_channel", "roughness_texture_channel",
]

func _base_key(m: BaseMaterial3D) -> String:
	var parts := PackedStringArray([m.get_class()])
	for p in _BASE_PROPS:
		parts.append(str(m.get(p)))
	parts.append("1" if m.albedo_texture else "0")
	parts.append("1" if m.metallic_texture else "0")
	parts.append("1" if m.roughness_texture else "0")
	return "|".join(parts)

## 目前留著幾種著色器（測試用）
func kept_count() -> int:
	return _shaders.size() + _base.size() + _other.size()

# ---------------------------------------------------------------- 5. 預熱：之後才會出現的材質，一進場就先畫一次
#
# Compatibility 渲染器（網頁版）第一次畫一種新的材質，要當場編好幾份著色器（一般、多個一起畫、影子各一份，
# 再加上這個場景的燈光組合），網頁版每份要 20～100 毫秒，而且畫面要等它編完才能動。
# 特效、粒子、浮出來的字、輸了的晚餐……都是玩到一半才第一次出現，那一格就會卡一下；第二局就不卡了（已經編好）。
# 所以玩家覺得是「有時候會卡」。
#
# tools/record_warm.gd 先把每個場景玩一遍，記下出現過的每一種材質（材質本身、字、粒子），
# 存成 assets/web/warm/<場景路徑>.scn：一堆很小的方塊、字和粒子，材質跟遊戲裡的一樣（貼圖換成 2×2 的空白）。
# 換場景時（本來就在等新場景蓋好）把這份掛在鏡頭正前方、縮成 1/2000，畫 3 格再拿掉（見 _warm_root）：
# 玩家看不到，但該編的著色器都在載入時編完了。已經編過的材質再畫一次幾乎不花時間（著色器有留著，見第 1 點）。
# 沒有錄過的場景就什麼都不做。

const WARM_DIR := "res://assets/web/warm/"
const WARM_FRAMES := 3        # 每一批畫幾格才收（影子、透明、一般各一輪）
const WARM_BATCH := 8         # 一格最多放幾個（都已經編過的話很快就跑完）
const WARM_SLOW := 0.12       # 上一格超過這麼久（正在編）：下一格只放 1 個，慢的電腦也不會一格卡好幾秒
var _warm_n := 1              # 這一格放幾個（看上一格花多久，1～WARM_BATCH）
var _warm_last_us := 0
const WARM_CAM_WAIT := 90     # 新場景的鏡頭最多等幾格

## 這個場景的預熱檔（場景路徑換成檔名：res://levels/ice/stage_12/stage.tscn → levels__ice__stage_12__stage.scn）
static func warm_path(scene_path: String) -> String:
	return WARM_DIR + scene_path.trim_prefix("res://").get_basename().replace("/", "__") + ".scn"

func _warm_tick() -> void:
	if _warm_on and not is_instance_valid(_warm_cam):
		_warm_stop()                   # 鏡頭被拿掉了（場景自己換鏡頭、刪掉）：剩下的不做了
	if warming():
		_settle = maxf(_settle, 1.5)   # 預熱時一直在編著色器、會卡：這段時間和之後一下子不看 FPS（不然會被當成跑不動而降畫質）
	if _warm_wait > 0:
		_warm_wait -= 1
		if _warm_wait == 0:
			_warm_start()
	if not _warm_queue.is_empty() and _warm_on:
		# 一格放幾個：上一格很慢（剛編了新的著色器）就只放 1 個；很快（都編過了）就加倍，最多 WARM_BATCH 個
		var now := Time.get_ticks_usec()
		var took := (now - _warm_last_us) / 1e6 if _warm_last_us > 0 else 0.0
		_warm_last_us = now
		_warm_n = 1 if took > WARM_SLOW else mini(_warm_n * 2, WARM_BATCH)
		for i in mini(_warm_n, _warm_queue.size()):
			var n: Node = _warm_queue.pop_front()
			if n is CanvasItem and not n is Node3D:
				get_tree().root.add_child(n)
			else:
				_warm_root(n.has_meta(&"warm_lit")).add_child(n)
			_warm_live.append([n, WARM_FRAMES])
	for i in range(_warm_live.size() - 1, -1, -1):
		var e: Array = _warm_live[i]
		e[1] = int(e[1]) - 1
		if int(e[1]) < 0:
			if is_instance_valid(e[0]):
				(e[0] as Node).queue_free()
			_warm_live.remove_at(i)
	if _warm_on and _warm_queue.is_empty() and _warm_live.is_empty():
		_warm_stop()

func _warm_start() -> void:
	if not warm:
		return
	var cs := get_tree().current_scene
	if cs == null or cs.scene_file_path == "":
		return
	var p := warm_path(cs.scene_file_path)
	if not ResourceLoader.exists(p):
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_warm_tries += 1
		if _warm_tries < WARM_CAM_WAIT:
			_warm_wait = 1          # 鏡頭還沒出現（有些場景分好幾格蓋）：下一格再看
		return
	var ps := load(p) as PackedScene
	if ps == null:
		return
	var w := ps.instantiate()
	_warm_cam = cam
	_warm_on = true
	_warm_n = 1
	_warm_last_us = 0
	_warm_total = 0
	for grp in ["W3D", "W2D"]:
		var g := w.get_node_or_null(grp)
		if g == null:
			continue
		for c in g.get_children():
			g.remove_child(c)
			for d in [c] + c.find_children("*", "", true, false):
				(d as Node).owner = null
			_warm_queue.append(c)
	_warm_total = _warm_queue.size()
	w.free()

## 預熱的東西都掛在鏡頭前、縮成看不見的節點底下。分兩群：
##   一般的（鏡頭前 3 公尺）：只有場上的太陽照著——大部分東西是這樣畫的。
##   錄的時候在點光源（燈籠、營火）旁邊的（鏡頭前 5 公尺）：旁邊放一盞很暗、只照得到 0.4 公尺的燈，
##   被點光源照到的那一份著色器也先編好。兩群要分開：燈照到的和沒照到的是不同的著色器，兩種都要。
func _warm_root(lit := false) -> Node3D:
	var nm := "WebPerfWarmLit" if lit else "WebPerfWarm"
	var r := _warm_cam.get_node_or_null(nm) as Node3D
	if r == null:
		r = Node3D.new()
		r.name = nm
		_warm_cam.add_child(r)
		r.position = Vector3(0, 0, -5.0 if lit else -3.0)
		r.scale = Vector3.ONE * 0.0005
		if lit:
			var o := OmniLight3D.new()
			o.omni_range = 0.4
			o.light_energy = 0.001
			var cs := get_tree().current_scene
			for l in (cs.find_children("*", "OmniLight3D", true, false) if cs else []):
				o.shadow_enabled = (l as Light3D).shadow_enabled   # 影子設定跟場上的燈一樣（影子也是另一份著色器）
				break
			o.position = r.position
			_warm_cam.add_child(o)
			_warm_light = o
	return r

## 收掉（做完了、或換場景了）
func _warm_stop() -> void:
	for n in _warm_queue:
		if is_instance_valid(n):
			(n as Node).free()
	_warm_queue.clear()
	for e in _warm_live:
		if is_instance_valid(e[0]):
			(e[0] as Node).queue_free()
	_warm_live.clear()
	if _warm_cam != null and is_instance_valid(_warm_cam):
		for nm in ["WebPerfWarm", "WebPerfWarmLit"]:
			var r := _warm_cam.get_node_or_null(nm)
			if r:
				r.queue_free()
	if _warm_light != null and is_instance_valid(_warm_light):
		_warm_light.queue_free()
	_warm_light = null
	_warm_cam = null
	_warm_on = false

## 預熱還在進行嗎（測試用）
func warming() -> bool:
	return _warm_wait > 0 or not _warm_queue.is_empty() or not _warm_live.is_empty()

# ---------------------------------------------------------------- 6. 著色器清單（網頁版）
#
# 網頁版第一次畫一種材質要當場編著色器，一個一個排隊編、編的時候整個遊戲停住；Windows 的瀏覽器還要經過
# Direct3D 再編一次，一個幾十到幾百毫秒。第 5 點的預熱只是把「什麼時候編」挪到換場景那一下，編的時間還是要花。
# 網頁的載入外殼（assets/web/loading_shell.html 最上面那段 fbShaders）可以用瀏覽器的平行編譯
# （在瀏覽器自己的背景執行緒編，不卡遊戲）先把著色器編好，遊戲要用的時候直接拿編好的。
# 它要事先知道「會用到哪些著色器」：tools/web_shaders 把網頁版整個遊戲走一遍錄下來，存成 SHADER_PACK。
# 這裡開機時交給網頁（它照遊戲的順序在背景編），換場景時叫它先編這個場景的。
# 清單是 Godot 產生的著色器原始碼：引擎、材質、燈光設定改了，舊的那幾個就對不上（照原本的方式編，不會壞），
# 改了美術或特效之後重錄一次比較好（說明在 tools/web_shaders/README.md）。

const SHADER_PACK := "res://assets/web/shader_pack.tres"
var _pack_sent := false

func _send_shader_pack() -> void:
	if _pack_sent or not OS.has_feature("web") or _headless:
		return
	_pack_sent = true
	if "--perf-pack=0" in OS.get_cmdline_user_args():
		JavaScriptBridge.eval("window.fbShaders && window.fbShaders.off()", true)
		return
	# 網頁的載入外殼裡已經有同一份清單（tools/web_shaders/pack.mjs 寫進去的）：網頁一打開就解好、遊戲一建好 WebGL 就在背景編了
	if bool(JavaScriptBridge.eval("!!(window.fbShaders && window.fbShaders.has())", true)) or not ResourceLoader.exists(SHADER_PACK):
		return
	var r := load(SHADER_PACK)
	var b64 := str(r.get_meta(&"pack", "")) if r != null else ""
	if b64 != "":
		JavaScriptBridge.eval("window.fbShaders && window.fbShaders.load('%s')" % b64, true)

## 這個場景的著色器先編（清單裡有的話）
func _want_shaders(scene_path: String) -> void:
	if _pack_sent and scene_path != "":
		JavaScriptBridge.eval("window.fbShaders && window.fbShaders.want(%s)" % JSON.stringify(scene_path), true)

# ---------------------------------------------------------------- 8. 網頁版：瀏覽器把畫面收走（WebGL context lost）
#
# 顯示卡記憶體不夠、驅動程式重新啟動、瀏覽器的繪圖程序當掉時，遊戲的畫面整個不見而且救不回來，只能重新整理
# （試玩回饋：進霧山楓燃時跳「WebGL context lost, please reload the page」）。
# 網頁的載入外殼（assets/web/loading_shell.html 的第 5 段）接住這件事、蓋一張紙條請玩家重新整理，同時叫這裡：
# 畫質是「自動」的話降一級並記成上限（跟「這台電腦跑不動那一級」一樣存在 settings.cfg），重新整理之後比較不會再發生。
# 玩家自己選的畫質不動，紙條上請他自己調低。

var _lost_cb = null        # 交給網頁的函式要留著，不然會被回收
var context_lost := false

func _hook_context_lost() -> void:
	if not OS.has_feature("web") or _headless:
		return
	_lost_cb = JavaScriptBridge.create_callback(_on_context_lost)
	var win = JavaScriptBridge.get_interface("window")
	if win != null:
		win.fbOnContextLost = _lost_cb

func _on_context_lost(_args: Array) -> void:
	if context_lost:
		return
	context_lost = true
	var kind := 0
	if quality != "auto":
		kind = 2
	elif not _forced and low < AUTO_WORST:
		_floor = mini(low + 1, AUTO_WORST)
		low = _floor
		_stuck = true              # 畫面已經沒了，FPS 不準：不要再自動調
		_save_settings()
		kind = 1
	print("WebPerf: 瀏覽器把畫面收走了（WebGL context lost），畫質 %s" % quality_label())
	AudioServer.set_bus_mute(0, true)   # 畫面沒了，音樂、音效不要繼續放（不存檔，重新整理就恢復）
	RenderingServer.render_loop_enabled = false   # 也不用再畫了（不然每一格都報一次「畫不出來」的錯誤）
	JavaScriptBridge.eval("window.fbLostNote && window.fbLostNote(%d)" % kind, true)

# ---------------------------------------------------------------- 7. 效能數字（F4）
#
# 給測試的人回報用：同一台電腦，哪個畫面卡、卡到多少、那時候畫了幾次、畫質是哪一級、瀏覽器用的是哪張顯示卡。
# 一秒更新兩次；收起來的時候什麼都不做。F1～F3 要塞關卡拿去跳關了，瀏覽器也不用 F4。

const STATS_KEY := KEY_F4
var _stats: CanvasLayer = null
var _stats_label: Label = null
var _stats_t := 0.0
var _stats_dts := PackedFloat32Array()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == STATS_KEY:
		_stats_toggle()
		get_viewport().set_input_as_handled()

func _stats_toggle() -> void:
	if _stats != null:
		_stats.queue_free()
		_stats = null
		_stats_label = null
		_stats_dts.clear()
		return
	_stats = CanvasLayer.new()
	_stats.layer = 250
	add_child(_stats)
	var bg := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.62)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	bg.add_theme_stylebox_override("panel", sb)
	bg.position = Vector2(8, 8)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats.add_child(bg)
	_stats_label = Label.new()
	_stats_label.add_theme_font_size_override("font_size", 15)
	_stats_label.add_theme_color_override("font_color", Color(1, 1, 0.92))
	_stats_label.text = "量測中…"
	bg.add_child(_stats_label)
	_stats_t = 0.0

func _stats_tick(dt: float) -> void:
	if _stats_label == null:
		return
	_stats_dts.append(dt)
	if _stats_dts.size() > 120:
		_stats_dts.remove_at(0)
	_stats_t -= dt
	if _stats_t > 0.0:
		return
	_stats_t = 0.5
	var a := _stats_dts.duplicate()
	a.sort()
	var med := a[a.size() / 2] if a.size() > 0 else 0.0
	var worst := a[a.size() - 1] if a.size() > 0 else 0.0
	var vp := get_tree().root
	var cs := get_tree().current_scene
	_stats_label.text = "FPS %d（最慢一格 %d ms）\n繪製 %d 次・物件 %d・三角形 %dk\n畫質 %s・3D 解析度 %d%%・畫布 %d×%d 像素（倍率 %.2f）\n顯示卡 %s\n%s" % [
		roundi(1.0 / maxf(med, 0.0001)), roundi(worst * 1000.0),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)) / 1000,
		quality_label(), roundi(vp.scaling_3d_scale * 100.0), DisplayServer.window_get_size().x, DisplayServer.window_get_size().y, DisplayServer.screen_get_scale(),
		gpu_name if gpu_name != "" else "?",
		cs.scene_file_path.trim_prefix("res://").trim_prefix("levels/").trim_prefix("scenes/").trim_suffix(".tscn").trim_suffix("/stage") if cs != null else ""]

# ---------------------------------------------------------------- 2～3. 照畫質調整解析度、影子、光暈、反鋸齒

const PSSM_META := &"webperf_pssm4"   # 太陽原本是 4 切片、被網頁版改成 2 切片的記號

## 照現在的等級把整個遊戲調一次（已經在場上的燈和環境、解析度、反鋸齒、影子貼圖）
func _apply() -> void:
	var root := get_tree().root
	if _msaa_default < 0:
		_msaa_default = root.msaa_3d
	for l in root.find_children("*", "Light3D", true, false):
		_tune_light(l as Light3D)
	for e in root.find_children("*", "WorldEnvironment", true, false):
		_tune_env(e as WorldEnvironment)
	_update_dpr_cap()
	_scale_key = -1.0
	_update_scale()
	_update_msaa()
	_update_atlas()

## 網頁版：畫布解析度的上限（縮放倍率最多幾倍）。高解析度的筆電螢幕倍率可能到 2.5 倍以上，
## 1600×900 的視窗畫布就有 4096×2304（940 萬像素）：3D 雖然照視窗大小畫，最後放大、介面、瀏覽器複製畫面
## 都要做 940 萬像素，內顯光這個就很吃力（同學的 Iris Xe 在農莊 15 FPS 時倍率是 2.56）。
## 交給載入外殼（assets/web/loading_shell.html 的 fbDprCap），Godot 讀到的倍率不會超過它，畫布跟著縮小；
## 字會稍微軟一點，3D 的解析度不變。最高、高（2 倍以上的螢幕才有差）幾乎看不出來
const DPR_CAPS := [0.0, 2.0, 1.5, 1.0]   # 最高（不限）、高、中、低

func _update_dpr_cap() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.fbDprCap && window.fbDprCap(%s)" % str(DPR_CAPS[clampi(low, 0, 3)]), true)

## 3D 解析度。網頁版：最高＝螢幕全解析度；其他＝螢幕像素 ÷ 縮放倍率（低再 ×75%）。電腦版：低＝75%
func _update_scale() -> void:
	var vp := get_tree().root
	if web:
		var sc := 1.0
		if low >= 1:
			sc = clampf(1.0 / maxf(DisplayServer.screen_get_scale(), 0.01), 0.35, 1.0) * (LOW_SCALE if low >= 3 else 1.0)
		if is_equal_approx(sc, _scale_key):
			return
		_scale_key = sc
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = sc
	elif low >= 3:
		if _scale_touched:
			return
		_scale_touched = true
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = LOW_SCALE
	elif _scale_touched:
		# 電腦版從「低」調回來：還原專案設定（沒調過就完全不碰，關卡自己改的解析度不會被蓋掉）
		_scale_touched = false
		vp.scaling_3d_mode = int(ProjectSettings.get_setting("rendering/scaling_3d/mode", 0)) as Viewport.Scaling3DMode
		vp.scaling_3d_scale = float(ProjectSettings.get_setting("rendering/scaling_3d/scale", 1.0))

## 反鋸齒：網頁版本來是關的，「最高」開成跟電腦版一樣；「低」關掉。沒有要改就不碰（關卡自己設的不會被蓋掉）
func _update_msaa() -> void:
	var vp := get_tree().root
	var target := _msaa_default
	if web and low == 0:
		target = int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", Viewport.MSAA_4X))
	elif low >= 3:
		target = Viewport.MSAA_DISABLED
	if target != _msaa_default:
		if vp.msaa_3d != target:
			if not _msaa_touched:
				_msaa_was = vp.msaa_3d
			_msaa_touched = true
			vp.msaa_3d = target as Viewport.MSAA
	elif _msaa_touched:
		_msaa_touched = false
		vp.msaa_3d = _msaa_was

## 網頁版太陽影子貼圖：「最高」用電腦版的 4096，其他用網頁版的 2048
func _update_atlas() -> void:
	if not web:
		return
	var size := int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096))
	if low >= 1:
		size = 2048
	if size == _atlas:
		return
	if _atlas == 0 and size == 2048:
		_atlas = size                # 一開始就是 2048（網頁版的專案設定），不用重設
		return
	_atlas = size
	RenderingServer.directional_shadow_atlas_set_size(size, bool(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/16_bits", true)))

## 一盞燈的影子：
##   電腦版：最高、高＝照關卡原本的設定；中、低＝都不畫
##   網頁版：最高＝照原本的設定；高＝只有太陽（2 切片；選關地圖這種設得很遠的只畫鏡頭附近 SUN_WEB_HIGH 公尺）；中、低＝都不畫
## 畫質關掉的影子、改掉的切片都會做記號，調回來的時候還原
##
## 太陽的影子「不畫」不是把 shadow_enabled 關掉，而是把影子的距離縮到 SUN_OFF_DIST（鏡頭前半公尺，什麼都照不到）：
## 開關 shadow_enabled 會讓每一種材質的著色器都換一個版本、全部重編（網頁版一次卡 1～3 秒，「自動」在玩到一半降畫質時就會卡住）；
## 縮距離著色器不用換，影子那一輪也幾乎沒有東西要畫，省下來的跟關掉差不多。
const SUN_OFF_DIST := 0.5
const SUN_DIST_META := &"webperf_sun_dist"   # 太陽的影子被縮短了：記著原本的距離，調回來時還原
const SUN_SET_META := &"webperf_sun_set"     # 這裡最後設的距離（跟現在的不一樣＝場景自己又改了）
const SUN_WEB_HIGH := 40.0                    # 網頁版「高」：場景設得很遠的太陽影子，縮到鏡頭附近這麼遠（見 _sun_dist）
const SUN_WEB_LONG := 85.0                    # 設得比這個遠才縮（關卡最多 80 公尺，不動）
var _suns: Array = []                        # 被縮短影子的太陽（場景自己每一格改距離的話，見 _hold_suns）

func _tune_light(l: Light3D) -> void:
	var sun := l is DirectionalLight3D
	if sun:
		var d := l as DirectionalLight3D
		if web and low >= 1 and d.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS:
			d.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			d.set_meta(PSSM_META, true)
		elif low == 0 and d.has_meta(PSSM_META):
			d.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			d.remove_meta(PSSM_META)
		if _sun_managed() and d.shadow_enabled:
			if not d.has_meta(SUN_DIST_META):
				d.set_meta(SUN_DIST_META, d.directional_shadow_max_distance)
			_apply_sun(d)
			if not d in _suns:
				_suns.append(d)
		elif not _sun_managed() and d.has_meta(SUN_DIST_META):
			d.directional_shadow_max_distance = float(d.get_meta(SUN_DIST_META))
			d.remove_meta(SUN_DIST_META)
			d.remove_meta(SUN_SET_META)
			_suns.erase(d)
		if low < 2:
			_sun_casters(d, false)
		if d.has_meta(OFF_META):       # 舊的做法（關掉 shadow_enabled）留下的記號：還原
			d.shadow_enabled = true
			d.remove_meta(OFF_META)
		return
	var want: bool
	if web:
		want = low == 0 or (low == 1 and sun)
	else:
		want = low <= 1
	if not want and l.shadow_enabled:
		l.shadow_enabled = false
		l.set_meta(OFF_META, true)
	elif want and l.has_meta(OFF_META):
		l.shadow_enabled = true
		l.remove_meta(OFF_META)

## 環境：「低」關掉光暈
func _tune_env(w: WorldEnvironment) -> void:
	var env := w.environment
	if env == null:
		return
	if low >= 3 and env.glow_enabled:
		env.glow_enabled = false
		env.set_meta(OFF_META, true)
	elif low < 3 and env.has_meta(OFF_META):
		env.glow_enabled = true
		env.remove_meta(OFF_META)

# ---------------------------------------------------------------- 3. 畫質設定（選單用）

## 這個平台可以選的畫質（電腦版沒有「最高」：電腦版的「高」就是最高）
func qualities() -> Array:
	return QUALITIES if web else QUALITIES.filter(func(q): return q != "ultra")

## 選單上寫的：「自動（中）」或「最高」
func quality_label() -> String:
	if quality == "auto":
		return "自動（%s）" % LEVEL_NAMES[low]
	return String(LEVEL_NAMES[low])

## 換畫質時跳出來的一句說明
func quality_hint() -> String:
	var what := ["跟下載版一樣，最吃效能", "有影子", "不畫影子，比較順", "不畫影子、解析度降低，最順"][low] as String
	if quality == "auto":
		return "畫質：自動（現在是「%s」，%s）・依照電腦跑得順不順自己調整" % [LEVEL_NAMES[low], what]
	return "畫質：%s（%s）" % [LEVEL_NAMES[low], what]

## 選單按一下：自動 → 最高 → 高 → 中 → 低 → 自動（電腦版跳過最高）
func cycle_quality() -> void:
	var qs := qualities()
	set_quality(qs[(qs.find(quality) + 1) % qs.size()])

## 設定畫質（auto／ultra／high／mid／low），馬上套用並存到設定檔
func set_quality(q: String) -> void:
	if not q in qualities():
		return
	quality = q
	_forced = false
	_stuck = false
	_check = {}
	low = _auto_start() if q == "auto" else QUALITIES.find(q) - 1
	_settle = SETTLE
	_reset_watch()
	_fps_hist.clear()
	_save_settings()
	_apply()
	print("WebPerf: 畫質改成 %s" % quality_label())

## 「自動」從哪一級開始：上次調好的等級（沒有就照硬體猜），不超過記住的上限
func _auto_start() -> int:
	var start := _auto_level if _auto_level >= 0 else guess_level()
	return clampi(maxi(start, _floor), AUTO_BEST, AUTO_WORST)

func _load_settings() -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS_PATH)           # 沒有這個檔就全部用預設
	quality = String(cf.get_value("graphics", "quality", "auto"))
	if not quality in qualities():
		quality = "auto"
	_floor = clampi(int(cf.get_value("graphics", "auto_cap", AUTO_BEST)), AUTO_BEST, AUTO_WORST)
	_auto_level = clampi(int(cf.get_value("graphics", "auto_lv", -1)), -1, AUTO_WORST)
	low = _auto_start() if quality == "auto" else QUALITIES.find(quality) - 1
	if hint < 0:
		guess_level()                # 順便記下顯示卡名稱

func _save_settings() -> void:
	if _forced:
		return
	var cf := ConfigFile.new()
	cf.load(SETTINGS_PATH)
	cf.set_value("graphics", "quality", quality)
	if quality == "auto":
		_auto_level = low
		cf.set_value("graphics", "auto_lv", low)
	cf.set_value("graphics", "auto_cap", _floor)
	cf.save(SETTINGS_PATH)

# ---------------------------------------------------------------- 4. 自動：照硬體猜、邊玩邊看 FPS

## 照顯示卡、CPU 核心數、記憶體猜一個等級（1 高、2 中、3 低）
func guess_level() -> int:
	if hint >= 0:
		return hint
	var info := {}
	if OS.has_feature("web"):
		# 遊戲自己的 WebGL 拿到的顯示卡名稱被瀏覽器遮掉了（「WebKit WebGL」），另外開一個小畫布問
		var r = JavaScriptBridge.eval("""(function () { try {
	var c = document.createElement('canvas');
	var gl = c.getContext('webgl2') || c.getContext('webgl');
	var g = '';
	if (gl) {
		var d = gl.getExtension('WEBGL_debug_renderer_info');
		g = d ? gl.getParameter(d.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER);
		var lose = gl.getExtension('WEBGL_lose_context');
		if (lose) lose.loseContext();
	}
	var ua = navigator.userAgent || '';
	var mobile = /Android|iPhone|iPad|iPod|Mobile/i.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1);
	return JSON.stringify({ gpu: String(g || ''), cores: navigator.hardwareConcurrency || 0, mem: navigator.deviceMemory || 0, mobile: mobile });
} catch (e) { return '{}'; } })()""", true)
		if r is String:
			var parsed = JSON.parse_string(r)
			if parsed is Dictionary:
				info = parsed
	else:
		info = {"gpu": "%s %s" % [RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name()],
			"cores": OS.get_processor_count(), "mem": 0, "mobile": OS.has_feature("mobile")}
	gpu_name = String(info.get("gpu", "")).strip_edges()
	hint = AUTO_BEST + level_for(gpu_name, int(info.get("cores", 0)), float(info.get("mem", 0)), bool(info.get("mobile", false)))
	return hint

## 猜等級的規則（獨立出來方便測試）：回傳 0 好、1 普通、2 弱（對應 高／中／低）
static func level_for(gpu: String, cores: int, mem: float, mobile: bool) -> int:
	var g := gpu.to_lower()
	var has := func(words: Array) -> bool:
		for w in words:
			if g.contains(String(w)):
				return true
		return false
	var lv := 1
	if mobile or has.call(["swiftshader", "llvmpipe", "software", "basic render", "mali", "adreno", "powervr"]):
		lv = 2                       # 手機、平板、軟體繪圖（沒有顯示卡加速）
	elif has.call(["nvidia", "geforce", "quadro", "rtx", "gtx"]):
		lv = 0
	elif has.call(["radeon", "amd"]):
		# AMD 內顯算普通：Vega、「Radeon Graphics」，和後來只寫型號的（610M、680M、780M、舊的 R5）。獨立顯卡才會寫 RX 或 Pro
		lv = 0 if has.call([" rx ", "radeon pro"]) and not g.contains("vega") else 1
	elif has.call(["apple m", "apple a1"]):
		lv = 0                       # Apple M 系列
	elif g.contains("intel"):
		if has.call(["arc(", "arc "]):
			lv = 0                   # Intel Arc 獨立顯卡
		elif g.contains("hd graphics") and not g.contains("uhd"):
			lv = 2                   # 舊的 Intel HD 內顯
		else:
			lv = 1                   # Intel UHD／Iris 內顯
	elif cores >= 8:
		lv = 0                       # 看不出顯示卡（例如 Safari 只說「Apple GPU」）：看 CPU
	if cores > 0 and cores <= 2:
		lv = 2
	elif cores > 0 and cores <= 4:
		lv = maxi(lv, 1)
	if mem > 0.0 and mem <= 2.0:
		lv = 2
	elif mem > 0.0 and mem < 4.0:
		lv = maxi(lv, 1)
	return lv

func _reset_watch() -> void:
	_win_t = 0.0
	_win_n = 0
	_win_worst = 0.0
	_win_dts.clear()
	_slow_n = 0
	_fast_n = 0

## 每一秒算一次 FPS，太慢就降一級、一直很順就試著升一級
func _watch_fps(dt: float) -> void:
	if quality != "auto" or _forced or _stuck or _headless or get_tree().paused:
		_reset_watch()
		return
	if not web and not DisplayServer.window_is_focused():
		_reset_watch()               # 電腦版視窗被蓋住、不在最前面：macOS 不太畫，FPS 不準
		return
	_win_t += dt
	_win_n += 1
	_win_worst = maxf(_win_worst, dt)
	_win_dts.append(dt)
	if _win_t < 1.0:
		return
	# 用「一般的一格」花多久來算（中位數）：第一次出現的特效編著色器、載入東西那幾格卡一下，
	# 不代表這台電腦跑不動，降畫質也沒用（而且降畫質本身也要花時間）
	_win_dts.sort()
	var mid := _win_dts[_win_dts.size() / 2]
	var fps := 1.0 / maxf(mid, 0.001)
	var stalled := _win_worst > STALL
	_win_t = 0.0
	_win_n = 0
	_win_worst = 0.0
	_win_dts.clear()
	if stalled:
		return                       # 卡一下（載入、編著色器、切回分頁）：這一秒不算
	_fps_hist.append(fps)
	if _fps_hist.size() > SLOW_FOR:
		_fps_hist.pop_front()
	# 剛降過一級：看幾秒，有變順就記住；沒有變順就退回去，這次不再自動調
	if not _check.is_empty():
		if _fps_hist.size() < SLOW_FOR:
			return
		var now := _avg(_fps_hist)
		var before := float(_check.before)
		if now < SLOW_FPS and now < before * 1.15:
			print("WebPerf: 降了畫質也沒有變順（%.0f → %.0f FPS），退回「%s」，這次不再自動調" % [before, now, LEVEL_NAMES[int(_check.level)]])
			_floor = int(_check.floor)
			_stuck = true
			_auto_set(int(_check.level))
		_check = {}
		_reset_watch()
		return
	if fps < SLOW_FPS:
		_slow_n += 1
		_fast_n = 0
	elif fps >= FAST_FPS:
		_fast_n += 1
		_slow_n = maxi(_slow_n - 1, 0)
	else:
		_fast_n = 0
		_slow_n = maxi(_slow_n - 1, 0)
	if _slow_n >= SLOW_FOR and low < AUTO_WORST:
		_check = {"before": _avg(_fps_hist), "level": low, "floor": _floor}
		_floor = maxi(_floor, low + 1)
		print("WebPerf: 跑不動（%.0f FPS），畫質降到「%s」" % [_avg(_fps_hist), LEVEL_NAMES[low + 1]])
		_auto_set(low + 1)
	elif _fast_n >= FAST_FOR and low > _floor:
		print("WebPerf: 一直很順，畫質試著升到「%s」" % LEVEL_NAMES[low - 1])
		_auto_set(low - 1)

## 「自動」換等級：套用、存檔，換完先等幾秒再開始算
func _auto_set(level: int) -> void:
	low = clampi(level, AUTO_BEST, AUTO_WORST)
	_settle = SETTLE
	_reset_watch()
	_fps_hist.clear()
	_save_settings()
	_apply()

static func _avg(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for x in a:
		s += float(x)
	return s / a.size()

## 直接指定等級（0～3），不存檔（測試用）
func set_low(level: int) -> void:
	low = clampi(level, 0, 3)
	_apply()
