extends "res://levels/heaven/heaven_battle.gd"
## 【丹穴山 2 山海迴廊】教陸吾：牠誰都吹，只吹第一個。讓人比家豪先到。
## 保底：一片放阿土線上（撞守衛、兩人進雲洞），一片放阿水第一段（滑進陸吾的視線被吹走，陸吾睡著）。
## 進階：飼料讓黃線繞開視線，阿水那一片改放第二段（倒栽雲堆），陸吾整局沒出手。

const RescueFeed := preload("res://levels/ice/items/rescue_feed_item.gd")

func _make_items() -> Array:
	return [
		BananaItem.new().uses_shared(2).cooldown_sec(0.0),
		RescueFeed.new().uses(1, 0).cooldown_sec(0.0),
	]

func _enemy_specs() -> Array:
	return [
		rusher("阿土", Vector3(-10.5, 0, -6.5), [Vector3(-3.0, 0, -6.5)]),
		guard("守衛", Vector3(1.5, 0, -6.5)),
		rusher("阿水", Vector3(7.5, 0, -8.5), [Vector3(3.5, 0, -4.0), Vector3(5.0, 0, -2.5)]),
	]

func _checklist() -> Array:
	return [
		{"id": "rescue", "text": "走過迴廊"},
		{"id": "luwu_blow", "text": "陸吾吹走一個人", "hint": "哪一條紅線通到金光？"},
		{"id": "luwu_idle", "text": "陸吾整局沒吹氣", "hint": "黃線繞遠一點"},
	]

## 新手引導（格式見 levels/forest/do_guide.gd）
func _tutorial_steps() -> Array:
	return [
		{"item": "banana", "at": ground(Vector3(5.5, 0, -6.25)), "r": 0.8, "why": "阿水滑進金光，陸吾那口氣就吹掉了"},
		{"start": true, "say": "還有一片換你放，放好就開始", "why": "阿土滑出去會撞到誰？"},
	]

## 第 2、3 顆星一局只能拿一顆（陸吾吹了就不是「整局沒吹氣」）：還沒兩顆都拿過，就在過關卡上說要分兩局拿
## （評審第 6 輪：路線上的評審會看到一張永遠缺一顆星的卡片）
func _card_note() -> String:
	var best := _best()
	if best.has("luwu_blow") and best.has("luwu_idle"):
		return ""
	return "「陸吾吹走一個人」和「陸吾整局沒吹氣」一局只能拿一顆：分兩局拿"

func _how_to() -> String:
	return "神獸陸吾只吹一口氣：吹第一個走到牠面前的人"

## 按 H 的說明卡「這一關」：規則（右邊）和兩層提示（左邊，輸 1 次、3 次才打開；後面那張比較直白）
func _level_rule() -> String:
	return "陸吾只吹一口氣：誰先走進牠面前的金光，就吹走誰，家豪也一樣。\n\n吹完一口氣，牠就睡著了。"

func _level_hints() -> Array:
	return [
		"讓別人比家豪先走進金光：哪一條紅線的延長線通到金光？",
		"一片丟在阿土的紅線上（撞上守衛、一起掉進錦鯉池），一片丟在阿水的第一段（滑進金光被吹走）。",
	]

func _defeat_tip() -> String:
	return "陸吾只吹一口氣：讓別人先走進金光"

func _defeat_tip_for(who: String) -> String:
	match who:
		"守衛": return "守衛會被什麼撞到？"
		"阿水": return "他的紅線有兩段"
		"阿土": return "阿土還在：香蕉皮放在他的紅線上"
	return super(who)

func _level_setup() -> void:
	super()
	preview_full = false
	show_names_always = true
	intro_tags = ["陸吾", "金光"]     # 這一關新登場：陸吾和牠的金光名牌常駐（其他名牌指到才出現）
	win_line = "……牠睡了"
	caught_line = "……又是你們"
