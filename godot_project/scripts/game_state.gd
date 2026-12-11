extends Node

signal state_changed
signal shelf_updated
signal race_finished_cleanup
signal car_spec_changed

const SAVE_PATH := "user://apex_shift_save.json"

var mode: String = "title" # title, intro, foot, driving, highway_cinematic
var save: Dictionary = {}

var smoothed_wetness: float = 0.02
var held_tool: String = "none" # none, ratchet, impact, jack, caliper, paint
var held_part_id: String = ""

# Modals / UI
var phone_open: bool = false
var calibration_open: bool = false
var paint_open: bool = false
var highway_prompt_district: String = ""
var toast_text: String = ""
var toast_timer: float = 0.0
var gps_target: Dictionary = {}

# First-person & interaction
var current_prompt: Dictionary = {}
var bolt_progress: float = 0.0
var pointer_captured: bool = false

# Driving telemetry
var speed_kmh: int = 0
var speed_ms: float = 0.0
var rpm: float = 900.0
var redline_rpm: float = 6500.0
var gear: int = 1
var drift_angle_deg: float = 0.0
var turbo_boost_bar: float = 0.0
var is_shifting: bool = false
var shift_flash: float = 0.0
var headlights_on: bool = false
var camera_view: String = "chase" # chase, hood
var nitro_active: bool = false

# Highway fast travel
var highway_cooldown: float = 0.0
var highway_active: Dictionary = {}

# Active delivery & race
var active_delivery: Dictionary = {}
var active_race: Dictionary = {}
var custom_map_active: bool = false
var pending_custom_respawn: bool = false

func _ready() -> void:
	save = _create_initial_save()

func _create_initial_save() -> Dictionary:
	return {
		"version": 2,
		"money": 0,
		"reputation": 0,
		"worldMinutes": 575.0,
		"narrativeStage": "collect_debt",
		"debtCollected": false,
		"completedDeliveries": [],
		"wonRaces": [],
		"unlockedParts": [],
		"ownedCars": [],
		"trackBestLapSec": -1.0,
		"playerX": float(GameData.WORLD_LOCATIONS["introSpawn"]["x"]),
		"playerY": 0.0,
		"playerZ": float(GameData.WORLD_LOCATIONS["introSpawn"]["z"]),
		"playerYaw": -0.6,
		"car": GameData.create_starter_car_state("coupe_84")
	}

func has_saved_game() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func save_game() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(save))
		f.close()

func load_if_exists() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not f:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary and parsed.has("car"):
		save = parsed
		if not save.has("playerY"):
			save["playerY"] = 0.0
		if not save["car"].has("y"):
			save["car"]["y"] = 0.0
		if not save["car"].has("specId"):
			save["car"]["specId"] = "coupe_84"
		if not save.has("ownedCars"):
			save["ownedCars"] = ["coupe_84"] if bool(save["car"].get("owned", false)) else []

func start_new_game() -> void:
	save = _create_initial_save()
	pending_custom_respawn = true
	held_tool = "none"
	held_part_id = ""
	active_delivery = {}
	active_race = {}
	highway_active = {}
	highway_prompt_district = ""
	phone_open = false
	calibration_open = false
	paint_open = false
	gps_target = {
		"x": float(GameData.WORLD_LOCATIONS["debtContact"]["x"]),
		"z": float(GameData.WORLD_LOCATIONS["debtContact"]["z"]),
		"label": "Nico (Deudor)"
	}
	mode = "intro"
	save_game()
	car_spec_changed.emit()
	shelf_updated.emit()
	state_changed.emit()

func skip_intro_to_foot() -> void:
	mode = "foot"
	save["narrativeStage"] = "collect_debt"
	show_toast("Revisá el celular [TAB] o caminá hasta Nico para cobrar lo tuyo.")
	state_changed.emit()

func continue_saved_game() -> void:
	load_if_exists()
	mode = "foot"
	phone_open = false
	calibration_open = false
	paint_open = false
	highway_prompt_district = ""
	car_spec_changed.emit()
	shelf_updated.emit()
	state_changed.emit()

