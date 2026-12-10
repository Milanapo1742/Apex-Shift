extends Node3D

var chassis_pivot: Node3D
var hood_pivot: Node3D
var trunk_pivot: Node3D
var engine_node: Node3D
var turbo_node: Node3D
var exhaust_node: Node3D
var nitro_node: Node3D
var aero_node: Node3D
var jack_node: Node3D

var trunk_cargo_meshes: Array = []
var wheels: Dictionary = {}

var body_mat: StandardMaterial3D
var headlight_mat: StandardMaterial3D
var taillight_mat: StandardMaterial3D
var hl_left: SpotLight3D
var hl_right: SpotLight3D
var flame_left: MeshInstance3D
var flame_right: MeshInstance3D

# Measured or CarSpec geometry
var active_spec_id: String = ""
var actual_wheelbase: float = 2.46
var actual_track_width: float = 1.48
var using_custom_glb: bool = false

# NFS MW Driving physics state
var vel_x: float = 0.0
var vel_z: float = 0.0
var steer_angle: float = 0.0
var wheel_spin: float = 0.0
var body_roll: float = 0.0
var body_pitch: float = 0.0
var prev_accel: float = 0.0
var was_handbraking: bool = false
var drift_exit_boost: float = 0.0

func _ready() -> void:
	_build_materials()
	GameState.car_spec_changed.connect(_on_car_spec_changed)
	reload_car_model()

func _on_car_spec_changed() -> void:
	reload_car_model()

func reload_car_model() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()

	wheels.clear()
	trunk_cargo_meshes.clear()
	using_custom_glb = false

	var car: Dictionary = GameState.save.get("car", {})
	var spec_id: String = str(car.get("specId", "coupe_84"))
	active_spec_id = spec_id
	var spec: CarSpec = GameData.get_car_spec(spec_id)
	actual_wheelbase = spec.wheelbase_m
	actual_track_width = spec.track_width_m

	var packed: PackedScene = null
	if spec.model_scene:
		packed = spec.model_scene
	elif spec.model_path != "" and ResourceLoader.exists(spec.model_path):
		var res := ResourceLoader.load(spec.model_path)
		if res is PackedScene:
			packed = res as PackedScene

	if packed:
		_try_load_custom_glb(packed, spec)
	if not using_custom_glb:
		_build_procedural_car(spec)

	_build_lights_and_flames(spec)
	_build_interaction_hitboxes(spec)

func _make_mat(color: Color, roughness: float = 0.6, metallic: float = 0.2) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m

func _build_materials() -> void:
	body_mat = _make_mat(Color("#7f8c8d"), 0.24, 0.62)
	body_mat.clearcoat_enabled = true
	body_mat.clearcoat = 1.0

	headlight_mat = _make_mat(Color("#f8fafc"), 0.1, 0.1)
	headlight_mat.emission_enabled = true
	headlight_mat.emission = Color("#fef08a")
	headlight_mat.emission_energy_multiplier = 0.15

	taillight_mat = _make_mat(Color("#991b1b"), 0.25, 0.1)
	taillight_mat.emission_enabled = true
	taillight_mat.emission = Color("#ef4444")
	taillight_mat.emission_energy_multiplier = 0.25

func _find_node_ci(root: Node, target_name: String) -> Node3D:
	var low := target_name.to_lower()
	for child in root.get_children():
		if child is Node3D and str(child.name).to_lower() == low:
			return child
		var found := _find_node_ci(child, target_name)
		if found:
			return found
	return null

func _rebind_glb_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for s in range(mi.get_surface_override_material_count()):
			var mat: Material = mi.get_active_material(s)
			if mat:
				var mname := str(mat.resource_name).to_lower()
				if mname.contains("paint"):
					mi.set_surface_override_material(s, body_mat)
				elif mname.contains("headlight"):
					mi.set_surface_override_material(s, headlight_mat)
				elif mname.contains("taillight"):
					mi.set_surface_override_material(s, taillight_mat)
	for child in node.get_children():
		_rebind_glb_materials(child)

