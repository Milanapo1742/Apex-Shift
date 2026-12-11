extends Node3D

var camera: Camera3D
var raycast: RayCast3D
var hand_prop: MeshInstance3D
var world_ref: Node3D
var car_ref: Node3D
var sound_ref: Node

var player_pitch: float = -0.05
var current_target: Area3D = null
var current_fov: float = 65.0
var cam_heading: float = 0.0
var mouse_down: bool = false

func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 65.0
	camera.near = 0.12
	camera.far = 750.0
	add_child(camera)

	raycast = RayCast3D.new()
	raycast.target_position = Vector3(0.0, 0.0, -3.6)
	raycast.collision_mask = 2
	raycast.collide_with_areas = true
	raycast.collide_with_bodies = false
	camera.add_child(raycast)

	hand_prop = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, 0.14, 0.34)
	hand_prop.mesh = bm
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color("#dc2626")
	hm.metallic = 0.6
	hm.roughness = 0.35
	hand_prop.material_override = hm
	hand_prop.position = Vector3(0.32, -0.26, -0.48)
	hand_prop.visible = false
	camera.add_child(hand_prop)

func setup(p_world: Node3D, p_car: Node3D, p_sound: Node) -> void:
	world_ref = p_world
	car_ref = p_car
	sound_ref = p_sound

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			mouse_down = mb.pressed
			if mb.pressed and GameState.mode == "foot" and not GameState.has_any_modal():
				if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
					Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
					GameState.pointer_captured = true
					GameState.state_changed.emit()

	elif event is InputEventMouseMotion:
		if GameState.mode == "foot" and not GameState.has_any_modal():
			if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED or mouse_down:
				var mm := event as InputEventMouseMotion
				var sens: float = 0.0024
				GameState.save["playerYaw"] = float(GameState.save["playerYaw"]) - mm.relative.x * sens
				player_pitch = clampf(player_pitch - mm.relative.y * sens, -1.25, 1.25)

	elif event is InputEventKey and event.pressed and not event.echo:
		var ek := event as InputEventKey
		var code: int = ek.physical_keycode

		if code == KEY_TAB or code == KEY_M:
			if GameState.mode in ["foot", "driving"]:
				GameState.toggle_phone()
				get_viewport().set_input_as_handled()
			return

		if code == KEY_ESCAPE:
			if GameState.has_any_modal():
				GameState.close_modals()
			elif Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
				GameState.pointer_captured = false
				GameState.state_changed.emit()
			return

		if GameState.mode == "highway_cinematic":
			if code == KEY_SPACE or code == KEY_E:
				GameState.finish_highway_fast_travel()
			return

		if GameState.has_any_modal():
			return

		if code == KEY_BACKSPACE and not GameState.active_race.is_empty():
			GameState.abandon_race()
			return

		if code == KEY_E:
			if GameState.mode == "foot":
				_trigger_foot_interact()
			elif GameState.mode == "driving":
				_trigger_driving_interact()
		elif code == KEY_F and GameState.mode == "foot":
			_toggle_hood_or_trunk_targeted()
		elif code == KEY_Q and GameState.mode == "foot":
			_drop_or_return_held_item()
		elif code == KEY_C and GameState.mode == "driving":
			GameState.camera_view = "hood" if GameState.camera_view == "chase" else "chase"
			GameState.state_changed.emit()
		elif code == KEY_L and GameState.mode == "driving":
			GameState.headlights_on = not GameState.headlights_on
			GameState.state_changed.emit()
		elif code == KEY_R and GameState.mode == "driving":
			_recover_car()

