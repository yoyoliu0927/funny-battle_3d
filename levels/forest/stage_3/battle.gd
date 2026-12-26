extends "res://levels/forest/forest_battle.gd"
## 第三小關「狼外婆的木屋」：把家豪送進木屋、救出小紅帽。
## 前兩關學的全部用上：引路點帶路、鳥叫讓人轉頭、水桶救火；新的是狼外婆——
## 狼外婆守著小紅帽，家豪直接進門會被拍出來。家豪站到門口時，在門口放鳥叫：她轉頭的 2.5 秒裡家豪溜進去救人。
## 天色會隨著小紅帽的計時慢慢變暗（傍晚→天黑）。
## 輸：小紅帽的計時走完、砍倒加燒掉超過 6 棵樹、或家豪倒下。

const DecoyItem := preload("res://levels/forest/items/decoy_item.gd")
const GuideItem := preload("res://levels/forest/items/guide_item.gd")
const BucketItem := preload("res://levels/forest/items/bucket_item.gd")

func _want_trees() -> bool:
	return true

func _tree_cap() -> int:
	return 7

func _want_smoke() -> bool:
	return true

func _want_hood() -> bool:
	return true

func _hood_cap() -> float:
	return 56.0

## 抽菸的人菸癮大：不淋濕的話，打他們的路上菸蒂就會點著樹（所以這關要用水桶）
func _butt_every() -> float:
	return 3.5

func _look_k() -> float:
	return clampf(dinner / _hood_cap(), 0.0, 1.0)

func _make_items() -> Array:
	return [
		DecoyItem.new().uses_shared(3),
		GuideItem.new().uses_shared(5),
		BucketItem.new().uses(1, 2),
	]

func _enemy_specs() -> Array:
	return [
		{"name": "伐木1", "hud_name": "伐木1", "kind": "chopper", "route": [Vector3(-10.5, 0, 3.0)], "hp": 4.5,
			"speed": 1.4, "hears_noise": false, "vision_range": 6.0, "vision_deg": 55},
		{"name": "伐木2", "hud_name": "伐木2", "kind": "chopper", "route": [Vector3(10.0, 0, -4.5)], "hp": 4.5,
			"speed": 1.4, "hears_noise": false, "vision_range": 6.0, "vision_deg": 55},
		{"name": "抽菸1", "hud_name": "抽菸1", "kind": "smoker", "route": [Vector3(8.0, 0, 1.5)], "yaw": 0.6, "hp": 4.5,
			"speed": 1.35, "hears_noise": false, "vision_range": 6.0, "vision_deg": 55},
		{"name": "狼外婆", "hud_name": "狼外婆", "kind": "wolf",
			"route": [Vector3(0.2, 0, -0.9)], "yaw": 0.0, "hp": 5.0, "speed": 1.15, "reach": 1.65,
			"hears_noise": false, "vision_range": 3.2, "vision_deg": 65, "bar_y": 2.9},
	]

## 新手教學：只講這一關新的東西——狼外婆。前兩關學過的不再重講。
func _tutorial_steps() -> Array:
	return [
		{"item": "guide", "at": ground(Vector3(0.0, 0, 3.2)), "r": 1.4, "why": "把家豪帶到木屋門口，小紅帽在裡面"},
		{"item": "bucket", "at": ground(Vector3(8.0, 0, 1.5)), "r": 2.0, "why": "先淋濕抽菸的人旁邊"},
		{"start": true, "say": "開始，其他的旗子你決定"},
		{"run": true, "slow": true, "item": "decoy", "at": _tut_wolf, "r": 1.6, "act": "就是現在，放！", "why": "狼外婆轉頭看，家豪就趁機溜進去"},
	]

## 引導：家豪走到木屋門口、狼外婆還守著的時候，鳥叫放在門口；時機沒到＝null
func _tut_wolf() -> Variant:
	if hood_saved or not _wolf_guarding() or not bird.alive() or flat_dist(bird.pos, escape_point) > 3.5:
		return null
	return ground(Vector3(0, 0, 4.0))

func _objectives() -> Array:
	return [
		{"id": "hood", "text": "救出小紅帽"},
		{"id": "burnt_le_0", "text": "一棵樹都沒燒掉（水桶）", "end": true},
		{"id": "chop", "text": "小紅帽得救前打倒伐木的人"},
	]

func _prepare_hint() -> String:
	return "小紅帽有倒數！砍倒加燒掉的樹超過 7 棵就輸"      # 目標（救出小紅帽）寫在左上角的目標卡，這裡只補提醒和輸的條件