func _get_transform_relative_to(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf: Transform3D = node.transform
	var p: Node = node.get_parent()
	while p and p != ancestor:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf

func _try_load_custom_glb(packed: PackedScene, spec: CarSpec) -> void:
	var model := packed.instantiate()
	if not model is Node3D:
		return
	using_custom_glb = true
	chassis_pivot = Node3D.new()
	add_child(chassis_pivot)
	chassis_pivot.add_child(model)
	_rebind_glb_materials(model)

	hood_pivot = _find_node_ci(model, "Hood")
	if not hood_pivot:
		hood_pivot = Node3D.new()
		chassis_pivot.add_child(hood_pivot)

	trunk_pivot = _find_node_ci(model, "Trunk")
	if not trunk_pivot:
		trunk_pivot = Node3D.new()
		chassis_pivot.add_child(trunk_pivot)

	engine_node = _find_node_ci(model, "Engine")
	if not engine_node:
		engine_node = Node3D.new()
		chassis_pivot.add_child(engine_node)

	turbo_node = _find_node_ci(model, "Turbo")
	if not turbo_node:
		turbo_node = Node3D.new()
		chassis_pivot.add_child(turbo_node)

	exhaust_node = _find_node_ci(model, "Exhaust")
	if not exhaust_node:
		exhaust_node = Node3D.new()
		chassis_pivot.add_child(exhaust_node)

	nitro_node = _find_node_ci(model, "Nitro")
	if not nitro_node:
		nitro_node = Node3D.new()
		chassis_pivot.add_child(nitro_node)

	aero_node = _find_node_ci(model, "Aero")
	if not aero_node:
		aero_node = Node3D.new()
		chassis_pivot.add_child(aero_node)

	jack_node = Node3D.new()
	add_child(jack_node)

	var half_wb: float = spec.wheelbase_m * 0.5
	var half_tw: float = spec.track_width_m * 0.5
	var wheel_coords: Dictionary = {
		"wheel_fl": ["Wheel_FL", Vector3(half_tw, spec.wheel_radius_m, half_wb)],
		"wheel_fr": ["Wheel_FR", Vector3(-half_tw, spec.wheel_radius_m, half_wb)],
		"wheel_rl": ["Wheel_RL", Vector3(half_tw, spec.wheel_radius_m, -half_wb)],
		"wheel_rr": ["Wheel_RR", Vector3(-half_tw, spec.wheel_radius_m, -half_wb)]
	}
	var found_positions: Dictionary = {}
	for key in wheel_coords.keys():
		var info: Array = wheel_coords[key]
		var w_found := _find_node_ci(model, str(info[0]))
		var steer_p := Node3D.new()
		var spin_p := Node3D.new()
		var tire_g := Node3D.new()
		var base_y: float = spec.wheel_radius_m
		if w_found:
			var rel_xf: Transform3D = _get_transform_relative_to(w_found, chassis_pivot)
			steer_p.position = rel_xf.origin
			base_y = rel_xf.origin.y
			found_positions[key] = rel_xf.origin
			w_found.get_parent().remove_child(w_found)
			w_found.transform = Transform3D(rel_xf.basis, Vector3.ZERO)
			tire_g.add_child(w_found)
		else:
			steer_p.position = info[1]
		add_child(steer_p)
		steer_p.add_child(spin_p)
		spin_p.add_child(tire_g)
		wheels[key] = {
			"steer": steer_p,
			"spin": spin_p,
			"tire_group": tire_g,
			"base_y": base_y,
			"lugs": [],
			"rim_mat": _make_mat(Color("#d4d4d8"), 0.22, 0.85),
			"stripe_mat": _make_mat(Color("#9ca3af"), 0.5),
			"caliper_mat": _make_mat(Color("#52525b"), 0.3, 0.6),
			"strut_mat": _make_mat(Color("#3f3f46"), 0.4, 0.6)
		}

	if spec.auto_detect_dimensions_from_glb and found_positions.has("wheel_fl") and found_positions.has("wheel_rl"):
		var fl: Vector3 = found_positions["wheel_fl"]
		var rl: Vector3 = found_positions["wheel_rl"]
		var measured_wb: float = absf(fl.z - rl.z)
		if measured_wb > 1.2:
			actual_wheelbase = measured_wb
		if found_positions.has("wheel_fr"):
			var fr: Vector3 = found_positions["wheel_fr"]
			var measured_tw: float = absf(fl.x - fr.x)
			if measured_tw > 0.9:
				actual_track_width = measured_tw

func _build_procedural_car(spec: CarSpec) -> void:
	chassis_pivot = Node3D.new()
	add_child(chassis_pivot)

	var half_wb: float = spec.wheelbase_m * 0.5
	var half_tw: float = spec.track_width_m * 0.5
	var body_len: float = spec.wheelbase_m + 1.75
	var body_wid: float = spec.track_width_m + 0.26

	var trim_mat := _make_mat(Color("#1c1e22"), 0.72, 0.15)
	var glass_mat := _make_mat(Color(0.12, 0.16, 0.23, 0.6), 0.08, 0.1)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var chrome_mat := _make_mat(Color("#d4d4d8"), 0.16, 0.92)

	var lower_body := MeshInstance3D.new()
	var lb_m := BoxMesh.new()
	lb_m.size = Vector3(body_wid, 0.54, body_len)
	lower_body.mesh = lb_m
	lower_body.material_override = body_mat
	lower_body.position = Vector3(0.0, 0.54, 0.0)
	chassis_pivot.add_child(lower_body)

	var cabin := MeshInstance3D.new()
	var cb_m := BoxMesh.new()
	cb_m.size = Vector3(body_wid - 0.22, 0.52, 1.85)
	cabin.mesh = cb_m
	cabin.material_override = body_mat
	cabin.position = Vector3(0.0, 1.06, -0.34)
	chassis_pivot.add_child(cabin)

	var windshield := MeshInstance3D.new()
	var ws_m := BoxMesh.new()
	ws_m.size = Vector3(body_wid - 0.26, 0.04, 0.82)
	windshield.mesh = ws_m
	windshield.material_override = glass_mat
	windshield.position = Vector3(0.0, 1.1, 0.56)
	windshield.rotation.x = 0.62
	chassis_pivot.add_child(windshield)

	var rear_win := MeshInstance3D.new()
	rear_win.mesh = ws_m
	rear_win.material_override = glass_mat
	rear_win.position = Vector3(0.0, 1.12, -1.2)
	rear_win.rotation.x = -0.52
	chassis_pivot.add_child(rear_win)

	var fb := MeshInstance3D.new()
	var b_m := BoxMesh.new()
	b_m.size = Vector3(body_wid + 0.08, 0.28, 0.26)
	fb.mesh = b_m
	fb.material_override = trim_mat
	fb.position = Vector3(0.0, 0.36, body_len * 0.5)
	chassis_pivot.add_child(fb)

	var rb := MeshInstance3D.new()
	rb.mesh = b_m
	rb.material_override = trim_mat
	rb.position = Vector3(0.0, 0.37, -body_len * 0.5)
	chassis_pivot.add_child(rb)

	var hl_m := BoxMesh.new()
	hl_m.size = Vector3(0.32, 0.13, 0.08)
	for sx in [0.62, -0.62]:
		var hl := MeshInstance3D.new()
		hl.mesh = hl_m
		hl.material_override = headlight_mat
		hl.position = Vector3(sx, 0.56, body_len * 0.5 + 0.04)
		chassis_pivot.add_child(hl)
		var tl := MeshInstance3D.new()
		tl.mesh = hl_m
		tl.material_override = taillight_mat
		tl.position = Vector3(sx, 0.64, -body_len * 0.5 - 0.04)
		chassis_pivot.add_child(tl)

	hood_pivot = Node3D.new()
	hood_pivot.position = Vector3(0.0, 0.85, 0.72)
	chassis_pivot.add_child(hood_pivot)
	var hood_panel := MeshInstance3D.new()
	var hp_m := BoxMesh.new()
	hp_m.size = Vector3(body_wid - 0.3, 0.06, 1.38)
	hood_panel.mesh = hp_m
	hood_panel.material_override = body_mat
	hood_panel.position = Vector3(0.0, 0.02, 0.68)
	hood_panel.rotation.x = 0.08
	hood_pivot.add_child(hood_panel)

	engine_node = Node3D.new()
	engine_node.position = Vector3(0.0, 0.66, 1.34)
	chassis_pivot.add_child(engine_node)
	var blk := MeshInstance3D.new()
	var blk_m := BoxMesh.new()
	blk_m.size = Vector3(0.56, 0.36, 0.68)
	blk.mesh = blk_m
	blk.material_override = _make_mat(Color("#6b7280"), 0.4, 0.7)
	engine_node.add_child(blk)
	var vc := MeshInstance3D.new()
	var vc_m := BoxMesh.new()
	vc_m.size = Vector3(0.36, 0.11, 0.62)
	vc.mesh = vc_m
	vc.material_override = _make_mat(Color("#9ca3af"), 0.25, 0.8)
	vc.position = Vector3(0.0, 0.22, 0.0)
	engine_node.add_child(vc)

	turbo_node = Node3D.new()
	turbo_node.position = Vector3(0.34, 0.7, 1.65)
	chassis_pivot.add_child(turbo_node)
	var snail := MeshInstance3D.new()
	var sm := TorusMesh.new()
	sm.inner_radius = 0.06
	sm.outer_radius = 0.15
	snail.mesh = sm
	snail.material_override = _make_mat(Color("#06b6d4"), 0.22, 0.85)
	turbo_node.add_child(snail)

	trunk_pivot = Node3D.new()
	trunk_pivot.position = Vector3(0.0, 0.86, -1.52)
	chassis_pivot.add_child(trunk_pivot)
	var trunk_lid := MeshInstance3D.new()
	var tl_m := BoxMesh.new()
	tl_m.size = Vector3(body_wid - 0.3, 0.06, 0.64)
	trunk_lid.mesh = tl_m
	trunk_lid.material_override = body_mat
	trunk_lid.position = Vector3(0.0, 0.02, -0.32)
	trunk_pivot.add_child(trunk_lid)

	var cargo_m := BoxMesh.new()
	cargo_m.size = Vector3(0.34, 0.22, 0.34)
	var cargo_mat := _make_mat(Color("#b45309"), 0.78)
	for i in range(3):
		var cbox := MeshInstance3D.new()
		cbox.mesh = cargo_m
		cbox.material_override = cargo_mat
		cbox.position = Vector3(-0.38 + float(i) * 0.38, 0.72, -1.8)
		cbox.visible = false
		chassis_pivot.add_child(cbox)
		trunk_cargo_meshes.append(cbox)

	nitro_node = Node3D.new()
	nitro_node.position = Vector3(-0.46, 0.68, -1.66)
	chassis_pivot.add_child(nitro_node)
	var bottle := MeshInstance3D.new()
	var bt_m := CylinderMesh.new()
	bt_m.top_radius = 0.08
	bt_m.bottom_radius = 0.08
	bt_m.height = 0.36
	bottle.mesh = bt_m
	bottle.material_override = _make_mat(Color("#0284c7"), 0.2, 0.7)
	bottle.rotation.z = PI * 0.5
	nitro_node.add_child(bottle)

	exhaust_node = Node3D.new()
	exhaust_node.position = Vector3(-0.46, 0.28, -body_len * 0.5 - 0.08)
	chassis_pivot.add_child(exhaust_node)
	var tip := MeshInstance3D.new()
	var tp_m := CylinderMesh.new()
	tp_m.top_radius = 0.065
	tp_m.bottom_radius = 0.065
	tp_m.height = 0.24
	tip.mesh = tp_m
	tip.material_override = chrome_mat
	tip.rotation.x = PI * 0.5
	exhaust_node.add_child(tip)

	aero_node = Node3D.new()
	aero_node.position = Vector3(0.0, 0.96, -body_len * 0.5 + 0.14)
	chassis_pivot.add_child(aero_node)
	var wing := MeshInstance3D.new()
	var wg_m := BoxMesh.new()
	wg_m.size = Vector3(body_wid - 0.08, 0.04, 0.24)
	wing.mesh = wg_m
	wing.material_override = _make_mat(Color("#18181b"), 0.3, 0.4)
	wing.position = Vector3(0.0, 0.2, 0.0)
	wing.rotation.x = -0.14
	aero_node.add_child(wing)
	var strut_m := BoxMesh.new()
	strut_m.size = Vector3(0.04, 0.22, 0.12)
	for sx in [0.45, -0.45]:
		var st := MeshInstance3D.new()
		st.mesh = strut_m
		st.material_override = trim_mat
		st.position = Vector3(sx, 0.08, 0.0)
		aero_node.add_child(st)

	var wheel_coords: Array = [
		{"key": "wheel_fl", "x": half_tw + 0.14, "z": half_wb, "side": 1.0},
		{"key": "wheel_fr", "x": -(half_tw + 0.14), "z": half_wb, "side": -1.0},
		{"key": "wheel_rl", "x": half_tw + 0.14, "z": -half_wb, "side": 1.0},
		{"key": "wheel_rr", "x": -(half_tw + 0.14), "z": -half_wb, "side": -1.0}
	]
	var tire_m := CylinderMesh.new()
	tire_m.top_radius = spec.wheel_radius_m
	tire_m.bottom_radius = spec.wheel_radius_m
	tire_m.height = 0.24
	var tire_mat := _make_mat(Color("#18181b"), 0.88, 0.05)
	var rim_m := CylinderMesh.new()
	rim_m.top_radius = spec.wheel_radius_m * 0.62
	rim_m.bottom_radius = spec.wheel_radius_m * 0.62
	rim_m.height = 0.25
	var nut_m := CylinderMesh.new()
	nut_m.top_radius = 0.018
	nut_m.bottom_radius = 0.018
	nut_m.height = 0.04
	var nut_mat := _make_mat(Color("#facc15"), 0.2, 0.9)

	for wc in wheel_coords:
		var steer_p := Node3D.new()
		steer_p.position = Vector3(float(wc["x"]), spec.wheel_radius_m, float(wc["z"]))
		add_child(steer_p)

		var cal_mat := _make_mat(Color("#52525b"), 0.3, 0.6)
		var cal := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.08, 0.14, 0.1)
		cal.mesh = cm
		cal.material_override = cal_mat
		cal.position = Vector3(float(wc["side"]) * 0.02, 0.04, -0.14)
		steer_p.add_child(cal)

		var str_mat := _make_mat(Color("#3f3f46"), 0.4, 0.6)
		var strut := MeshInstance3D.new()
		var stm := CylinderMesh.new()
		stm.top_radius = 0.045
		stm.bottom_radius = 0.045
		stm.height = 0.42
		strut.mesh = stm
		strut.material_override = str_mat
		strut.position = Vector3(-float(wc["side"]) * 0.14, 0.24, 0.0)
		steer_p.add_child(strut)

		var spin_p := Node3D.new()
		steer_p.add_child(spin_p)
		var tire_g := Node3D.new()
		spin_p.add_child(tire_g)

		var tire_mi := MeshInstance3D.new()
		tire_mi.mesh = tire_m
		tire_mi.material_override = tire_mat
		tire_mi.rotation.z = PI * 0.5
		tire_g.add_child(tire_mi)

		var rim_mat := _make_mat(Color("#d4d4d8"), 0.22, 0.85)
		var rim_mi := MeshInstance3D.new()
		rim_mi.mesh = rim_m
		rim_mi.material_override = rim_mat
		rim_mi.rotation.z = PI * 0.5
		tire_g.add_child(rim_mi)

		var lugs: Array = []
		for off in [Vector2(0.07, 0.0), Vector2(-0.07, 0.0), Vector2(0.0, 0.07), Vector2(0.0, -0.07)]:
			var nut := MeshInstance3D.new()
			nut.mesh = nut_m
			nut.material_override = nut_mat
			nut.rotation.z = PI * 0.5
			nut.position = Vector3(float(wc["side"]) * 0.135, off.x, off.y)
			tire_g.add_child(nut)
			lugs.append(nut)

		wheels[str(wc["key"])] = {
			"steer": steer_p,
			"spin": spin_p,
			"tire_group": tire_g,
			"base_y": spec.wheel_radius_m,
			"lugs": lugs,
			"rim_mat": rim_mat,
			"stripe_mat": rim_mat,
			"caliper_mat": cal_mat,
			"strut_mat": str_mat
		}

	jack_node = Node3D.new()
	var jb := MeshInstance3D.new()
	var jb_m := BoxMesh.new()
	jb_m.size = Vector3(0.45, 0.08, 0.9)
	jb.mesh = jb_m
	jb.material_override = _make_mat(Color("#dc2626"), 0.4, 0.5)
	jb.position = Vector3(half_tw + 0.3, 0.05, 0.1)
	jack_node.add_child(jb)
	jack_node.visible = false
	add_child(jack_node)