func step_foot(dt: float) -> void:
	var move_fwd: float = (1.0 if (Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)) else 0.0) - (1.0 if (Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) else 0.0)
	var move_right: float = (1.0 if (Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) else 0.0) - (1.0 if (Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)) else 0.0)
	var speed: float = 8.2 if Input.is_physical_key_pressed(KEY_SHIFT) else 4.8

	var pyaw: float = float(GameState.save["playerYaw"])
	var px: float = float(GameState.save["playerX"])
	var py: float = float(GameState.save.get("playerY", 0.0))
	var pz: float = float(GameState.save["playerZ"])
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state

	if space_state:
		var qg := PhysicsRayQueryParameters3D.create(Vector3(px, py + 1.4, pz), Vector3(px, py - 3.5, pz), 1)
		var hg: Dictionary = space_state.intersect_ray(qg)
		if not hg.is_empty() and float(hg["normal"].y) >= 0.45:
			py = lerpf(py, float(hg["position"].y), minf(1.0, dt * 18.0))
		elif world_ref.custom_map_active:
			py = maxf(world_ref.custom_map_bounds.position.y - 25.0, py - 9.8 * dt)
		else:
			py = lerpf(py, 0.0, minf(1.0, dt * 15.0))
		GameState.save["playerY"] = py

	if not GameState.has_any_modal():
		var sin_y: float = sin(pyaw)
		var cos_y: float = cos(pyaw)
		var fwd_x: float = -sin_y
		var fwd_z: float = -cos_y
		var right_x: float = cos_y
		var right_z: float = -sin_y

		var dx: float = fwd_x * move_fwd + right_x * move_right
		var dz: float = fwd_z * move_fwd + right_z * move_right
		var vlen: float = Vector2(dx, dz).length()
		if vlen > 0.001:
			dx = (dx / vlen) * speed * dt
			dz = (dz / vlen) * speed * dt
			var nx: float = px + dx
			var nz: float = pz + dz
			if not world_ref.custom_map_active:
				nx = clampf(nx, -260.0, 310.0)
				nz = clampf(nz, -200.0, 200.0)
				if not world_ref.collides_point(nx, pz, 0.45):
					px = nx
				if not world_ref.collides_point(px, nz, 0.45):
					pz = nz
			else:
				if space_state:
					var mdir := Vector3(dx, 0.0, dz).normalized()
					var origin := Vector3(px, py + 0.95, pz)
					var qw := PhysicsRayQueryParameters3D.create(origin, origin + mdir * 0.55, 1)
					var hw: Dictionary = space_state.intersect_ray(qw)
					if not hw.is_empty() and absf(float(hw["normal"].y)) < 0.55:
						var hn := Vector2(float(hw["normal"].x), float(hw["normal"].z)).normalized()
						var d2 := Vector2(dx, dz)
						var into: float = d2.dot(hn)
						if into < 0.0:
							d2 -= hn * into
						nx = px + d2.x
						nz = pz + d2.y
				if world_ref.is_inside_custom_bounds(nx, py, nz):
					px = nx
					pz = nz
			GameState.save["playerX"] = px
			GameState.save["playerZ"] = pz

	camera.position = Vector3(px, py + 1.66, pz)
	camera.rotation = Vector3(player_pitch, pyaw, 0.0)
	current_fov = lerpf(current_fov, 65.0, minf(1.0, dt * 8.0))
	camera.fov = current_fov

	# Held hand viewmodel
	if GameState.held_tool != "none" or GameState.held_part_id != "":
		hand_prop.visible = true
		var mat := hand_prop.material_override as StandardMaterial3D
		if GameState.held_part_id != "" and GameData.PARTS_CATALOG.has(GameState.held_part_id):
			mat.albedo_color = GameData.color_from_rgb_int(int(GameData.PARTS_CATALOG[GameState.held_part_id]["colorHex"]))
			hand_prop.scale = Vector3(1.5, 1.1, 1.1)
		else:
			mat.albedo_color = Color("#0284c7") if GameState.held_tool == "impact" else Color("#dc2626")
			hand_prop.scale = Vector3(0.7, 0.6, 1.4)
	else:
		hand_prop.visible = false

	# Raycast
	raycast.force_raycast_update()
	current_target = null
	GameState.current_prompt = {}

	if raycast.is_colliding():
		var col := raycast.get_collider()
		if col is Area3D:
			current_target = col as Area3D
			GameState.current_prompt = _build_prompt_for_target(current_target)
			var kind: String = str(current_target.get_meta("interact_kind", ""))
			if kind == "slot" and (mouse_down or Input.is_physical_key_pressed(KEY_E)) and (GameState.held_tool == "ratchet" or GameState.held_tool == "impact"):
				var slot_key: String = str(current_target.get_meta("slot_key", ""))
				var slot: Dictionary = GameState.save["car"]["slots"].get(slot_key, {})
				if str(slot.get("partId", "")) != "":
					var step_time: float = 0.14 if GameState.held_tool == "impact" else 0.36
					GameState.bolt_progress += dt / step_time
					if GameState.bolt_progress >= 1.0:
						GameState.bolt_progress = 0.0
						_interact_with_car_slot(slot_key, true)
					if not GameState.current_prompt.is_empty():
						GameState.current_prompt["holdProgress"] = minf(1.0, GameState.bolt_progress)
				else:
					GameState.bolt_progress = 0.0
			else:
				GameState.bolt_progress = 0.0
	else:
		GameState.bolt_progress = 0.0

	car_ref.set_lights(false, false, false)

