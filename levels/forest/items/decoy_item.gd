extends "res://scripts/items/item.gd"
## 鳥叫：放下去的地方「啾啾」叫一聲，7 公尺內的伐木工、抽菸的人、工頭會停下手邊的事、站在原地轉頭看 2.5 秒。
## 不會走過去——是「打開背後」的時機道具：趁他們轉頭，讓家豪從背後偷襲。
## 放在木屋裡或門口，狼外婆也會轉頭 2.5 秒（這時候她沒在看著小紅帽）。
## 準備階段放的，開打那一刻才叫。（id 沿用 "decoy"，教學、星星、測試都認這個名字）
const Models := preload("res://levels/forest/items/models.gd")

const ATTRACT := 7.0

func _init() -> void:
	id = "decoy"
	name = "鳥叫"
	tutorial = "放下去的地方會「啾啾」叫一聲。附近的人停下手邊的事、轉頭看 2.5 秒——不會走過去。\n趁他們轉頭，讓家豪從背後偷襲。小心：抽菸的人轉頭時，手上的菸會掉在地上。\n放在木屋門口，狼外婆也會轉頭。準備階段放的，開打那一刻才叫。"
	color = Color(0.98, 0.82, 0.3)
	radius = 0.6
	icon_tex = Models.icon("chirp")      # 道具欄畫場上那個模型的樣子
	cooldown = 0.6

func placement_error(bt, p: Vector3) -> String:
	if bt.has_method("decoy_error"):
		return bt.decoy_error(p)
	return super.placement_error(bt, p)

func cast(bt, p: Vector3) -> void:
	bt.add_decoy(p)