func switch_or_buy_car(spec_id: String, free_preview: bool = false) -> bool:
	var spec := GameData.get_car_spec(spec_id)
	var owned_list: Array = save.get("ownedCars", [])
	var car: Dictionary = save["car"]
	var already_owned: bool = owned_list.has(spec.car_id)

	if not already_owned and not free_preview:
		if int(save["money"]) < spec.price:
			show_toast("Te faltan $%d para el %s." % [spec.price - int(save["money"]), spec.display_name])
			return false
		save["money"] = int(save["money"]) - spec.price

	if not owned_list.has(spec.car_id):
		owned_list.append(spec.car_id)
		save["ownedCars"] = owned_list

	car["owned"] = true
	car["specId"] = spec.car_id
	car["paintColor"] = "#" + spec.default_paint.to_html(false)
	save["narrativeStage"] = "open_career"
	save_game()
	car_spec_changed.emit()
	show_toast("Vehículo activo: %s (%s)" % [spec.display_name, spec.get_drivetrain_label()])
	state_changed.emit()
	return true

func show_toast(msg: String) -> void:
	toast_text = msg
	toast_timer = 3.8
	state_changed.emit()

func get_weather_now() -> Dictionary:
	return WeatherSystem.evaluate_weather_at(float(save.get("worldMinutes", 575.0)), smoothed_wetness)

func get_perf_now() -> Dictionary:
	var w: Dictionary = get_weather_now()
	return GameData.compute_car_performance(save["car"], str(w["condition"]), float(w["roadWetness"]))

func set_gps_target(target: Dictionary) -> void:
	gps_target = target
	if not target.is_empty():
		show_toast("GPS marcado: %s" % str(target.get("label", "")))
	state_changed.emit()

func toggle_phone() -> void:
	phone_open = not phone_open
	if phone_open:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		pointer_captured = false
	state_changed.emit()

func close_modals() -> void:
	phone_open = false
	calibration_open = false
	paint_open = false
	highway_prompt_district = ""
	state_changed.emit()

func has_any_modal() -> bool:
	return phone_open or calibration_open or paint_open or highway_prompt_district != ""

func start_delivery_mission(mission_id: String) -> void:
	if not bool(save["car"].get("owned", false)):
		show_toast("Necesitás un auto primero para hacer entregas.")
		return
	for m in GameData.DELIVERY_MISSIONS:
		if str(m["id"]) == mission_id:
			active_delivery = {
				"mission": m,
				"phase": "to_pickup",
				"remainingSec": float(m["timeLimitSec"])
			}
			gps_target = {
				"x": float(m["pickupX"]),
				"z": float(m["pickupZ"]),
				"label": "Retirar: %s" % str(m["pickupLabel"])
			}
			phone_open = false
			show_toast("Encargo iniciado: retirá la caja en %s" % str(m["pickupLabel"]))
			state_changed.emit()
			return

func abandon_race() -> void:
	if active_race.is_empty():
		return
	active_race = {}
	race_finished_cleanup.emit()
	show_toast("Carrera abandonada.")
	state_changed.emit()

func apply_paint_color(hex: String) -> bool:
	var car: Dictionary = save["car"]
	if hex == str(car.get("paintColor", "")):
		return false
	if int(save["money"]) < 60:
		show_toast("Necesitás $60 para pintura.")
		return false
	save["money"] = int(save["money"]) - 60
	car["paintColor"] = hex
	show_toast("Pintura aplicada.")
	save_game()
	state_changed.emit()
	return true

func update_calibration(turbo_psi: float, ride_mm: float, gear_bias: float) -> void:
	save["car"]["calibration"] = {
		"turboPsi": turbo_psi,
		"rideHeightMm": ride_mm,
		"gearRatioBias": gear_bias
	}
	save_game()
	state_changed.emit()