func step_driving_camera(dt: float) -> void:
	hand_prop.visible = false
	var car: Dictionary = GameState.save["car"]
	var cx: float = float(car["x"])
	var cy: float = float(car.get("y", 0.0))
	var cz: float = float(car["z"])
	var cyaw: float = float(car["yaw"])
	var fwd_x: float = sin(cyaw)
	var fwd_z: float = cos(cyaw)
	var slope_y: float = car_ref.slope_fwd_y

	if GameState.camera_view == "hood":
		var pos := Vector3(cx + fwd_x * 0.25, cy + 1.28 + slope_y * 0.25, cz + fwd_z * 0.25)
		var tgt := Vector3(cx + fwd_x * 16.0, cy + 1.05 + slope_y * 16.0, cz + fwd_z * 16.0)
		camera.look_at_from_position(pos, tgt, Vector3.UP)
	else:
		var fwd_speed: float = car_ref.vel_x * fwd_x + car_ref.vel_z * fwd_z
		var target_cam_yaw: float = cyaw
		if GameState.speed_ms > 4.0 and fwd_speed > 1.0:
			var vel_yaw: float = atan2(car_ref.vel_x, car_ref.vel_z)
			target_cam_yaw = lerp_angle(cyaw, vel_yaw, 0.42)
		cam_heading = lerp_angle(cam_heading, target_cam_yaw, 1.0 - exp(-7.2 * dt))

		var cam_fwd_x: float = sin(cam_heading)
		var cam_fwd_z: float = cos(cam_heading)
		var nitro_pull: float = 0.85 if GameState.nitro_active else 0.0
		var shift_kick: float = -0.32 if GameState.is_shifting else 0.0
		var chase_dist: float = 5.8 + minf(1.9, GameState.speed_ms * 0.032) + nitro_pull + shift_kick
		var slope_cam_off: float = clampf(slope_y * chase_dist * 0.65, -2.0, 2.2)
		var chase_height: float = 2.26 - (0.14 if GameState.nitro_active else 0.0) - slope_cam_off
		var desired := Vector3(cx - cam_fwd_x * chase_dist, cy + chase_height, cz - cam_fwd_z * chase_dist)

		var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		if space_state and world_ref.custom_map_active:
			var pivot := Vector3(cx, cy + 1.35, cz)
			var qcam := PhysicsRayQueryParameters3D.create(pivot, desired, 1)
			var hcam: Dictionary = space_state.intersect_ray(qcam)
			if not hcam.is_empty():
				var hp: Vector3 = hcam["position"]
				var dir_to_cam: Vector3 = (desired - pivot).normalized()
				desired = hp - dir_to_cam * 0.45

		camera.position = camera.position.lerp(desired, 1.0 - exp(-10.5 * dt))

		# Subtle high-speed / nitro camera rumble
		var speed_rumble: float = clampf((float(GameState.speed_kmh) - 125.0) / 90.0, 0.0, 1.0) * 0.025 + (0.028 if GameState.nitro_active else 0.0)
		if speed_rumble > 0.001:
			camera.position += Vector3(randf_range(-1.0, 1.0) * speed_rumble, randf_range(-0.6, 0.6) * speed_rumble, 0.0)

		var tgt := Vector3(cx + fwd_x * 4.8, cy + 1.05 + slope_y * 3.8, cz + fwd_z * 4.8)
		camera.look_at(tgt, Vector3.UP)

	var target_fov: float = 63.0 + minf(18.0, (float(GameState.speed_kmh) / 185.0) * 18.0) + (6.5 if GameState.nitro_active else 0.0) - (1.8 if GameState.is_shifting else 0.0)
	current_fov = lerpf(current_fov, target_fov, minf(1.0, dt * 6.8))
	camera.fov = current_fov

	# Highway prompt
	if GameState.active_race.is_empty() and GameState.active_delivery.is_empty() and GameState.highway_cooldown <= 0.0 and GameState.highway_prompt_district == "":
		for g in GameData.HIGHWAY_GATES:
			if Vector2(cx - float(g["x"]), cz - float(g["z"])).length() < 11.0:
				GameState.highway_prompt_district = str(g["id"])
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
				GameState.state_changed.emit()
				break

	# Driving prompt
	GameState.current_prompt = {}
	if not GameState.active_delivery.is_empty():
		var m: Dictionary = GameState.active_delivery["mission"]
		var is_pick: bool = str(GameState.active_delivery["phase"]) == "to_pickup"
		var tx: float = float(m["pickupX"] if is_pick else m["dropoffX"])
		var tz: float = float(m["pickupZ"] if is_pick else m["dropoffZ"])
		if Vector2(cx - tx, cz - tz).length() < 11.0 and is_pick:
			GameState.current_prompt = {
				"title": str(m["pickupLabel"]),
				"subtitle": "",
				"actionHint": "[E] Cargar paquete de entrega"
			}
	elif GameState.active_race.is_empty():
		var nr: Dictionary = _find_nearby_race_start()
		if not nr.is_empty():
			GameState.current_prompt = {
				"title": str(nr["name"]),
				"subtitle": "Premio: $%d · %s" % [int(nr["rewardMoney"]), "Solo Noche" if bool(nr["nightOnly"]) else "Circuito Oficial"],
				"actionHint": "[E] Iniciar carrera"
			}

func _drop_or_return_held_item() -> void:
	if GameState.held_tool != "none":
		GameState.held_tool = "none"
		sound_ref.play_clunk()
		GameState.show_toast("Herramienta guardada en su caja.")
		return
	if GameState.held_part_id != "":
		var gx: float = float(GameData.WORLD_LOCATIONS["garage"]["x"])
		var gz: float = float(GameData.WORLD_LOCATIONS["garage"]["z"])
		var dist: float = Vector2(float(GameState.save["playerX"]) - gx, float(GameState.save["playerZ"]) - gz).length()
		var shelf: Array = GameState.save["car"]["garageShelfParts"]
		if dist < 12.0 and shelf.size() < 8:
			shelf.append(GameState.held_part_id)
			GameState.held_part_id = ""
			GameState.shelf_updated.emit()
			sound_ref.play_clunk()
			GameState.show_toast("Pieza apoyada en la estantería del taller.")
			GameState.save_game()
			GameState.state_changed.emit()
		else:
			GameState.show_toast("Llevá la pieza al baúl del auto o a la estantería del taller.")

