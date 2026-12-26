extends "res://levels/forest/forest_battle.gd"
## 第一小關「伐木場」：兩個伐木工一直砍樹，一個工頭在北邊巡邏。
## 學三件事：用引路點帶家豪去打人、用鳥叫讓人轉頭、從背後偷襲。
## 伐木工和工頭都要啄三下；工頭聽到打架聲會趕過來——正面一路打過去會被圍，要靠鳥叫＋偷襲一個一個來。
## 輸：砍倒超過 5 棵樹，或家豪倒下。

const DecoyItem := preload("res://levels/forest/items/decoy_item.gd")
const GuideItem := preload("res://levels/forest/items/guide_item.gd")

func _want_trees() -> bool:
	return true

func _tree_cap() -> int:
	return 5

func _make_items() -> Array:
	return [
		DecoyItem.new().uses_shared(3),
		GuideItem.new().uses_shared(5),
	]

func _enemy_specs() -> Array:
	return [
		{"name": "伐木1", "hud_name": "伐木1", "kind": "chopper", "route": [Vector3(-9.0, 0, 3.0)], "hp": 6.5,
			"speed": 1.4, "hears_noise": false, "vision_range": 6.0, "vision_deg": 55},
		{"name": "伐木2", "hud_name": "伐木2", "kind": "chopper", "route": [Vector3(9.5, 0, -2.5)], "hp": 6.5,
			"speed": 1.4, "hears_noise": false, "vision_range": 6.0, "vision_deg": 55},
		{"name": "工頭2", "hud_name": "工頭2", "route": [Vector3(7.0, 0, 5.0), Vector3(7.0, 0, 9.0)], "loop": true, "pause": 2.0, "hp": 6.5,
			"speed": 1.25, "hears_noise": true, "vision_range": 6.5, "vision_deg": 60},
		{"name": "工頭", "hud_name": "工頭", "route": [Vector3(-4.0, 0, -8.0), Vector3(4.0, 0, -8.0)], "loop": true, "pause": 2.0, "hp": 6.5,
			"speed": 1.25, "hears_noise": true, "vision_range": 6.5, "vision_deg": 60},
	]

func _objectives() -> Array:
	return [
		{"id": "all", "text": "打倒四個人"},
		# 原本「不超過 1 棵」：12/1 森林機制改過之後，照參考解法、試過的幾種放法都會倒 3～4 棵，這顆星拿不到（評審第 3 輪）。
		# 放寬到 3 棵：參考解法剛好三星；什麼都不放還是輸（23 秒）
		{"id": "lost_le_3", "text": "砍倒的樹不超過 3 棵", "end": true},
		{"id": "sneak", "text": "從背後偷襲成功一次"},
	]

func _tutorial_steps() -> Array:
	return [
		{"item": "guide", "at": ground(Vector3(-9.0, 0, 2.0)), "r": 1.6, "why": "家豪會走到旗子旁邊，遇到人就打"},
		{"start": true, "say": "開始，看家豪走過去"},
		{"run": true, "slow": true, "once": true, "item": "decoy", "at": tut_behind.bind("伐木1"), "r": 2.0, "act": "就是現在，放！", "why": "鳥叫讓他轉頭，家豪就能從背後偷襲"},
	]

func _prepare_hint() -> String:
	return "打倒四個人；倒下的樹超過 5 棵就輸。鳥叫開打後再放"