func _build_lights_and_flames(spec: CarSpec) -> void:
	var half_len: float = (spec.wheelbase_m + 1.75) * 0.5
	hl_left = SpotLight3D.new()
	hl_left.light_color = Color("#fffbeb")
	hl_left.spot_range = 68.0
	hl_left.spot_angle = 32.0
	hl_left.light_energy = 0.0
	hl_left.position = Vector3(0.62, 0.62, half_len)
	hl_left.rotation.y = PI
	chassis_pivot.add_child(hl_left)

	hl_right = SpotLight3D.new()
	hl_right.light_color = Color("#fffbeb")
	hl_right.spot_range = 68.0
	hl_right.spot_angle = 32.0
	hl_right.light_energy = 0.0
	hl_right.position = Vector3(-0.62, 0.62, half_len)
	hl_right.rotation.y = PI
	chassis_pivot.add_child(hl_right)

	var flame_m := CylinderMesh.new()
	flame_m.top_radius = 0.01
	flame_m.bottom_radius = 0.08
	flame_m.height = 0.45
	var f_mat := _make_mat(Color("#38bdf8"), 0.1)
	f_mat.emission_enabled = true
	f_mat.emission = Color("#38bdf8")
	f_mat.emission_energy_multiplier = 3.0

	flame_left = MeshInstance3D.new()
	flame_left.mesh = flame_m
	flame_left.material_override = f_mat
	flame_left.rotation.x = -PI * 0.5
	flame_left.position = Vector3(-0.46, 0.28, -half_len - 0.28)
	flame_left.visible = false
	chassis_pivot.add_child(flame_left)

	flame_right = MeshInstance3D.new()
	flame_right.mesh = flame_m
	flame_right.material_override = f_mat
	flame_right.rotation.x = -PI * 0.5
	flame_right.position = Vector3(0.46, 0.28, -half_len - 0.28)
	flame_right.visible = false
	chassis_pivot.add_child(flame_right)