func _toggle_hood_or_trunk_targeted() -> void:
	if not current_target:
		return
	var kind: String = str(current_target.get_meta("interact_kind", ""))
	if kind == "hood":
		GameState.save["car"]["hoodOpen"] = not bool(GameState.save["car"]["hoodOpen"])
		sound_ref.play_clunk()
		GameState.save_game()
	elif kind == "trunk" or kind == "trunk_bay":
		GameState.save["car"]["trunkOpen"] = not bool(GameState.save["car"]["trunkOpen"])
		sound_ref.play_clunk()
		GameState.save_game()

func _trigger_foot_interact() -> void:
	if not current_target:
		return
	var kind: String = str(current_target.get_meta("interact_kind", ""))
	var car: Dictionary = GameState.save["car"]

	if kind == "npc_nico":
		if not bool(GameState.save.get("debtCollected", false)):
			GameState.save["debtCollected"] = true
			GameState.save["money"] = int(GameState.save["money"]) + 700
			GameState.save["narrativeStage"] = "buy_first_car"
			sound_ref.play_cash()
			GameState.gps_target = {
				"x": float(GameData.WORLD_LOCATIONS["usedCarLot"]["x"]),
				"z": float(GameData.WORLD_LOCATIONS["usedCarLot"]["z"]),
				"label": "Lote de Usados"
			}
			GameState.show_toast("Nico pagó su deuda: +$700. Andá al Lote de Usados.")
			GameState.save_game()
			GameState.state_changed.emit()
		else:
			GameState.show_toast("Nico: \"Ya estamos a mano, cuidá ese auto nuevo.\"")
		return

	if kind == "npc_dealer":
		if not bool(car.get("owned", false)):
			if GameState.switch_or_buy_car("coupe_84", false):
				sound_ref.play_cash()
				GameState.gps_target = {
					"x": float(GameData.WORLD_LOCATIONS["garage"]["x"]),
					"z": float(GameData.WORLD_LOCATIONS["garage"]["z"]),
					"label": "Tu Taller"
				}
				GameState.show_toast("¡Compraste el Coupé 84! Subí con [E] o cambiá de auto en [TAB] -> Mi Auto.")
			else:
				GameState.show_toast("Necesitás $650. Cobrale primero a Nico en la esquina.")
		else:
			if not GameState.phone_open:
				GameState.toggle_phone()
			GameState.show_toast("Revisá la pestaña 'Mi Auto' en el celular para elegir o probar otro vehículo.")
		return

	if kind == "car_door":
		if not bool(car.get("owned", false)):
			GameState.show_toast("Primero comprale el auto al vendedor ($650).")
			return
		if GameState.held_part_id != "" or GameState.held_tool != "none":
			GameState.show_toast("Dejá las manos libres [Q] o guardá la pieza en el baúl antes de manejar.")
			return
		_enter_car()
		return

	if kind == "hood":
		car["hoodOpen"] = not bool(car.get("hoodOpen", false))
		sound_ref.play_clunk()
		GameState.save_game()
		return

	if kind == "trunk":
		car["trunkOpen"] = not bool(car.get("trunkOpen", false))
		sound_ref.play_clunk()
		GameState.save_game()
		return

	if kind == "trunk_bay":
		if not bool(car.get("trunkOpen", false)):
			car["trunkOpen"] = true
			sound_ref.play_clunk()
			return
		if GameState.held_part_id != "":
			var tp: Array = car["trunkParts"]
			if tp.size() >= 3:
				GameState.show_toast("El baúl está lleno (máx. 3 piezas).")
				return
			tp.append(GameState.held_part_id)
			GameState.held_part_id = ""
			sound_ref.play_clunk()
			GameState.show_toast("Pieza guardada en el baúl.")
			GameState.save_game()
			GameState.state_changed.emit()
		return

	if kind == "trunk_item":
		if not bool(car.get("trunkOpen", false)):
			return
		var idx: int = int(str(current_target.get_meta("slot_key", "0")))
		if GameState.held_part_id != "" or GameState.held_tool != "none":
			GameState.show_toast("Tenés las manos ocupadas. Presioná [Q] para soltar.")
			return
		var tp: Array = car["trunkParts"]
		if idx >= 0 and idx < tp.size():
			var pid: String = str(tp[idx])
			tp.remove_at(idx)
			GameState.held_part_id = pid
			sound_ref.play_clunk()
			GameState.show_toast("Agarraste: %s" % str(GameData.PARTS_CATALOG[pid]["shortName"]))
			GameState.save_game()
			GameState.state_changed.emit()
		return

	if kind == "tool_box":
		var tid: String = str(current_target.get_meta("tool_id", "none"))
		if tid == "caliper":
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			GameState.calibration_open = true
			GameState.state_changed.emit()
			return
		if tid == "paint":
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			GameState.paint_open = true
			GameState.state_changed.emit()
			return
		if tid == "jack":
			var near_car: bool = Vector2(float(GameState.save["playerX"]) - float(car["x"]), float(GameState.save["playerZ"]) - float(car["z"])).length() < 8.5
			if not near_car:
				GameState.show_toast("Traé el auto al taller para usar el gato hidráulico.")
				return
			car["jacked"] = not bool(car.get("jacked", false))
			sound_ref.play_clunk()
			GameState.show_toast("Auto elevado en el gato." if bool(car["jacked"]) else "Auto bajado al suelo.")
			GameState.save_game()
			GameState.state_changed.emit()
			return
		if GameState.held_part_id != "":
			GameState.show_toast("Primero dejá la pieza que tenés en las manos [Q].")
			return
		GameState.held_tool = "none" if GameState.held_tool == tid else tid
		sound_ref.play_clunk()
		GameState.state_changed.emit()
		return

	if kind == "shelf_slot":
		var idx: int = int(current_target.get_meta("shelf_index", 0))
		var shelf: Array = car["garageShelfParts"]
		if GameState.held_part_id != "":
			if shelf.size() >= 8:
				GameState.show_toast("Estantería llena.")
				return
			shelf.append(GameState.held_part_id)
			GameState.held_part_id = ""
			GameState.shelf_updated.emit()
			sound_ref.play_clunk()
			GameState.save_game()
			GameState.state_changed.emit()
		elif GameState.held_tool == "none" and idx >= 0 and idx < shelf.size():
			var pid: String = str(shelf[idx])
			shelf.remove_at(idx)
			GameState.held_part_id = pid
			GameState.shelf_updated.emit()
			sound_ref.play_clunk()
			GameState.show_toast("Agarraste: %s" % str(GameData.PARTS_CATALOG[pid]["shortName"]))
			GameState.save_game()
			GameState.state_changed.emit()
		return

	if kind == "shop_part":
		var pid: String = str(current_target.get_meta("part_id", ""))
		if not GameData.PARTS_CATALOG.has(pid):
			return
		var spec: Dictionary = GameData.PARTS_CATALOG[pid]
		if GameState.held_part_id != "" or GameState.held_tool != "none":
			GameState.show_toast("Dejá las manos libres primero (guardá la pieza en el baúl).")
			return
		var unlocked: Array = GameState.save.get("unlockedParts", [])
		if str(spec["shop"]) == "underground" and not unlocked.has(pid):
			GameState.show_toast("Pieza restringida: ganá primero la carrera nocturna del Puerto.")
			return
		if int(GameState.save["money"]) < int(spec["price"]):
			GameState.show_toast("Te faltan $%d para %s." % [int(spec["price"]) - int(GameState.save["money"]), str(spec["shortName"])])
			return
		GameState.save["money"] = int(GameState.save["money"]) - int(spec["price"])
		GameState.held_part_id = pid
		sound_ref.play_cash()
		GameState.show_toast("Compraste %s. Guardala en el baúl del auto." % str(spec["shortName"]))
		GameState.save_game()
		GameState.state_changed.emit()
		return

	if kind == "slot":
		_interact_with_car_slot(str(current_target.get_meta("slot_key", "")), false)
		return

	if kind == "workshop_board":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		GameState.calibration_open = true
		GameState.state_changed.emit()