func choose_highway_fast_travel(dest_id: String) -> void:
	highway_prompt_district = ""
	if dest_id == "":
		highway_cooldown = 6.0
		state_changed.emit()
		return

	var perf: Dictionary = get_perf_now()
	var issues: Array = perf["drivableIssues"]
	if issues.size() > 0:
		show_toast("No podés salir a autopista: %s" % str(issues[0]))
		highway_cooldown = 5.0
		state_changed.emit()
		return

	var car: Dictionary = save["car"]
	var car_x: float = float(car["x"])
	var car_z: float = float(car["z"])
	var start_t: float = 0.0
	var best_d: float = 99999.0
	for g in GameData.HIGHWAY_GATES:
		var d: float = Vector2(car_x - float(g["x"]), car_z - float(g["z"])).length()
		if d < best_d:
			best_d = d
			start_t = float(g["t"])

	var end_t: float = 0.0
	var dest_label: String = dest_id
	for g in GameData.HIGHWAY_GATES:
		if str(g["id"]) == dest_id:
			end_t = float(g["t"])
			dest_label = str(g["short"])
			break

	if end_t <= start_t:
		end_t += 1.0

	var profile: String = str(perf["drivingProfile"])
	mode = "highway_cinematic"
	speed_ms = 44.0 if profile == "reckless" else 25.0
	highway_active = {
		"destId": dest_id,
		"destLabel": dest_label,
		"startT": start_t,
		"endT": end_t,
		"progress": 0.0,
		"duration": 5.5,
		"profile": profile
	}
	state_changed.emit()

func finish_highway_fast_travel() -> void:
	if highway_active.is_empty():
		return
	var dest_id: String = str(highway_active["destId"])
	var gate_label: String = "destino"
	for g in GameData.HIGHWAY_GATES:
		if str(g["id"]) == dest_id:
			save["car"]["x"] = float(g["entryX"])
			save["car"]["z"] = float(g["entryZ"])
			save["car"]["yaw"] = float(g["entryYaw"])
			gate_label = str(g["label"])
			break

	save["worldMinutes"] = float(save["worldMinutes"]) + 22.0
	speed_ms = 10.0
	highway_active = {}
	highway_cooldown = 8.0
	mode = "driving"
	show_toast("Llegaste a %s" % gate_label)
	save_game()
	state_changed.emit()

func build_messages(is_night: bool) -> Array:
	var msgs: Array = []
	var car: Dictionary = save["car"]
	if not bool(save.get("debtCollected", false)):
		msgs.append({
			"id": "m_nico",
			"sender": "Nico",
			"role": "Contacto del barrio",
			"timeLabel": "09:30",
			"body": "Che, escuché que te sacaron el auto en el puerto. Vení a la esquina, acá tengo los $700 que te debía.",
			"gpsTarget": {"x": float(GameData.WORLD_LOCATIONS["debtContact"]["x"]), "z": float(GameData.WORLD_LOCATIONS["debtContact"]["z"]), "label": "Nico (Deudor)"}
		})
	elif not bool(car.get("owned", false)):
		msgs.append({
			"id": "m_lot",
			"sender": "Lote de Usados",
			"role": "Venta directa",
			"timeLabel": "09:42",
			"body": "Tenemos un Coupé 84 entero por $650 contado. Pasate caminando por el lote.",
			"gpsTarget": {"x": float(GameData.WORLD_LOCATIONS["usedCarLot"]["x"]), "z": float(GameData.WORLD_LOCATIONS["usedCarLot"]["z"]), "label": "Lote de Usados"}
		})
	else:
		msgs.append({
			"id": "m_garage",
			"sender": "Propietario Garage 04",
			"role": "Tu Taller",
			"timeLabel": "Hoy",
			"body": "Las llaves del taller ya son tuyas. Ahí tenés la caja de herramientas, el gato y la estantería para armar tu máquina.",
			"gpsTarget": {"x": float(GameData.WORLD_LOCATIONS["garage"]["x"]), "z": float(GameData.WORLD_LOCATIONS["garage"]["z"]), "label": "Tu Taller"}
		})
		msgs.append({
			"id": "m_circuit",
			"sender": "Autódromo Apex",
			"role": "Torneo Oficial",
			"timeLabel": "Día",
			"body": "Las tandas de Categoría Iniciación (D) y Club (C) están abiertas en la pista oficial. Buen lugar para juntar plata limpia.",
			"gpsTarget": {"x": float(GameData.WORLD_LOCATIONS["officialCircuit"]["x"]), "z": float(GameData.WORLD_LOCATIONS["officialCircuit"]["z"]), "label": "Autódromo Oficial"}
		})
		if int(save.get("reputation", 0)) >= 50 or is_night:
			msgs.append({
				"id": "m_night",
				"sender": "Rocco \"Válvula\"",
				"role": "Escena Clandestina",
				"timeLabel": "20:00+",
				"body": "Cuando cae la noche nos juntamos en el Puerto y el Centro. Si tu auto pasa los 80 REP y tiene con qué, vení a correr.",
				"gpsTarget": {"x": -120.0, "z": -120.0, "label": "Sprint del Puerto (Noche)"}
			})
	return msgs

