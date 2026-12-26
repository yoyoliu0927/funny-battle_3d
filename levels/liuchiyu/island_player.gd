extends "res://scripts/player.gd"
## 全場視角一開始就要用游標。避免共用玩家進場時先鎖滑鼠，隨即又解除。
var _entering := true

func _ready() -> void:
	super()
	_entering = false

func _set_looking(on: bool) -> void:
	super(on and not _entering)