func _interact_with_car_slot(slot_key: String, is_hold_complete: bool) -> void:
	var car: Dictionary = GameState.save["car"]
	var slot: Dictionary = car["slots"][slot_key]
	var is_wheel: bool = slot_key.begins_with("wheel_")
	var is_engine_bay: bool = slot_key == "engine" or slot_key == "turbo"
	var is_trunk_bay: bool = slot_key == "nitro"

	if is_engine_bay and not bool(car.get("hoodOpen", false)):
		GameState.show_toast("Abrí el capó primero [F].")
		return
	if is_trunk_bay and not bool(car.get("trunkOpen", false)):
		GameState.show_toast("Abrí el baúl primero [F].")
		return
	if (is_wheel or slot_key == "suspension" or slot_key == "brakes") and not bool(car.get("jacked", false)):
		GameState.show_toast("Levantá el auto con el Gato Hidráulico del taller primero.")
		return

	var pid: String = str(slot.get("partId", ""))
	if pid == "":
		if GameState.held_part_id == "":
			GameState.show_toast("Bahía vacía (%s). Traé una pieza compatible." % str(GameData.SLOT_LABELS.get(slot_key, slot_key)))
			return
		var spec: Dictionary = GameData.PARTS_CATALOG[GameState.held_part_id]
		if str(spec["category"]) != str(GameData.SLOT_CATEGORY_MAP[slot_key]):
			GameState.show_toast("Esa pieza no encaja en %s." % str(GameData.SLOT_LABELS[slot_key]))
			return
		slot["partId"] = spec["id"]
		slot["boltsMax"] = GameData.SLOT_BOLTS_MAX[slot_key]
		slot["boltsTight"] = 0
		GameState.held_part_id = ""
		if float(spec["nitroCap"]) > 0.0:
			car["nitroCharge"] = float(spec["nitroCap"])
		sound_ref.play_clunk()
		GameState.show_toast("%s presentada. Ahora apretá los pernos con la llave." % str(spec["shortName"]))
		GameState.save_game()
		GameState.state_changed.emit()
		return

	if int(slot["boltsTight"]) == 0 and GameState.held_tool == "none" and GameState.held_part_id == "":
		GameState.held_part_id = pid
		slot["partId"] = ""
		sound_ref.play_clunk()
		GameState.show_toast("Desmontaste %s." % str(GameData.PARTS_CATALOG[pid]["shortName"]))
		GameState.save_game()
		GameState.state_changed.emit()
		return

	if GameState.held_tool == "ratchet" or GameState.held_tool == "impact":
		if GameState.held_tool == "impact" and not is_wheel and slot_key != "suspension" and slot_key != "brakes":
			GameState.show_toast("La llave de impacto es para ruedas y chasis; usá la carraca en el motor.")
			return
		if not is_hold_complete:
			return
		if Input.is_physical_key_pressed(KEY_SHIFT):
			if int(slot["boltsTight"]) > 0:
				slot["boltsTight"] = int(slot["boltsTight"]) - 1
				sound_ref.play_impact() if GameState.held_tool == "impact" else sound_ref.play_ratchet()
		elif int(slot["boltsTight"]) < int(slot["boltsMax"]):
			slot["boltsTight"] = int(slot["boltsTight"]) + 1
			sound_ref.play_impact() if GameState.held_tool == "impact" else sound_ref.play_ratchet()
		else:
			slot["boltsTight"] = int(slot["boltsTight"]) - 1
			sound_ref.play_impact() if GameState.held_tool == "impact" else sound_ref.play_ratchet()
		GameState.save_game()
		GameState.state_changed.emit()
		return

	if int(slot["boltsTight"]) > 0:
		GameState.show_toast("Usá la Caja de Llaves o Impacto del taller para aflojar (%d/%d)." % [int(slot["boltsTight"]), int(slot["boltsMax"])])

