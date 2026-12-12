extends Node3D

const WorldBuilderScript = preload("res://scripts/world_builder.gd")
const PlayerCarScript = preload("res://scripts/player_car.gd")
const PlayerControllerScript = preload("res://scripts/player_controller.gd")
const HudScene = preload("res://scenes/hud.tscn")
const SoundFxScript = preload("res://scripts/sound_fx.gd")

var world_env: WorldEnvironment
var sun_light: DirectionalLight3D
var world_builder: Node3D
var player_car: Node3D
var player_ctrl: Node3D
var hud_ctrl: CanvasLayer
var sound_fx: Node

var _save_accum: float = 0.0
var _title_angle: float = 0.0
var _needs_custom_spawn_snap: bool = true

func _ready() -> void:
	# Environment & Sky
	world_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 0.65
	env.fog_enabled = true
	env.fog_density = 0.0036
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	world_env.environment = env
	add_child(world_env)

	# Sun / Moon Directional Light
	sun_light = DirectionalLight3D.new()
	sun_light.shadow_enabled = true
	sun_light.light_energy = 1.4
	add_child(sun_light)

	# Sound
	sound_fx = SoundFxScript.new()
	add_child(sound_fx)

	# World
	world_builder = WorldBuilderScript.new()
	add_child(world_builder)
	world_builder.build_world(sun_light, world_env)
	if world_builder.custom_map_active:
		world_builder.find_spawn_marker_in_scene(self)

	# Player Car
	player_car = PlayerCarScript.new()
	add_child(player_car)

	# Player Controller (Foot + Cameras)
	player_ctrl = PlayerControllerScript.new()
	add_child(player_ctrl)
	player_ctrl.setup(world_builder, player_car, sound_fx)

	# HUD (2D Scene)
	hud_ctrl = HudScene.instantiate()
	hud_ctrl.sound_ref = sound_fx
	add_child(hud_ctrl)

	GameState.shelf_updated.connect(_on_shelf_updated)
	GameState.race_finished_cleanup.connect(_on_race_cleanup)
	GameState.car_spec_changed.connect(_on_game_reloaded)
	_on_shelf_updated()

func _on_game_reloaded() -> void:
	if world_builder and world_builder.custom_map_active:
		_needs_custom_spawn_snap = true

func _on_shelf_updated() -> void:
	var shelf: Array = GameState.save.get("car", {}).get("garageShelfParts", [])
	world_builder.update_shelf_visuals(shelf)

func _on_race_cleanup() -> void:
	for rig in world_builder.rival_cars:
		rig["node"].visible = false
	world_builder.checkpoint_beacon.visible = false

func _snap_entities_to_custom_map() -> void:
	if not world_builder.custom_map_active:
		return
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	world_builder.resolve_custom_map_spawn(space_state)

	var car: Dictionary = GameState.save["car"]
	if not bool(car.get("owned", false)):
		car["owned"] = true
		var owned_list: Array = GameState.save.get("ownedCars", [])
		var sid: String = str(car.get("specId", "coupe_84"))
		if not owned_list.has(sid):
			owned_list.append(sid)
			GameState.save["ownedCars"] = owned_list

	var cx: float = float(car.get("x", 0.0))
	var cy: float = float(car.get("y", 0.0))
	var cz: float = float(car.get("z", 0.0))
	var sp: Vector3 = world_builder.custom_spawn_pos
	var syaw: float = world_builder.custom_spawn_yaw

	var force_spawn: bool = GameState.pending_custom_respawn
	GameState.pending_custom_respawn = false

	var marker_changed := false
	if world_builder.custom_spawn_marker_found:
		var prev_raw: Variant = GameState.save.get("lastCustomSpawn", null)
		if prev_raw is Dictionary:
			var prev: Dictionary = prev_raw
			var prev_v := Vector3(float(prev.get("x", 0.0)), float(prev.get("y", 0.0)), float(prev.get("z", 0.0)))
			if prev_v.distance_to(sp) > 0.35:
				marker_changed = true
		else:
			marker_changed = true

	var needs_relocate: bool = (
		force_spawn
		or marker_changed
		or (GameState.mode == "title" and world_builder.custom_spawn_marker_found)
		or (not world_builder.is_inside_custom_bounds(cx, cy, cz))
	)
	if not needs_relocate and space_state:
		var q := PhysicsRayQueryParameters3D.create(Vector3(cx, cy + 4.0, cz), Vector3(cx, cy - 8.0, cz), 1)
		var h: Dictionary = space_state.intersect_ray(q)
		if h.is_empty():
			needs_relocate = true
		else:
			car["y"] = float(h["position"].y) + 0.05

	if needs_relocate:
		car["x"] = sp.x
		car["y"] = sp.y
		car["z"] = sp.z
		car["yaw"] = syaw
		if world_builder.custom_spawn_marker_found:
			GameState.save["lastCustomSpawn"] = {"x": sp.x, "y": sp.y, "z": sp.z}
		player_car.vel_x = 0.0
		player_car.vel_y = 0.0
		player_car.vel_z = 0.0
		player_car.slope_fwd_y = 0.0
		player_car.is_grounded = true
		player_car.ground_normal = Vector3.UP
		player_car.reset_gearbox()
		GameState.save["playerX"] = sp.x + cos(syaw) * 1.95
		GameState.save["playerY"] = sp.y
		GameState.save["playerZ"] = sp.z - sin(syaw) * 1.95
		GameState.save["playerYaw"] = syaw