func _add_car_hitbox(parent: Node3D, size: Vector3, pos: Vector3, kind: String, slot_key: String = "") -> void:
	var area := Area3D.new()
	area.collision_layer = 2
	area.collision_mask = 0
	area.position = pos
	area.set_meta("interact_kind", kind)
	if slot_key != "":
		area.set_meta("slot_key", slot_key)
	var cs := CollisionShape3D.new()
	var bm := BoxShape3D.new()
	bm.size = size
	cs.shape = bm
	area.add_child(cs)
	parent.add_child(area)

func _build_interaction_hitboxes(spec: CarSpec) -> void:
	var half_tw: float = spec.track_width_m * 0.5 + 0.18
	var half_len: float = (spec.wheelbase_m + 1.75) * 0.5
	_add_car_hitbox(chassis_pivot, Vector3(0.28, 0.78, 1.2), Vector3(half_tw, 0.75, -0.05), "car_door")
	_add_car_hitbox(chassis_pivot, Vector3(0.28, 0.78, 1.2), Vector3(-half_tw, 0.75, -0.05), "car_door")
	_add_car_hitbox(hood_pivot, Vector3(1.44, 0.18, 1.4), Vector3(0.0, 0.02, 0.68), "hood")
	_add_car_hitbox(trunk_pivot, Vector3(1.44, 0.18, 0.68), Vector3(0.0, 0.02, -0.32), "trunk")
	_add_car_hitbox(chassis_pivot, Vector3(1.3, 0.28, 0.56), Vector3(0.0, 0.56, -half_len + 0.35), "trunk_bay")

	for i in range(3):
		_add_car_hitbox(chassis_pivot, Vector3(0.36, 0.28, 0.36), Vector3(-0.38 + float(i) * 0.38, 0.72, -half_len + 0.35), "trunk_item", str(i))

	_add_car_hitbox(chassis_pivot, Vector3(0.7, 0.45, 0.78), Vector3(0.0, 0.66, 1.34), "slot", "engine")
	_add_car_hitbox(chassis_pivot, Vector3(0.4, 0.38, 0.4), Vector3(0.34, 0.68, 1.65), "slot", "turbo")
	_add_car_hitbox(chassis_pivot, Vector3(0.34, 0.3, 0.38), Vector3(-0.46, 0.3, -half_len - 0.05), "slot", "exhaust")
	_add_car_hitbox(chassis_pivot, Vector3(1.5, 0.3, 0.36), Vector3(0.0, 1.05, -half_len + 0.15), "slot", "aero")
	_add_car_hitbox(chassis_pivot, Vector3(0.42, 0.3, 0.3), Vector3(-0.46, 0.68, -half_len + 0.45), "slot", "nitro")
	_add_car_hitbox(chassis_pivot, Vector3(0.34, 0.38, 0.34), Vector3(0.76, 0.56, actual_wheelbase * 0.5), "slot", "suspension")
	_add_car_hitbox(chassis_pivot, Vector3(0.3, 0.34, 0.34), Vector3(-0.76, 0.36, actual_wheelbase * 0.5), "slot", "brakes")

	for key in wheels.keys():
		_add_car_hitbox(wheels[key]["steer"], Vector3(0.38, 0.74, 0.74), Vector3.ZERO, "slot", str(key))