func _enter_car() -> void:
	var w: Dictionary = GameState.get_weather_now()
	var perf: Dictionary = GameState.get_perf_now()
	var issues: Array = perf["drivableIssues"]
	if issues.size() > 0 and str(issues[0]).contains("Falta"):
		GameState.show_toast("No podés manejar todavía: %s" % str(issues[0]))
		return
	var car: Dictionary = GameState.save["car"]
	if bool(car.get("jacked", false)):
		GameState.show_toast("Bajá el auto del gato hidráulico antes de subir.")
		return
	car["hoodOpen"] = false
	car["trunkOpen"] = false
	GameState.mode = "driving"
	cam_heading = float(car["yaw"])
	GameState.speed_ms = 0.0
	GameState.speed_kmh = 0
	GameState.drift_angle_deg = 0.0
	car_ref.vel_x = 0.0
	car_ref.vel_z = 0.0
	car_ref.reset_gearbox()
	GameState.headlights_on = bool(w["isNight"]) or str(w["condition"]) == "fog"
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	GameState.pointer_captured = false
	sound_ref.play_clunk()
	GameState.state_changed.emit()

func _exit_car() -> void:
	if absf(GameState.speed_ms) > 2.5:
		GameState.show_toast("Frená el auto por completo para bajar.")
		return
	var car: Dictionary = GameState.save["car"]
	var cyaw: float = float(car["yaw"])
	GameState.save["playerX"] = float(car["x"]) + cos(cyaw) * 1.65
	GameState.save["playerY"] = float(car.get("y", 0.0))
	GameState.save["playerZ"] = float(car["z"]) - sin(cyaw) * 1.65
	GameState.save["playerYaw"] = cyaw
	GameState.mode = "foot"
	GameState.speed_ms = 0.0
	GameState.speed_kmh = 0
	car_ref.vel_x = 0.0
	car_ref.vel_y = 0.0
	car_ref.vel_z = 0.0
	car_ref.reset_gearbox()
	sound_ref.update_tire_screech(false, 0.0)
	sound_ref.play_clunk()
	GameState.save_game()
	GameState.state_changed.emit()

func _trigger_driving_interact() -> void:
	var car: Dictionary = GameState.save["car"]
	var cx: float = float(car["x"])
	var cz: float = float(car["z"])
	if not GameState.active_delivery.is_empty():
		var m: Dictionary = GameState.active_delivery["mission"]
		var is_pick: bool = str(GameState.active_delivery["phase"]) == "to_pickup"
		var tx: float = float(m["pickupX"] if is_pick else m["dropoffX"])
		var tz: float = float(m["pickupZ"] if is_pick else m["dropoffZ"])
		if Vector2(cx - tx, cz - tz).length() < 11.0 and is_pick:
			GameState.active_delivery["phase"] = "to_dropoff"
			GameState.gps_target = {
				"x": float(m["dropoffX"]),
				"z": float(m["dropoffZ"]),
				"label": "Entregar: %s" % str(m["dropoffLabel"])
			}
			sound_ref.play_clunk()
			GameState.show_toast("Caja cargada. Llevála a %s" % str(m["dropoffLabel"]))
			GameState.state_changed.emit()
			return

	if GameState.active_race.is_empty():
		var nr: Dictionary = _find_nearby_race_start()
		if not nr.is_empty():
			_try_start_race(nr)
			return

	_exit_car()

