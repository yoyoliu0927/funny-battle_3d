extends Node
## 錄著色器清單用（tools/web_shaders/record.sh 只在暫存的複本裡掛成 autoload，遊戲本身不用）：
## 網頁設 window.__fbGo = 場景路徑 就換過去；換場景時把路徑寫到 window.__fbScene（錄到的著色器記在哪個場景）
var _last := "?"
var _warm := false
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -1000001
func _process(_dt: float) -> void:
	if not OS.has_feature("web"):
		return
	var sc := get_tree().current_scene
	var p := sc.scene_file_path if sc else ""
	if p != _last:
		_last = p
		JavaScriptBridge.eval("window.__fbScene = %s" % JSON.stringify(p), true)
		print("RSCENE ", p)
	var go = JavaScriptBridge.eval("(function(){var g=window.__fbGo||'';window.__fbGo='';return g;})()", true)
	if go is String and go != "":
		get_tree().paused = false
		print("RGO ", go)
		get_tree().change_scene_to_file(go)
	var wp = get_tree().root.get_node_or_null("WebPerf")
	var w: bool = wp != null and wp.has_method("warming") and wp.warming()
	if w != _warm:
		_warm = w
		print("RWARM ", "on" if w else "off", " ", p)