func sync_from_state(car: Dictionary, dt: float) -> void:
	if str(car.get("specId", "coupe_84")) != active_spec_id:
		reload_car_model()

	position = Vector3(float(car["x"]), float(car["y"]), float(car["z"]))
	rotation.y = float(car["yaw"])
	visible = bool(car.get("owned", false)) or str(GameState.save.get("narrativeStage", "")) in ["buy_first_car", "collect_debt"]

	body_mat.albedo_color = Color(str(car.get("paintColor", "#7f8c8d")))

	var target_hood: float = -1.05 if bool(car.get("hoodOpen", false)) else 0.0
	hood_pivot.rotation.x = lerpf(hood_pivot.rotation.x, target_hood, minf(1.0, dt * 10.0))

	var target_trunk: float = 1.1 if bool(car.get("trunkOpen", false)) else 0.0
	trunk_pivot.rotation.x = lerpf(trunk_pivot.rotation.x, target_trunk, minf(1.0, dt * 10.0))

	var cal: Dictionary = car.get("calibration", {})
	var ride_off: float = float(cal.get("rideHeightMm", 0.0)) * 0.0012
	var target_y: float = 0.22 if bool(car.get("jacked", false)) else ride_off
	chassis_pivot.position.y = lerpf(chassis_pivot.position.y, target_y, minf(1.0, dt * 8.0))
	jack_node.visible = bool(car.get("jacked", false))

	var slots: Dictionary = car.get("slots", {})
	engine_node.visible = str(slots["engine"]["partId"]) != ""
	turbo_node.visible = str(slots["turbo"]["partId"]) != ""
	exhaust_node.visible = str(slots["exhaust"]["partId"]) != ""
	nitro_node.visible = str(slots["nitro"]["partId"]) != ""
	aero_node.visible = str(slots["aero"]["partId"]) != ""

	var trunk_parts: Array = car.get("trunkParts", [])
	for i in range(trunk_cargo_meshes.size()):
		trunk_cargo_meshes[i].visible = i < trunk_parts.size()

	for key in wheels.keys():
		var w: Dictionary = wheels[key]
		var sl: Dictionary = slots[key]
		var has_tire: bool = str(sl["partId"]) != ""
		w["tire_group"].visible = has_tire
		var base_y: float = float(w.get("base_y", 0.34))
		w["steer"].position.y = (base_y + 0.20) if bool(car.get("jacked", false)) else base_y
		if has_tire and not using_custom_glb:
			var pid: String = str(sl["partId"])
			w["rim_mat"].albedo_color = Color("#27272a") if pid == "tire_semislick" else (Color("#e4e4e7") if pid == "tire_rain_sport" else Color("#a1a1aa"))
		var lugs: Array = w["lugs"]
		var tight: int = int(sl.get("boltsTight", 0))
		for i in range(lugs.size()):
			lugs[i].visible = i < tight

