extends CanvasLayer
## 剛進關的兩個小保護（battle_base.gd 和要塞的 fort_battle.gd 共用）：
##   1. 看劇情時多按的 Enter 不會變成「開打」：關卡看得到之後 HOLD 秒內的 Enter 不算（只有剛載入那一次，按 R 重來不會再等）
##   2. 網頁版：瀏覽器沒讓遊戲鎖住滑鼠時（看完一段劇情後常發生），畫面上寫「點一下畫面」
## 測試可以用 Engine.set_meta("mouse_hint_force", true) 在電腦版叫出第 2 項。

const UIStyle := preload("res://scripts/ui/ui_style.gd")
const HOLD := 1.0              # 秒
const HINT_WAIT := 0.4         # 沒鎖住這麼久才提示（剛點下去、瀏覽器還在處理的時候不要閃一下）

var bt: Node
var _open := false
var _t := 0.0
var _free_t := 0.0
var _slip: PanelContainer

static func attach(battle: Node) -> CanvasLayer:
	var e = load("res://scripts/battle/entry_help.gd").new()
	e.name = "EntryHelp"
	e.bt = battle
	battle.add_child(e)
	return e

func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS      # 暫停時也要跑，提示才收得掉
	_slip = PanelContainer.new()
	UIStyle.slip(_slip, Vector2(24, 12))
	_slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slip.add_child(UIStyle.mouse_hint("left", "點一下畫面，滑鼠才能轉視角", 27))
	_slip.visible = false
	add_child(_slip)
	get_window().window_input.connect(_on_input)

## 剛進關：這時候的 Enter 是上一個畫面多按的，不開打
func holding() -> bool:
	return not _open

## 按了別的鍵、點了滑鼠＝人已經在玩了：不用再擋
## 用空白鍵、滑鼠跳過進場鏡頭也算；用 Enter 跳過的不算（可能會連按）
## （接視窗的訊號：教學按 X 之類的鍵會先被別人吃掉，_input 收不到）
func _on_input(e: InputEvent) -> void:
	if _open or not e.is_pressed() or e.is_echo():
		return
	if e is InputEventMouseButton or (e is InputEventKey and not e.keycode in [KEY_ENTER, KEY_KP_ENTER]):
		_open = true

func _process(dt: float) -> void:
	if not _open:
		if _in_intro():
			_t = 0.0                    # 進場鏡頭自己會吃掉 Enter；播完再開始數
		else:
			_t += minf(dt, 0.1)         # 載入那一格的 dt 可能有好幾秒
			_open = _t >= HOLD
	_free_t = _free_t + dt if _mouse_lost() else 0.0
	_slip.visible = _free_t >= HINT_WAIT
	if _slip.visible:
		_slip.reset_size()
		var vs := get_viewport().get_visible_rect().size
		_slip.position = Vector2((vs.x - _slip.size.x) * 0.5, vs.y * 0.6)

func _in_intro() -> bool:
	var i = bt.get("_intro_i")          # 要塞（它也有 _intro_t，但播完不會變回負的，不能拿來判斷）
	if i != null:
		return int(i) >= 0
	var t = bt.get("_intro_t")          # 霧山
	return t != null and float(t) >= 0.0

## 應該用滑鼠轉視角，但滑鼠沒被鎖住
func _mouse_lost() -> bool:
	if not (OS.has_feature("web") or Engine.has_meta("mouse_hint_force")):
		return false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or get_tree().paused:
		return false
	var pl = bt.get("player")
	if pl == null or pl.get("looking") != true:
		return false
	# 打贏之後還有事要用滑鼠做（霧山 1 吹倒枯樹）：照樣提示
	var todo: bool = bt.has_method("_todo_after_win") and bt._todo_after_win() != ""
	if (int(bt.get("phase")) == 2 and not todo) or bt.get("defeat_shown") == true or bt.get("_demo_playing") == true or _in_intro():
		return false
	var v = bt.get("view")              # 俯看全場時游標本來就放開
	if v != null and (v.get("overview") == true or v.get("busy") == true):
		return false
	var top = bt.get("_top_cam")        # 冰雪、丹穴按住 Tab 的正上方鏡頭
	if top != null and top.current:
		return false
	var booth = bt.get_node_or_null("Booth")
	if booth != null and booth.get("_attract") == true:
		return false                    # 攤位自動示範：畫面上已經有「按任意鍵開始」
	for n in ["help_popup", "_tut"]:    # 說明卡開著
		var p = bt.get(n)
		if p != null and p.has_method("is_open") and p.is_open():
			return false
	return true
