extends SceneTree
## Visual comparison notes helper (virtual monitor): Rockville's parked-car and prop blocks next to the
## VehicleBuilder cars and the St. Cloud props.   ~/.local/bin/gta-virtual-test -s tests/rockville_model_compare_test.gd -- OUT_DIR
func _initialize() -> void:
	_run.call_deferred()

func _shot(cam: Camera3D, out: String, name: String, pos: Vector3, look: Vector3) -> void:
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	await create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	print("shot %s: draw calls %d" % [name, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp"
	DirAccess.make_dir_recursive_absolute(out)
	GameConfig.start_mode = "new"
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.8).timeout
	root.get_node("Missions").abort()
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.fov = 60
	# --- cars: Rockville's parked block next to a VehicleBuilder reference placed in the next bay
	var c := TownLayout.ROCKVILLE_PARKING_LOT
	var z0 := c.z - 16.5 * 0.5
	var pc := Vector3(c.x - 2.3, 0.0, z0 + 2.75 * 2 + 1.375)
	await _shot(cam, out, "cars_3q", pc + Vector3(6.5, 2.2, 3.0), pc + Vector3(0, 0.8, 1.6))
	await _shot(cam, out, "cars_side", pc + Vector3(0.0, 1.2, 9.0), pc + Vector3(0, 0.8, 1.6))
	await _shot(cam, out, "cars_wheel", pc + Vector3(2.6, 0.5, 2.0), pc + Vector3(1.6, 0.4, 0.6))
	var lc := TownLayout.STONEYS_PARKING.get_center()
	await _shot(cam, out, "stoneys_lot", Vector3(lc.x - 7.0, 3.0, lc.y + 6.0), Vector3(lc.x - 0.3, 0.8, lc.y - 1.0))
	# --- St. Cloud story car for scale
	var car: Node3D = g.mission_car
	await _shot(cam, out, "stcloud_car_3q", car.global_position + Vector3(4.2, 2.0, -5.0), car.global_position + Vector3(0, 0.8, 0))
	# --- props: Rockville square bench / lamp vs St. Cloud bench lamp dumpster
	var sq := TownLayout.ROCKVILLE_SQUARE
	await _shot(cam, out, "rv_bench", sq + Vector3(-8.0 + 2.5, 1.4, -6.0 + 3.0), sq + Vector3(-8.0, 0.5, -6.0))
	await _shot(cam, out, "rv_lamp", sq + Vector3(9.2 - 3.0, 2.2, 8.2 - 4.0), sq + Vector3(9.2, 3.0, 8.2))
	await _shot(cam, out, "sc_lamp_dumpster", Vector3(-45.0, 2.2, 8.0), Vector3(-50.0, 1.0, 12.0))
	await _shot(cam, out, "sc_street", Vector3(-6.0, 2.2, 3.0), Vector3(-8.0, 2.0, -6.0))
	# --- new prop kit and farm vehicles
	var views := {
		"kit_hydrant": [Vector3(-487.0, 1.4, 31.8), Vector3(-490.0, 0.5, 34.4)],
		"kit_collection_box": [Vector3(-482.0, 1.8, 17.0), Vector3(-485.4, 0.9, 12.6)],
		"kit_flagpole": [Vector3(-414.0, 2.5, 44.0), Vector3(-410.0, 5.0, 38.5)],
		"kit_town_stone": [Vector3(-422.0, 1.8, 47.5), Vector3(-426.5, 0.8, 45.0)],
		"kit_square_cans": [Vector3(-421.0, 1.8, 36.0), Vector3(-424.2, 0.6, 39.8)],
		"kit_tractor": [Vector3(-530.0, 2.4, 26.0), Vector3(-535.0, 1.2, 20.0)],
		"kit_farm_truck": [Vector3(-531.0, 2.6, 39.0), Vector3(-536.5, 1.2, 33.5)],
		"kit_bales_fence": [Vector3(-523.0, 2.4, 14.0), Vector3(-532.0, 0.8, 10.5)],
		"kit_plow": [Vector3(-489.0, 3.0, 31.0), Vector3(-489.0, 1.0, 41.5)],
		"kit_coop_car": [Vector3(-446.0, 2.2, 33.0), Vector3(-452.4, 1.0, 40.5)],
		"kit_gas_stop": [Vector3(-178.0, 3.2, -2.0), Vector3(-190.0, 1.0, -16.0)],
		"kit_elevator_scale": [Vector3(-211.0, 3.5, -25.0), Vector3(-219.0, 1.0, -34.0)],
		"kit_barn_tractor": [Vector3(-274.0, 3.2, -24.0), Vector3(-282.0, 1.2, -34.0)],
		"kit_hwy_end_bales": [Vector3(-312.0, 2.6, 7.0), Vector3(-325.0, 0.8, 0.0)],
		"kit_farm_stand": [Vector3(-262.0, 2.6, 5.5), Vector3(-268.0, 1.0, 15.5)],
		"kit_stoneys_board": [Vector3(-425.0, 1.8, 13.0), Vector3(-420.6, 0.5, 9.2)],
	}
	for k in views:
		await _shot(cam, out, k, views[k][0], views[k][1])
	quit(0)