func _physics_process(delta: float) -> void:
	var dt: float = minf(0.05, delta)
	if _needs_custom_spawn_snap and world_builder.custom_map_active:
		_needs_custom_spawn_snap = false
		_snap_entities_to_custom_map()

	var m: String = GameState.mode
	if m == "foot":
		player_ctrl.step_foot(dt)
	elif m == "driving":
		player_car.step_driving_physics(dt, world_builder, sound_fx)
	elif m == "highway_cinematic":
		_step_highway_cinematic(dt)

func _process(delta: float) -> void:
	var dt: float = minf(0.05, delta)

	if GameState.mode != "title" and GameState.mode != "intro":
		GameState.save["worldMinutes"] = float(GameState.save["worldMinutes"]) + dt * 1.5

	var w_probe: Dictionary = GameState.get_weather_now()
	var target_wet: float = minf(1.0, float(w_probe["rainIntensity"]) * 0.95) if float(w_probe["rainIntensity"]) > 0.0 else 0.0
	var wet_rate: float = 0.08 if float(w_probe["rainIntensity"]) > 0.0 else 0.035
	GameState.smoothed_wetness = lerpf(GameState.smoothed_wetness, target_wet, minf(1.0, dt * wet_rate * 8.0))
	var weather_now: Dictionary = GameState.get_weather_now()

	if GameState.toast_timer > 0.0:
		GameState.toast_timer -= dt
		if GameState.toast_timer <= 0.0:
			GameState.toast_text = ""

	if GameState.highway_cooldown > 0.0:
		GameState.highway_cooldown -= dt

	world_builder.update_traffic(dt)

	var m: String = GameState.mode
	if m == "title" or m == "intro":
		_title_angle += dt * 0.25
		var car: Dictionary = GameState.save["car"]
		var has_pos: bool = bool(car.get("owned", false)) or world_builder.custom_map_active
		var cx: float = float(car["x"]) if has_pos else float(GameData.WORLD_LOCATIONS["garage"]["x"])
		var cy: float = float(car.get("y", 0.0)) if has_pos else 0.0
		var cz: float = float(car["z"]) if has_pos else float(GameData.WORLD_LOCATIONS["garage"]["z"])
		var pos := Vector3(cx + cos(_title_angle) * 6.5, cy + 2.3, cz + sin(_title_angle) * 6.5)
		player_ctrl.camera.look_at_from_position(pos, Vector3(cx, cy + 0.8, cz), Vector3.UP)
	elif m == "driving":
		player_ctrl.step_driving_camera(dt)

	player_car.sync_from_state(GameState.save["car"], dt)
	world_builder.update_atmosphere(weather_now, player_ctrl.camera.position, dt)
	if not world_builder.custom_map_active:
		_step_active_activities(dt, float(weather_now["roadWetness"]))
	else:
		world_builder.checkpoint_beacon.visible = false
		world_builder.delivery_beacon.visible = false

	var throttle_on: bool = Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP) or m == "highway_cinematic"
	sound_fx.update_engine_audio(m == "driving" or m == "highway_cinematic", GameState.rpm, throttle_on)
	if m != "driving":
		sound_fx.update_tire_screech(false, 0.0)

	if m in ["foot", "driving"]:
		_save_accum += dt
		if _save_accum >= 4.0:
			_save_accum = 0.0
			GameState.save_game()

