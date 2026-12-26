extends RefCounted
## 全遊戲共用的過關卡、失敗卡（照冰雪島的樣子做，評審說四個大關各一種、看得出是四個人各做各的）。
##
## 規則（每個大關都一樣，只換標題和提示句）：
##   過關：右上角一張筆記紙：標題、三顆大星、每個條件一行、按鈕「下一關 ▶ Enter」「R 重來」「M 地圖」
##   輸了：晚餐畫面底下一張筆記紙：標題、一行提示、按鈕「重來 ▶ R」「M 地圖」
## 用法：
##   const ResultCard := preload("res://scripts/ui/result_card.gd")
##   var v := ResultCard.win_content("森林保住了！", [{"text": "打倒所有人", "got": true, "fresh": true}], true)
##   var card := ResultCard.defeat_card("今晚加菜：烤家豪……", "先用假獵物引開伐木工")

const UIStyle := preload("res://scripts/ui/ui_style.gd")
const Booth := preload("res://scripts/booth.gd")   # 攤位模式鎖住地圖：卡片上不寫「M 地圖」

## 按鈕上的字：全遊戲同一種說法
const NEXT := "下一關 ▶"
const FINISH := "完成 ▶"
const RETRY := "重來"
const MAP := "地圖"
const NEXT_KEY := "Enter"
const RETRY_KEY := "R"
const MAP_KEY := "M"

const GOLD := Color("f6c445")
const DIM_STAR := Color("f4ebd3")

# ================================================================== 過關

## 過關卡的內容（放進結算面板；面板用 skin() 換成筆記紙）。
## stars：[{text, got, fresh(可省)}]；空的就不畫星星（只有標題和按鈕）。
## has_next：有下一關就是「下一關 ▶ Enter」，沒有就是「完成 ▶ Enter」（Enter 回地圖）
static func win_content(title: String, stars: Array, has_next: bool, note := "") -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if title != "":
		var t := _label(title, 34)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(t)
	if not stars.is_empty():
		var got_n := 0
		for c in stars:
			if bool(c.get("got", false)):
				got_n += 1
		# 三顆大星：拿到幾顆就從左邊亮幾顆
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 16)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(row)
		for i in stars.size():
			var cell := VBoxContainer.new()
			cell.add_theme_constant_override("separation", 0)
			cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var st := _label("★", 78, GOLD if i < got_n else DIM_STAR, 10, UIStyle.INK)
			st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cell.add_child(st)
			row.add_child(cell)
			_pop_in(st, 0.15 + 0.22 * i, i < got_n)
		# 每個條件一行，前面一顆小星星；這次新拿到的後面寫「新！」
		for c in stars:
			var got: bool = bool(c.get("got", false))
			var r := HBoxContainer.new()
			r.add_theme_constant_override("separation", 10)
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.add_child(r)
			r.add_child(_label("★", 24, GOLD if got else DIM_STAR, 6, UIStyle.INK if got else Color(UIStyle.INK, 0.4)))
			r.add_child(_label(String(c.get("text", "")), 24, UIStyle.INK if got else UIStyle.PAPER.lerp(UIStyle.INK, 0.62)))
			if bool(c.get("fresh", false)):
				r.add_child(_label("新！", 18, UIStyle.accent()))
	if note != "":
		# 卡片上多一行說明（例如「還能去拿星星：…」）：寫在卡片裡，不要只是畫面底部的小字
		var nl := _label(note, 21, UIStyle.accent())
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.custom_minimum_size = Vector2(420, 0)
		v.add_child(nl)
	v.add_child(_gap(6))
	var btns := _row()
	v.add_child(btns)
	btns.add_child(go_button(NEXT if has_next else FINISH, NEXT_KEY))
	key_hint(btns, RETRY_KEY, RETRY)
	if not Booth.on():
		key_hint(btns, MAP_KEY, MAP)
	return v

## 結算面板換成筆記紙，放在右上角（那一角通常是場景邊緣，不擋角色）
static func skin(panel: PanelContainer) -> void:
	var s := UIStyle._box(UIStyle.PAPER, UIStyle.PAPER_EDGE, 6, 3)
	s.content_margin_left = 50
	s.content_margin_right = 38
	s.content_margin_top = 30
	s.content_margin_bottom = 28
	panel.add_theme_stylebox_override("panel", s)
	panel.rotation = 0.012
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_right = -36
	panel.offset_top = 36
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_END

# ================================================================== 輸了

## 晚餐畫面底下的紙卡：標題、一行提示、按鈕。放進落敗那一層（CanvasLayer）後呼叫 place_bottom()
static func defeat_card(title: String, tip: String) -> PanelContainer:
	var panel := PanelContainer.new()
	UIStyle.paper(panel, -0.01)      # 筆記紙：紅色邊線、膠帶（跟冰雪島的晚餐卡一樣）
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := UIStyle._box(UIStyle.PAPER, UIStyle.PAPER_EDGE, 6, 3)
	s.content_margin_left = 54
	s.content_margin_right = 42
	s.content_margin_top = 26
	s.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", s)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)
	var t := _label(title, 34)
	t.name = "Title"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var tl := _label(tip, 22, Color(UIStyle.INK, 0.72))
	tl.name = "Tip"
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.custom_minimum_size = Vector2(minf(UIStyle.font().get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 4.0, 640.0), 0)
	tl.visible = tip != ""
	v.add_child(tl)
	v.add_child(_gap(4))
	var btns := _row()
	v.add_child(btns)
	btns.add_child(go_button(RETRY + " ▶", RETRY_KEY))
	if not Booth.on():
		key_hint(btns, MAP_KEY, MAP)
	return panel

## 卡片放到畫面下方正中間（晚餐桌前面）
static func place_bottom(card: Control, bottom := 46.0) -> void:
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.offset_bottom = -bottom

# ================================================================== 小零件（冰雪島結算卡同一套）

## 綠色的主要按鈕：字＋鍵帽放在同一顆按鈕裡
static func go_button(text: String, key: String, size := 26) -> Control:
	var p := PanelContainer.new()
	var sb := UIStyle._box(UIStyle.GO, UIStyle.GO_EDGE, 22, 3)
	sb.content_margin_left = 20
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	h.add_child(_label(text, size, Color(1, 1, 1)))
	h.add_child(_keycap(key))
	return p

## 「鍵帽＋說明」：按鈕旁邊的次要選項（R 重來、M 地圖）
static func key_hint(parent: Control, key: String, text: String) -> void:
	parent.add_child(_gap(0, 12))
	parent.add_child(_keycap(key))
	parent.add_child(_label(text, 20))

static func _keycap(key: String) -> Label:
	var l := UIStyle.keycap(key, 18)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func _row() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h

static func _gap(h: float, w := 0.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

static func _label(text: String, size: int, color := UIStyle.INK, outline := 0, outline_color := Color(0, 0, 0, 0)) -> Label:
	var l := Label.new()
	l.text = text
	l.label_settings = UIStyle.ls(size, color, outline, outline_color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## 大星星一顆一顆「啵」地彈出來（沒拿到的只是淡淡地出現）
static func _pop_in(l: Label, delay: float, got: bool) -> void:
	l.pivot_offset = Vector2(40, 44)
	l.scale = Vector2.ZERO
	var tw := l.create_tween()
	tw.tween_interval(delay)
	if got:
		tw.tween_property(l, "scale", Vector2.ONE * 1.25, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(l, "scale", Vector2.ONE, 0.12)
	else:
		tw.tween_property(l, "scale", Vector2.ONE, 0.2)
