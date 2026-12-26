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
	var hero_at := func(): return bird.pos + Vector3(0, 0.6, 0)
	var chop1 := func(): return tut_enemy("伐木1").pos + Vector3(0, 1.0, 0)
	var chop2 := func(): return tut_enemy("伐木2").pos + Vector3(0, 1.0, 0)
	var boss := func(): return tut_enemy("工頭").pos + Vector3(0, 1.0, 0)
	return [
		{"pic": ["hero"], "say": "這是家豪。他會自己衝去打離他最近的人。\n你是駁大莖森之神，用道具在旁邊幫他。",
			"spot": [hero_at], "r": 1.3},
		{"pic": ["who:伐木1", "plus", "who:伐木2"], "say": "伐木工一直砍樹，砍倒的樹會橫躺在地上擋路。\n砍倒超過 5 棵就輸了。",
			"spot": [chop1, chop2], "r": 1.7, "look": chop1},
		{"pic": ["key:2", "to", "icon:guide"], "say": "按 2 拿起引路點。",
			"spot": ["slot:1"], "wait": func(): return tut_selected("guide"),
			"help_after": 8.0, "help_say": "按鍵盤上的 2，或用滑鼠滾輪換到黃色小旗子。"},
		{"pic": ["icon:guide", "plus", "lmb"], "say": "準心對著伐木工旁邊的地上，按左鍵插一支旗子。\n家豪會走過去，遇到人就打。",
			"spot": [chop1], "r": 3.2, "look": chop1,
			"wait": func(): return _tut_guide_near("伐木1"),
			"help_after": 12.0, "help_say": "轉動滑鼠，讓畫面中間的圓圈對到伐木工旁邊的地面，再按左鍵。"},
		{"pic": ["icon:guide", "plus", "icon:guide"], "say": "旗子可以插好幾支，家豪照順序一支一支走。\n旗子上的數字就是順序。"},
		{"pic": ["who:伐木1", "plus", "who:工頭"], "say": "這裡的人很壯，要啄三下才倒。\n而且工頭聽到打架聲就會趕過來——正面硬打會被圍！",
			"spot": [chop1, boss], "r": 1.8, "look": chop1},
		{"pic": ["key:1", "to", "icon:chirp"], "say": "按 1 拿起鳥叫。",
			"spot": ["slot:0"], "wait": func(): return tut_selected("decoy"),
			"help_after": 8.0, "help_say": "按鍵盤上的 1，或用滑鼠滾輪換到小鳥。"},
		{"pic": ["icon:chirp", "to", "who:伐木2"], "say": "鳥叫一放下去就「啾啾」叫。附近的人停手、轉頭看 2.5 秒——\n不會走過去，但這時候他背對家豪！",
			"spot": [chop2], "r": 2.8, "look": chop2},
		{"pic": ["hero", "to", "who:伐木2", "ok"], "say": "所以要開打後、等家豪快走到人旁邊時再放：\n他一轉頭，家豪就從背後偷襲（偷襲先嚇他一跳，不會被反擊）。",
			"spot": [chop2], "r": 2.8},
		{"pic": ["who:工頭", "to", "no"], "say": "站著的樹也會擋住視線。\n從樹後面摸過去，一樣偷襲得到。",
			"spot": [boss], "r": 1.8, "look": boss},
		{"pic": ["key:Enter"], "say": "準備好了就按 Enter 開打！\n打輸了按 R 重來；按 T 再看一次教學。",
			"spot": ["start"], "wait": "start"},
	]

func _tut_guide_near(who: String) -> bool:
	var f := tut_enemy(who)
	for g in guides:
		if not g.used and flat_dist(g.pos, f.pos) < 3.6:
			return true
	return false

func _prepare_hint() -> String:
	return "打倒四個人；倒下的樹超過 5 棵就輸。鳥叫開打後再放"