func build_minimap_blips(is_night: bool) -> Array:
	var blips: Array = []
	var car: Dictionary = save["car"]
	if custom_map_active:
		if bool(car.get("owned", false)):
			blips.append({"x": float(car["x"]), "z": float(car["z"]), "kind": "car", "label": "Tu Auto"})
		if not gps_target.is_empty():
			blips.append({"x": float(gps_target["x"]), "z": float(gps_target["z"]), "kind": "gps", "label": str(gps_target.get("label", "GPS"))})
		return blips

	blips = [
		{"x": float(GameData.WORLD_LOCATIONS["garage"]["x"]), "z": float(GameData.WORLD_LOCATIONS["garage"]["z"]), "kind": "garage", "label": "Taller"},
		{"x": float(GameData.WORLD_LOCATIONS["tunerShop"]["x"]), "z": float(GameData.WORLD_LOCATIONS["tunerShop"]["z"]), "kind": "shop", "label": "Tuner House"},
		{"x": float(GameData.WORLD_LOCATIONS["chassisShop"]["x"]), "z": float(GameData.WORLD_LOCATIONS["chassisShop"]["z"]), "kind": "shop", "label": "Grip & Chassis"},
		{"x": 152.0, "z": 12.0, "kind": "circuit", "label": "Autódromo"}
	]
	if not bool(save.get("debtCollected", false)):
		blips.append({"x": float(GameData.WORLD_LOCATIONS["debtContact"]["x"]), "z": float(GameData.WORLD_LOCATIONS["debtContact"]["z"]), "kind": "debt", "label": "Nico ($700)"})
	if bool(car.get("owned", false)):
		blips.append({"x": float(car["x"]), "z": float(car["z"]), "kind": "car", "label": "Tu Auto"})
	else:
		blips.append({"x": float(GameData.WORLD_LOCATIONS["usedCarLot"]["x"]), "z": float(GameData.WORLD_LOCATIONS["usedCarLot"]["z"]), "kind": "shop", "label": "Auto Usado"})
	if is_night:
		blips.append({"x": -120.0, "z": -120.0, "kind": "illegal", "label": "Clandestina Puerto"})
		blips.append({"x": -15.0, "z": 88.0, "kind": "illegal", "label": "Clandestina Centro"})
	if not gps_target.is_empty():
		blips.append({"x": float(gps_target["x"]), "z": float(gps_target["z"]), "kind": "gps", "label": str(gps_target.get("label", "GPS"))})
	if not active_delivery.is_empty():
		var m: Dictionary = active_delivery["mission"]
		var is_pick: bool = str(active_delivery["phase"]) == "to_pickup"
		blips.append({
			"x": float(m["pickupX"] if is_pick else m["dropoffX"]),
			"z": float(m["pickupZ"] if is_pick else m["dropoffZ"]),
			"kind": "delivery",
			"label": "Entrega"
		})
	if not active_race.is_empty() and not bool(active_race.get("finished", false)):
		var def: Dictionary = active_race["def"]
		var cp_idx: int = int(active_race["checkpoint"])
		var wps: Array = def["waypoints"]
		if cp_idx >= 0 and cp_idx < wps.size():
			var wp: Vector2 = wps[cp_idx]
			blips.append({"x": wp.x, "z": wp.y, "kind": "gps", "label": "Checkpoint"})
		for rv in active_race["rivals"]:
			blips.append({"x": float(rv["x"]), "z": float(rv["z"]), "kind": "rival", "label": str(rv["name"])})
	return blips