func _step_highway_cinematic(dt: float) -> void:
	var hw: Dictionary = GameState.highway_active
	if hw.is_empty():
		return
	var prog: float = float(hw["progress"]) + dt / float(hw["duration"])
	hw["progress"] = prog
	if prog >= 1.0:
		GameState.finish_highway_fast_travel()
		return

	var curve: Curve3D = world_builder.highway_curve
	var total_len: float = curve.get_baked_length()
	var u: float = fposmod(lerpf(float(hw["startT"]), float(hw["endT"]), prog), 1.0)
	var u_next: float = fposmod(u + 0.008, 1.0)
	var p1: Vector3 = curve.sample_baked(u * total_len)
	var p2: Vector3 = curve.sample_baked(u_next * total_len)
	var yaw: float = atan2(p2.x - p1.x, p2.z - p1.z)
	var is_reckless: bool = str(hw["profile"]) == "reckless"
	var lane_off: float = sin(prog * PI * 5.0) * 4.2 if is_reckless else 3.4

	var car: Dictionary = GameState.save["car"]
	car["x"] = p1.x + cos(yaw) * lane_off
	car["z"] = p1.z - sin(yaw) * lane_off
	car["yaw"] = yaw + (cos(prog * PI * 5.0) * 0.12 if is_reckless else 0.0)

	GameState.rpm = 5400.0 + sin(prog * 28.0) * 1400.0 if is_reckless else 2800.0
	GameState.gear = 5 if is_reckless else 4
	GameState.speed_kmh = 165 if is_reckless else 95
	GameState.nitro_active = is_reckless and prog > 0.3 and prog < 0.55
	player_car.set_lights(GameState.headlights_on, false, GameState.nitro_active)

	var shot: int = int(floorf(prog * 3.0))
	var fx: float = sin(yaw)
	var fz: float = cos(yaw)
	var rx: float = cos(yaw)
	var rz: float = -sin(yaw)
	var cx: float = float(car["x"])
	var cz: float = float(car["z"])

	var cam_pos := Vector3.ZERO
	if shot == 0:
		cam_pos = Vector3(cx + fx * 4.5 + rx * 3.1, 0.95, cz + fz * 4.5 + rz * 3.1)
	elif shot == 1:
		cam_pos = Vector3(cx - fx * 9.0 + rx * 6.0, 5.8, cz - fz * 9.0 + rz * 6.0)
	else:
		cam_pos = Vector3(cx - fx * 5.2 - rx * 2.0, 1.35, cz - fz * 5.2 - rz * 2.0)
	player_ctrl.camera.look_at_from_position(cam_pos, Vector3(cx, 0.8, cz), Vector3.UP)

