extends "res://levels/forest/forest_battle.gd"
## 第二小關「煙圈」：三個抽菸的人各彈菸蒂，菸蒂幾秒後點著附近的樹，火還會延燒。
## 新道具：水桶。準備階段先把抽菸的人旁邊淋濕（點不著），開打後留幾桶救火。
## 有風：每 14 秒換一次方向，火只往下風處延燒、燒得比較遠——水桶要潑在「火會燒過去的地方」。
## 輸：砍倒加燒掉超過 6 棵樹，或家豪倒下。

const DecoyItem := preload("res://levels/forest/items/decoy_item.gd")
const GuideItem := preload("res://levels/forest/items/guide_item.gd")
const BucketItem := preload("res://levels/forest/items/bucket_item.gd")

func _want_trees() -> bool:
	return true

func _tree_cap() -> int:
	return 6

func _want_smoke() -> bool:
	return true

func _want_wind() -> bool:
	return true

## 這裡的人菸癮大：每 4.5 秒一根
func _butt_every() -> float:
	return 4.5

func _make_items() -> Array:
	return [
		DecoyItem.new().uses_shared(2),
		GuideItem.new().uses_shared(5),
		BucketItem.new().uses(1, 2),      # 準備階段 1 桶先淋濕、開打後 2 桶救火
	]

func _enemy_specs() -> Array:
	return [
		{"name": "抽菸1", "hud_name": "抽菸1", "kind": "smoker", "route": [Vector3(-7.0, 0, 1.5)], "yaw": 0.4,
			"hp": 4.5, "speed": 1.35, "hears_noise": false, "vision_range": 6.0, "vision_deg": 55},
		{"name": "抽菸2", "hud_name": "抽菸2", "kind": "smoker", "route": [Vector3(7.5, 0, -2.0)], "yaw": 2.2,
			"hp": 4.5, "speed": 1.35, "hears_noise": false, "vision_range": 6.0, "vision_deg": 55},
		{"name": "抽菸3", "hud_name": "抽菸3", "kind": "smoker", "route": [Vector3(0.0, 0, -7.0)], "yaw": 1.2,
			"hp": 4.5, "speed": 1.35, "hears_noise": false, "vision_range": 6.0, "vision_deg": 55},
		{"name": "伐木1", "hud_name": "伐木1", "kind": "chopper", "route": [Vector3(-10.0, 0, -8.5)], "hp": 4.5,
			"speed": 1.4, "hears_noise": false, "vision_range": 6.0, "vision_deg": 55},
	]

func _objectives() -> Array:
	return [
		{"id": "all", "text": "打倒所有人"},
		{"id": "burnt_le_0", "text": "一棵樹都沒燒掉", "end": true},
		{"id": "hp_ge_4", "text": "家豪還剩 2 顆心以上", "end": true},
	]

func _tutorial_steps() -> Array:
	return [
		{"item": "bucket", "at": ground(Vector3(-7.0, 0, 1.5)), "r": 2.0, "why": "先淋濕抽菸的人旁邊，菸蒂就點不著樹"},
		{"start": true, "say": "開始，小心別的樹著火"},
		{"run": true, "slow": true, "item": "bucket", "at": tut_fire, "r": 2.2, "act": "潑水！", "why": "樹著火了，潑水就能救回來"},
	]

func _prepare_hint() -> String:
	return "砍倒加燒掉的樹超過 6 棵就輸"
