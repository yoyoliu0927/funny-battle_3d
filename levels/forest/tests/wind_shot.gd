extends SceneTree
## 煙圈截圖：風向牌、順風倒的火、落葉、鳥叫的聲波圈。（要開視窗）
## Godot --path . --script res://levels/forest/tests/wind_shot.gd -- <輸出資料夾>
const DT := 1.0 / 60.0

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var out := "user://forest_wind"
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	change_scene_to_file("res://levels/forest/stage_2/stage.tscn")
	for i in 10:
		await process_frame
	var bt = current_scene.get_node("Battle")
	bt.set_physics_process(false)
	bt._set_tut_step(-1)
	if bt.tut:
		bt.tut.stop()
	bt.reset()
	bt.start()
	bt.tree_cap = 99
	var sm = null
	for f in bt.enemies:
		if f.name == "抽菸1":
			sm = f
	var ti: int = bt._nearest_tree(sm.pos + Vector3(2, 0, -2), 99.0)
	bt._ignite_tree(ti, "測試")
	for i in int(1.0 / DT):
		bt.bird.t = -9999.0
		bt._step(DT)
	bt.add_decoy(bt.ground(sm.pos + Vector3(2.5, 0, 1.5)))
	for i in int(0.6 / DT):
		bt.bird.t = -9999.0
		bt._step(DT)
	# 鏡頭拉到抽菸1 附近（看得到火、鳥叫、轉頭的人）
	var cam := Camera3D.new()
	cam.fov = 60.0
	bt.world.add_child(cam)
	cam.global_position = sm.pos + Vector3(3.0, 7.5, 9.0)
	cam.look_at(sm.pos + Vector3(1.0, 0.8, -0.5), Vector3.UP)
	cam.make_current()
	bt.camera.global_transform = cam.global_transform
	for i in 20:
		bt._apply_visuals()
		bt._level_visuals()
		await process_frame
	root.get_texture().get_image().save_png(out.path_join("wind.png"))
	print("wind -> ", ProjectSettings.globalize_path(out), "  風向 ", bt.wind_dir)
	quit()