func _find_nearby_race_start() -> Dictionary:
	var car: Dictionary = GameState.save["car"]
	var cx: float = float(car["x"])
	var cz: float = float(car["z"])
	for r in GameData.RACES_CATALOG:
		if Vector2(cx - float(r["startX"]), cz - float(r["startZ"])).length() < 14.0:
			return r
	return {}

func _try_start_race(def: Dictionary) -> void:
	var w: Dictionary = GameState.get_weather_now()
	var perf: Dictionary = GameState.get_perf_now()
	var issues: Array = perf["drivableIssues"]
	if issues.size() > 0:
		GameState.show_toast("Revisá el auto antes de correr: %s" % str(issues[0]))
		return
	if bool(def["nightOnly"]) and not bool(w["isNight"]):
		GameState.show_toast("Esta carrera clandestina solo corre de noche (20:00 - 06:00).")
		return
	if int(GameState.save["reputation"]) < int(def["minRep"]):
		GameState.show_toast("Necesitás %d REP para esta carrera." % int(def["minRep"]))
		return
	if int(GameState.save["money"]) < int(def["entryFee"]):
		GameState.show_toast("La inscripción cuesta $%d." % int(def["entryFee"]))
		return

	GameState.save["money"] = int(GameState.save["money"]) - int(def["entryFee"])
	var car: Dictionary = GameState.save["car"]
	car["x"] = float(def["startX"])
	car["z"] = float(def["startZ"])
	car["yaw"] = float(def["startYaw"])
	GameState.speed_ms = 0.0
	car_ref.vel_x = 0.0
	car_ref.vel_z = 0.0
	car_ref.reset_gearbox()

	var rivals: Array = []
	var rnames: Array = def["rivalNames"]
	var syaw: float = float(def["startYaw"])
	for idx in range(rnames.size()):
		var lat: float = 3.0 if idx == 0 else -3.0
		var rx: float = float(def["startX"]) + cos(syaw) * lat - sin(syaw) * 4.0
		var rz: float = float(def["startZ"]) - sin(syaw) * lat - cos(syaw) * 4.0
		if idx < world_ref.rival_cars.size():
			var rig: Dictionary = world_ref.rival_cars[idx]
			rig["node"].visible = true
			rig["node"].position = Vector3(rx, 0.0, rz)
			rig["node"].rotation.y = syaw
		rivals.append({
			"name": str(rnames[idx]),
			"x": rx,
			"z": rz,
			"yaw": syaw,
			"wpIdx": 0,
			"lap": 1,
			"speed": 0.0,
			"progressScore": 0.0
		})

	GameState.active_race = {
		"def": def,
		"countdownSec": 3.2,
		"lastBeepInt": 4,
		"lap": 1,
		"checkpoint": 0,
		"elapsedSec": 0.0,
		"lapStartSec": 0.0,
		"finished": false,
		"won": false,
		"unlockedPartName": "",
		"rivals": rivals
	}
	GameState.show_toast("Carrera iniciada: %s" % str(def["name"]))
	GameState.state_changed.emit()

func _recover_car() -> void:
	GameState.speed_ms = 0.0
	car_ref.vel_x = 0.0
	car_ref.vel_y = 0.0
	car_ref.vel_z = 0.0
	car_ref.is_grounded = true
	car_ref.ground_normal = Vector3.UP
	var car: Dictionary = GameState.save["car"]
	var rx: float = float(car["x"]) + 2.0
	var ry: float = float(car.get("y", 0.0))
	var rz: float = float(car["z"]) + 2.0
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space_state and world_ref.custom_map_active:
		var q := PhysicsRayQueryParameters3D.create(Vector3(rx, ry + 20.0, rz), Vector3(rx, ry - 45.0, rz), 1)
		var h: Dictionary = space_state.intersect_ray(q)
		if not h.is_empty() and float(h["normal"].y) >= 0.55:
			car["x"] = rx
			car["y"] = float(h["position"].y) + 0.1
			car["z"] = rz
		else:
			var sp: Vector3 = world_ref.custom_spawn_pos
			car["x"] = sp.x
			car["y"] = sp.y
			car["z"] = sp.z
			car["yaw"] = world_ref.custom_spawn_yaw
	else:
		car["x"] = rx
		car["y"] = 0.0
		car["z"] = rz
	GameState.show_toast("Auto reposicionado.")