func _step_active_activities(dt: float, wetness: float) -> void:
	var car: Dictionary = GameState.save["car"]
	var cx: float = float(car["x"])
	var cz: float = float(car["z"])

	# Delivery
	if not GameState.active_delivery.is_empty():
		var ad: Dictionary = GameState.active_delivery
		ad["remainingSec"] = float(ad["remainingSec"]) - dt
		if float(ad["remainingSec"]) <= 0.0:
			GameState.show_toast("Se acabó el tiempo de la entrega.")
			GameState.active_delivery = {}
			GameState.gps_target = {}
			world_builder.delivery_beacon.visible = false
		else:
			var m: Dictionary = ad["mission"]
			var is_pick: bool = str(ad["phase"]) == "to_pickup"
			var tx: float = float(m["pickupX"] if is_pick else m["dropoffX"])
			var tz: float = float(m["pickupZ"] if is_pick else m["dropoffZ"])
			world_builder.delivery_beacon.visible = true
			world_builder.delivery_beacon.position = Vector3(tx, 0.0, tz)
			if not is_pick and Vector2(cx - tx, cz - tz).length() < 11.0:
				GameState.save["money"] = int(GameState.save["money"]) + int(m["rewardMoney"])
				GameState.save["reputation"] = int(GameState.save["reputation"]) + int(m["rewardRep"])
				var done: Array = GameState.save["completedDeliveries"]
				if not done.has(m["id"]):
					done.append(m["id"])
				sound_fx.play_cash()
				GameState.show_toast("¡Entrega completada! +$%d · +%d REP" % [int(m["rewardMoney"]), int(m["rewardRep"])])
				GameState.active_delivery = {}
				GameState.gps_target = {}
				world_builder.delivery_beacon.visible = false
				GameState.save_game()
	else:
		world_builder.delivery_beacon.visible = false

	# Active Race
	if not GameState.active_race.is_empty():
		var r: Dictionary = GameState.active_race
		var cd: float = float(r["countdownSec"])
		if cd > 0.0:
			cd -= dt
			r["countdownSec"] = cd
			var c_int: int = int(ceilf(cd))
			if c_int < int(r["lastBeepInt"]) and c_int >= 0:
				r["lastBeepInt"] = c_int
				sound_fx.play_countdown_beep(c_int == 0)
			world_builder.checkpoint_beacon.visible = false
			return

		if bool(r["finished"]):
			return

		r["elapsedSec"] = float(r["elapsedSec"]) + dt
		var def: Dictionary = r["def"]
		var wps: Array = def["waypoints"]
		var cp: int = int(r["checkpoint"])
		var wp: Vector2 = wps[cp]
		world_builder.checkpoint_beacon.visible = true
		world_builder.checkpoint_beacon.position = Vector3(wp.x, 0.0, wp.y)

		if Vector2(cx - wp.x, cz - wp.y).length() < 18.0:
			cp += 1
			if cp >= wps.size():
				cp = 0
				var lap_time: float = float(r["elapsedSec"]) - float(r["lapStartSec"])
				r["lapStartSec"] = float(r["elapsedSec"])
				if str(def["kind"]) == "official":
					var best: float = float(GameState.save.get("trackBestLapSec", -1.0))
					if best < 0.0 or lap_time < best:
						GameState.save["trackBestLapSec"] = snappedf(lap_time, 0.01)
				r["lap"] = int(r["lap"]) + 1
				if int(r["lap"]) > int(def["laps"]):
					_finish_race()
					return
				else:
					GameState.show_toast("Vuelta %d/%d" % [int(r["lap"]), int(def["laps"])])
			r["checkpoint"] = cp

		# AI Rivals
		var base_ai: float = 34.0 * float(def["rivalPace"]) * (1.0 - wetness * 0.14)
		var rivals: Array = r["rivals"]
		for idx in range(rivals.size()):
			var rv: Dictionary = rivals[idx]
			var twp: Vector2 = wps[int(rv["wpIdx"])]
			var dx: float = twp.x - float(rv["x"])
			var dz: float = twp.y - float(rv["z"])
			var dist: float = Vector2(dx, dz).length()
			var target_yaw: float = atan2(dx, dz)
			var diff: float = wrapf(target_yaw - float(rv["yaw"]), -PI, PI)
			rv["yaw"] = float(rv["yaw"]) + clampf(diff, -2.8 * dt, 2.8 * dt)
			var slow: float = 0.7 if absf(diff) > 0.45 else 1.0
			var desired_sp: float = base_ai * slow * (1.03 if idx == 0 else 0.96)
			rv["speed"] = lerpf(float(rv["speed"]), desired_sp, minf(1.0, dt * 4.0))
			rv["x"] = float(rv["x"]) + sin(float(rv["yaw"])) * float(rv["speed"]) * dt
			rv["z"] = float(rv["z"]) + cos(float(rv["yaw"])) * float(rv["speed"]) * dt
			rv["progressScore"] = float(int(rv["lap"]) - 1) * float(wps.size()) + float(int(rv["wpIdx"])) + 1.0 / maxf(1.0, dist)

			if dist < 10.0:
				rv["wpIdx"] = int(rv["wpIdx"]) + 1
				if int(rv["wpIdx"]) >= wps.size():
					rv["wpIdx"] = 0
					rv["lap"] = int(rv["lap"]) + 1

			if idx < world_builder.rival_cars.size():
				var rig: Dictionary = world_builder.rival_cars[idx]
				rig["node"].position = Vector3(float(rv["x"]), 0.0, float(rv["z"]))
				rig["node"].rotation.y = float(rv["yaw"])
				for wm in rig["wheels"]:
					wm.rotation.x += float(rv["speed"]) * dt * 2.5
	else:
		world_builder.checkpoint_beacon.visible = false

func _finish_race() -> void:
	var r: Dictionary = GameState.active_race
	if r.is_empty():
		return
	r["finished"] = true
	var def: Dictionary = r["def"]
	var wps: Array = def["waypoints"]
	var car: Dictionary = GameState.save["car"]
	var p_dist: float = Vector2(float(car["x"]) - wps[0].x, float(car["z"]) - wps[0].y).length()
	var p_score: float = float(int(r["lap"]) - 1) * float(wps.size()) + float(int(r["checkpoint"])) + 1.0 / maxf(1.0, p_dist)
	var pos: int = 1
	for rv in r["rivals"]:
		if float(rv["progressScore"]) >= p_score:
			pos += 1
	r["won"] = (pos == 1)

	if bool(r["won"]):
		GameState.save["money"] = int(GameState.save["money"]) + int(def["rewardMoney"])
		GameState.save["reputation"] = int(GameState.save["reputation"]) + int(def["rewardRep"])
		var won_list: Array = GameState.save["wonRaces"]
		if not won_list.has(def["id"]):
			won_list.append(def["id"])
		if def.has("unlockPartId"):
			var upid: String = str(def["unlockPartId"])
			var ulist: Array = GameState.save["unlockedParts"]
			if not ulist.has(upid):
				ulist.append(upid)
		sound_fx.play_cash()
		GameState.show_toast("¡1° Puesto! +$%d · +%d REP" % [int(def["rewardMoney"]), int(def["rewardRep"])])
	else:
		GameState.show_toast("Carrera finalizada en %d° puesto." % pos)

	GameState.save_game()
	for rig in world_builder.rival_cars:
		rig["node"].visible = false
	world_builder.checkpoint_beacon.visible = false
	GameState.active_race = {}
	GameState.state_changed.emit()