func set_lights(headlights_on: bool, braking: bool, nitro_on: bool) -> void:
	headlight_mat.emission_energy_multiplier = 2.4 if headlights_on else 0.12
	var energy: float = 6.5 if headlights_on else 0.0
	hl_left.light_energy = energy
	hl_right.light_energy = energy
	taillight_mat.emission_energy_multiplier = 2.8 if braking else (1.1 if headlights_on else 0.2)
	flame_left.visible = nitro_on
	flame_right.visible = nitro_on

func step_driving_physics(dt: float, world_ref: Node3D, sound_ref: Node) -> void:
	var car: Dictionary = GameState.save["car"]
	var spec: CarSpec = GameData.get_car_spec(str(car.get("specId", "coupe_84")))
	var w: Dictionary = GameState.get_weather_now()
	var perf: Dictionary = GameData.compute_car_performance(car, str(w["condition"]), float(w["roadWetness"]))

	var in_countdown: bool = (not GameState.active_race.is_empty()) and float(GameState.active_race.get("countdownSec", 0.0)) > 0.0
	var wants_gas: bool = Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var throttle: float = 0.0 if in_countdown else (1.0 if wants_gas else 0.0)
	var brake: float = 0.0 if in_countdown else (1.0 if (Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) else 0.0)
	var steer_in: float = 0.0
	if not in_countdown:
		steer_in = (1.0 if (Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)) else 0.0) - (1.0 if (Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) else 0.0)
	var handbrake: bool = in_countdown or Input.is_physical_key_pressed(KEY_SPACE)

	# Nitrous
	var wants_nitro: bool = Input.is_physical_key_pressed(KEY_SHIFT)
	GameState.nitro_active = wants_nitro and (not in_countdown) and throttle > 0.0 and int(perf["nitroCapacity"]) > 0 and float(car.get("nitroCharge", 0.0)) > 1.0
	if GameState.nitro_active:
		car["nitroCharge"] = maxf(0.0, float(car["nitroCharge"]) - dt * 24.0)
	elif int(perf["nitroCapacity"]) > 0:
		car["nitroCharge"] = minf(float(perf["nitroCapacity"]), float(car.get("nitroCharge", 0.0)) + dt * 2.5)

	if drift_exit_boost > 0.0:
		drift_exit_boost = maxf(0.0, drift_exit_boost - dt)

	# Geometry & Mass modifiers from CarSpec / GLB
	var wb: float = maxf(1.6, actual_wheelbase if actual_wheelbase > 1.2 else spec.wheelbase_m)
	var tw: float = maxf(1.1, actual_track_width if actual_track_width > 0.9 else spec.track_width_m)
	var mass_ratio: float = clampf(1050.0 / maxf(600.0, float(perf["weightKg"])), 0.55, 1.35)
	var wb_agility: float = clampf(2.48 / wb, 0.76, 1.22)
	var tw_stability: float = clampf(tw / 1.48, 0.85, 1.20)
	var dt_mode: int = spec.drivetrain # 0=FWD, 1=RWD, 2=AWD

	var max_speed_ms: float = 12.5 if int(perf["looseBoltsCount"]) > 0 else (float(perf["topSpeedKmh"]) / 3.6) * (1.20 if GameState.nitro_active else 1.0)
	var yaw: float = float(car["yaw"])
	var fwd_x: float = sin(yaw)
	var fwd_z: float = cos(yaw)
	var right_x: float = cos(yaw)
	var right_z: float = -sin(yaw)

	var fwd_speed: float = 0.0 if in_countdown else (vel_x * fwd_x + vel_z * fwd_z)
	var lat_speed: float = 0.0 if in_countdown else (vel_x * right_x + vel_z * right_z)

	# Longitudinal weight transfer & Drivetrain launch bite
	var weight_transfer: float = clampf(-prev_accel / 18.0, -0.18, 0.18)
	var launch_bite: float = 1.24 if dt_mode == 2 else (1.04 if dt_mode == 0 else 0.96)
	var low_speed_t: float = 1.0 - minf(1.0, absf(fwd_speed) / 18.0)
	var traction_mult: float = lerpf(1.0, launch_bite, low_speed_t)

	var accel: float = 0.0
	if throttle > 0.0:
		var nitro_mult: float = 1.62 if GameState.nitro_active else 1.0
		var exit_mult: float = 1.18 if drift_exit_boost > 0.0 else 1.0
		accel = 6.6 * float(perf["accelPower"]) * traction_mult * nitro_mult * exit_mult * (1.0 - 0.42 * minf(1.0, absf(fwd_speed) / maxf(10.0, max_speed_ms)))
	if brake > 0.0:
		if fwd_speed > 1.2:
			accel -= 22.0 * float(perf["brakePower"]) * (0.85 + 0.15 * mass_ratio)
		else:
			accel -= 6.2 * (0.9 + 0.1 * mass_ratio)
	prev_accel = lerpf(prev_accel, accel, minf(1.0, dt * 10.0))

	var drag: float = 0.00075 * fwd_speed * absf(fwd_speed) + (signf(fwd_speed) * 0.22 if absf(fwd_speed) > 0.05 else 0.0)
	var next_fwd: float = 0.0 if in_countdown else fwd_speed + (accel - drag) * dt
	if throttle == 0.0 and brake == 0.0 and absf(next_fwd) < 0.15:
		next_fwd = 0.0
	next_fwd = clampf(next_fwd, -13.0, max_speed_ms)

	# NFS MW Crisp Turn-In & Speed-Sensitive Steering
	var speed_factor: float = minf(1.0, absf(next_fwd) / 5.5)
	var target_steer: float = steer_in * 0.64 * (1.0 - minf(0.54, absf(next_fwd) / 56.0))
	var steer_rate: float = 14.5 * spec.steering_response * (0.8 + 0.2 * mass_ratio)
	steer_angle = lerpf(steer_angle, target_steer, minf(1.0, dt * steer_rate))

	# Drivetrain & Front Bias Cornering Character
	var bias_turn_mod: float = 1.0 - (spec.front_weight_bias - 0.50) * 1.35
	var dt_turn_mod: float = 1.08 if dt_mode == 2 else 1.0
	if dt_mode == 0: # FWD power understeer
		dt_turn_mod = (1.0 - throttle * 0.22 * (absf(steer_angle) / 0.6)) + maxf(0.0, weight_transfer) * 0.8
	elif dt_mode == 1: # RWD throttle oversteer
		dt_turn_mod = 1.0 + throttle * 0.32 * spec.drift_slip_factor * minf(1.0, absf(steer_angle) / 0.45)
	else: # AWD controllable 4-wheel drift
		dt_turn_mod = 1.08 + throttle * 0.14 * spec.drift_slip_factor * minf(1.0, absf(steer_angle) / 0.45)

	var hb_yaw_mult: float = (1.48 * spec.drift_slip_factor) if (handbrake and absf(next_fwd) > 4.0) else 1.0
	var turn_rate: float = steer_angle * 2.85 * wb_agility * bias_turn_mod * dt_turn_mod * hb_yaw_mult * speed_factor * (1.0 if next_fwd >= -0.2 else -1.0)

	# Slip angle & NFS MW Countersteer Stability Assist
	var slip_angle: float = 0.0
	if not in_countdown and absf(next_fwd) > 2.5:
		slip_angle = atan2(lat_speed, absf(next_fwd))
	GameState.drift_angle_deg = rad_to_deg(slip_angle)

	if not handbrake and absf(slip_angle) > 0.30:
		var excess: float = clampf(absf(slip_angle) - 0.30, 0.0, 0.65)
		var counter_yaw: float = -signf(slip_angle) * excess * spec.stability_assist * 2.8 * dt
		yaw += counter_yaw

	yaw += turn_rate * dt
	car["yaw"] = yaw

	# Aero downforce + Track width lateral grip
	var aero_downforce: float = (0.35 if bool(perf["hasAero"]) else 0.10) * pow(minf(1.0, absf(next_fwd) / 55.0), 2.0)
	var eff_grip: float = (float(perf["effectiveGrip"]) + aero_downforce) * tw_stability
	var lat_damp: float = 4.8 + eff_grip * 5.6
	if handbrake:
		lat_damp = 1.65
	elif dt_mode == 1 and throttle > 0.5 and absf(steer_in) > 0.1:
		lat_damp = 3.2 + eff_grip * 3.8 # RWD powerslide freedom
	elif GameState.nitro_active:
		lat_damp += 2.2 # Nitro pulls straight out of drift

	var next_lat: float = 0.0 if in_countdown else lerpf(lat_speed, 0.0, minf(1.0, dt * lat_damp))

	# Drift exit surge on releasing handbrake with gas
	if was_handbraking and not handbrake and absf(lat_speed) > 2.5 and throttle > 0.0 and not in_countdown:
		next_fwd = minf(max_speed_ms, next_fwd + minf(3.5, absf(lat_speed) * 0.25))
		drift_exit_boost = 0.55
	was_handbraking = handbrake and (not in_countdown)

	var n_fwd_x: float = sin(yaw)
	var n_fwd_z: float = cos(yaw)
	var n_right_x: float = cos(yaw)
	var n_right_z: float = -sin(yaw)

	if in_countdown:
		vel_x = 0.0
		vel_z = 0.0
		GameState.speed_ms = 0.0
		GameState.drift_angle_deg = 0.0
	else:
		vel_x = n_fwd_x * next_fwd + n_right_x * next_lat
		vel_z = n_fwd_z * next_fwd + n_right_z * next_lat
		GameState.speed_ms = Vector2(vel_x, vel_z).length()

	var nx: float = clampf(float(car["x"]) + vel_x * dt, -265.0, 315.0)
	var nz: float = clampf(float(car["z"]) + vel_z * dt, -205.0, 195.0)
	if not world_ref.collides_point(nx, float(car["z"]), 1.35):
		car["x"] = nx
	else:
		vel_x *= -0.28
		sound_ref.play_clunk()
	if not world_ref.collides_point(float(car["x"]), nz, 1.35):
		car["z"] = nz
	else:
		vel_z *= -0.28
		sound_ref.play_clunk()

	# True radius wheel spin, steering & suspension roll/pitch
	wheel_spin += (next_fwd / maxf(0.22, spec.wheel_radius_m)) * dt
	for key in wheels.keys():
		var w_ref: Dictionary = wheels[key]
		w_ref["spin"].rotation.x = wheel_spin
		if key == "wheel_fl" or key == "wheel_fr":
			w_ref["steer"].rotation.y = steer_angle * 0.78

	var stiff_roll: float = maxf(0.3, spec.suspension_stiffness * tw_stability)
	var stiff_pitch: float = maxf(0.3, spec.suspension_stiffness * (wb / 2.5))
	body_roll = lerpf(body_roll, -steer_in * minf(0.08, GameState.speed_ms * 0.0024) / stiff_roll, minf(1.0, dt * 10.0))
	body_pitch = lerpf(body_pitch, -prev_accel * 0.0032 / stiff_pitch, minf(1.0, dt * 9.0))
	chassis_pivot.rotation.z = body_roll
	chassis_pivot.rotation.x = body_pitch

	# 5-speed gearbox
	var kmh: float = GameState.speed_ms * 3.6
	GameState.speed_kmh = int(roundf(kmh))
	if in_countdown:
		GameState.gear = 1
		var target_rev: float = 5600.0 if wants_gas else 950.0
		GameState.rpm = lerpf(GameState.rpm, target_rev, minf(1.0, dt * 9.0))
	elif next_fwd < -0.5:
		GameState.gear = -1
		GameState.rpm = 1200.0 + absf(kmh) * 105.0
	else:
		var top: float = maxf(140.0, float(perf["topSpeedKmh"]))
		var thresholds: Array = [0.0, top * 0.23, top * 0.44, top * 0.66, top * 0.85, top * 1.05]
		var g: int = 1
		while g < 5 and kmh > float(thresholds[g]):
			g += 1
		GameState.gear = g
		var g_min: float = float(thresholds[g - 1]) * 0.72
		var g_max: float = float(thresholds[g])
		var norm: float = clampf((kmh - g_min) / maxf(10.0, g_max - g_min), 0.0, 1.0)
		GameState.rpm = 1150.0 + norm * 5850.0 + (350.0 if throttle > 0.0 else 0.0)

	set_lights(GameState.headlights_on, brake > 0.0 and fwd_speed > 0.5, GameState.nitro_active)