func _build_prompt_for_target(obj: Area3D) -> Dictionary:
	var kind: String = str(obj.get_meta("interact_kind", ""))
	var car: Dictionary = GameState.save["car"]

	if kind == "npc_nico":
		var paid: bool = bool(GameState.save.get("debtCollected", false))
		return {"title": "Nico (Contacto)", "subtitle": "Deuda saldada" if paid else "Te debe $700 de la última apuesta", "actionHint": "[E] Hablar" if paid else "[E] Cobrar deuda ($700)"}
	if kind == "npc_dealer":
		if bool(car.get("owned", false)):
			return {"title": "Concesionario del Lote", "subtitle": "Catálogo modular (.tres / .glb)", "actionHint": "[E] Ver catálogo / [TAB] -> Mi Auto"}
		return {"title": "Coupé 84 Base (Usado)", "subtitle": "RWD · 1040 kg · 105 HP · Papeles al día", "actionHint": "[E] Comprar auto ($650)"}
	if kind == "car_door":
		return {"title": "Puerta del Conductor" if bool(car.get("owned", false)) else "Auto en venta", "subtitle": "", "actionHint": "[E] Subir al auto" if bool(car.get("owned", false)) else "Hablar con el vendedor ($650)"}
	if kind == "hood":
		return {"title": "Capó", "subtitle": "", "actionHint": "[F / E] Cerrar capó" if bool(car.get("hoodOpen", false)) else "[F / E] Abrir capó"}
	if kind == "trunk" or kind == "trunk_bay":
		var tp: Array = car["trunkParts"]
		if GameState.held_part_id != "" and bool(car.get("trunkOpen", false)):
			return {"title": "Baúl (%d/3 piezas)" % tp.size(), "subtitle": "", "actionHint": "[E] Guardar pieza en baúl"}
		return {"title": "Baúl (%d/3)" % tp.size(), "subtitle": "", "actionHint": "[F / E] Cerrar baúl" if bool(car.get("trunkOpen", false)) else "[F / E] Abrir baúl"}
	if kind == "trunk_item":
		if not bool(car.get("trunkOpen", false)):
			return {}
		var idx: int = int(str(obj.get_meta("slot_key", "0")))
		var tp: Array = car["trunkParts"]
		if idx < 0 or idx >= tp.size():
			return {}
		var pid: String = str(tp[idx])
		return {"title": str(GameData.PARTS_CATALOG[pid]["name"]), "subtitle": "En el baúl", "actionHint": "[E] Sacar pieza a mano"}
	if kind == "tool_box":
		var tid: String = str(obj.get_meta("tool_id", ""))
		var lbl: String = str(obj.get_meta("tool_label", "Herramienta"))
		if tid == "jack":
			return {"title": lbl, "subtitle": "", "actionHint": "[E] Bajar el auto" if bool(car.get("jacked", false)) else "[E] Levantar auto"}
		if tid == "caliper":
			return {"title": lbl, "subtitle": "", "actionHint": "[E] Calibrar Turbo / Altura / Caja"}
		if tid == "paint":
			return {"title": lbl, "subtitle": "", "actionHint": "[E] Pintar carrocería ($60)"}
		return {"title": lbl, "subtitle": "", "actionHint": "[E] Guardar herramienta" if GameState.held_tool == tid else "[E] Agarrar herramienta"}
	if kind == "shelf_slot":
		var idx: int = int(obj.get_meta("shelf_index", 0))
		var shelf: Array = car["garageShelfParts"]
		if GameState.held_part_id != "":
			return {"title": "Estantería del Taller", "subtitle": "", "actionHint": "[E] Dejar pieza en estantería"}
		if idx >= 0 and idx < shelf.size():
			var pid: String = str(shelf[idx])
			return {"title": str(GameData.PARTS_CATALOG[pid]["name"]), "subtitle": "Pieza guardada en taller", "actionHint": "[E] Agarrar pieza"}
		return {}
	if kind == "shop_part":
		var pid: String = str(obj.get_meta("part_id", ""))
		if not GameData.PARTS_CATALOG.has(pid):
			return {}
		var spec: Dictionary = GameData.PARTS_CATALOG[pid]
		var locked: bool = str(spec["shop"]) == "underground" and not GameState.save.get("unlockedParts", []).has(pid)
		return {
			"title": "%s — $%d" % [str(spec["name"]), int(spec["price"])],
			"subtitle": "Requiere ganar Sprint del Puerto (Noche)" if locked else str(spec["note"]),
			"actionHint": "Bloqueada" if locked else "[E] Comprar y llevar en mano",
			"isWarning": locked
		}
	if kind == "slot":
		var skey: String = str(obj.get_meta("slot_key", ""))
		var slot: Dictionary = car["slots"][skey]
		var pid: String = str(slot.get("partId", ""))
		if pid == "":
			return {"title": "%s (Vacío)" % str(GameData.SLOT_LABELS.get(skey, skey)), "subtitle": "", "actionHint": "[E] Montar pieza" if GameState.held_part_id != "" else "Traé una pieza compatible"}
		var hint: String = ""
		var tight: int = int(slot["boltsTight"])
		var bmax: int = int(slot["boltsMax"])
		if tight == 0 and GameState.held_tool == "none":
			hint = "[E] Desmontar pieza a mano"
		elif GameState.held_tool == "ratchet" or GameState.held_tool == "impact":
			hint = "[Mantener Click/E] Apretar perno (%d/%d) · Shift afloja" % [tight, bmax] if tight < bmax else "[Mantener Click/E] Aflojar pernos (%d/%d)" % [tight, bmax]
		else:
			hint = "Pernos: %d/%d · Agarrá llave de la caja" % [tight, bmax]
		return {"title": "%s: %s" % [str(GameData.SLOT_LABELS[skey]), str(GameData.PARTS_CATALOG[pid]["shortName"])], "subtitle": "", "actionHint": hint}
	if kind == "workshop_board":
		return {"title": "Pizarra del Taller", "subtitle": "", "actionHint": "[E] Ver estado y calibración"}
	return {}
