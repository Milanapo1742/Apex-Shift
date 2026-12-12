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
var smoke_rl: CPUParticles3D
var smoke_rr: CPUParticles3D

# Measured or CarSpec geometry
var active_spec_id: String = ""
var actual_wheelbase: float = 2.46
var actual_track_width: float = 1.48
var using_custom_glb: bool = false

# NFS MW Driving physics & gearbox state
var vel_x: float = 0.0
var vel_y: float = 0.0
var vel_z: float = 0.0
var is_grounded: bool = true
var ground_normal: Vector3 = Vector3.UP
var slope_fwd_y: float = 0.0
var landing_dip: float = 0.0
var steer_angle: float = 0.0
var wheel_spin: float = 0.0
var body_roll: float = 0.0
var body_pitch: float = 0.0
var prev_accel: float = 0.0
var was_handbraking: bool = false
var drift_exit_boost: float = 0.0

var current_gear: int = 1
var current_rpm: float = 950.0
var shift_timer: float = 0.0
var shift_reaction_timer: float = 0.0
var shift_reengage_timer: float = 0.0
var shift_cooldown: float = 0.0
var shift_pop_timer: float = 0.0
var tire_slip_intensity: float = 0.0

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
	GameState.redline_rpm = spec.redline_rpm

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

func reset_gearbox() -> void:
	vel_y = 0.0
	is_grounded = true
	ground_normal = Vector3.UP
	slope_fwd_y = 0.0
	landing_dip = 0.0
	current_gear = 1
	current_rpm = 950.0
	shift_timer = 0.0
	shift_reaction_timer = 0.0
	shift_reengage_timer = 0.0
	shift_cooldown = 0.0
	shift_pop_timer = 0.0
	tire_slip_intensity = 0.0
	GameState.gear = 1
	GameState.rpm = 950.0
	GameState.is_shifting = false
	GameState.shift_flash = 0.0
	GameState.turbo_boost_bar = 0.0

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

func _make_tire_smoke_emitter(pos: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.emitting = false
	p.amount = 24
	p.lifetime = 0.65
	p.local_coords = false
	p.direction = Vector3(0.0, 0.28, -1.0)
	p.spread = 28.0
	p.initial_velocity_min = 1.4
	p.initial_velocity_max = 3.2
	p.gravity = Vector3(0.0, 0.7, 0.0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 2.0

	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	sm.radial_segments = 6
	sm.rings = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.86, 0.89, 0.93, 0.34)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = mat
	p.mesh = sm
	return p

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

	var rl_pos: Vector3 = wheels["wheel_rl"]["steer"].position if wheels.has("wheel_rl") else Vector3(spec.track_width_m * 0.5, 0.16, -spec.wheelbase_m * 0.5)
	var rr_pos: Vector3 = wheels["wheel_rr"]["steer"].position if wheels.has("wheel_rr") else Vector3(-spec.track_width_m * 0.5, 0.16, -spec.wheelbase_m * 0.5)
	smoke_rl = _make_tire_smoke_emitter(Vector3(rl_pos.x, 0.12, rl_pos.z - 0.1))
	smoke_rr = _make_tire_smoke_emitter(Vector3(rr_pos.x, 0.12, rr_pos.z - 0.1))
	add_child(smoke_rl)
	add_child(smoke_rr)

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

	position = Vector3(float(car["x"]), float(car.get("y", 0.0)), float(car["z"]))
	var cyaw: float = float(car["yaw"])
	var up_v: Vector3 = ground_normal.normalized()
	var flat_f := Vector3(sin(cyaw), 0.0, cos(cyaw))
	var r_v: Vector3 = up_v.cross(flat_f)
	if r_v.length_squared() < 0.0001:
		r_v = Vector3(cos(cyaw), 0.0, -sin(cyaw))
	else:
		r_v = r_v.normalized()
	var f_v: Vector3 = r_v.cross(up_v).normalized()
	transform.basis = Basis(r_v, up_v, f_v)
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

	if GameState.mode != "driving":
		if smoke_rl:
			smoke_rl.emitting = false
		if smoke_rr:
			smoke_rr.emitting = false

func set_lights(headlights_on: bool, braking: bool, nitro_on: bool) -> void:
	headlight_mat.emission_energy_multiplier = 2.4 if headlights_on else 0.12
	var energy: float = 6.5 if headlights_on else 0.0
	hl_left.light_energy = energy
	hl_right.light_energy = energy
	taillight_mat.emission_energy_multiplier = 2.8 if braking else (1.1 if headlights_on else 0.2)
	var show_flame: bool = nitro_on or shift_pop_timer > 0.0
	flame_left.visible = show_flame
	flame_right.visible = show_flame

func _eval_torque_curve(rpm_val: float, peak_rpm: float, redline: float) -> float:
	if rpm_val <= peak_rpm:
		var t: float = clampf((rpm_val - 950.0) / maxf(800.0, peak_rpm - 950.0), 0.0, 1.0)
		var smooth_t: float = t * t * (3.0 - 2.0 * t)
		return lerpf(0.74, 1.0, smooth_t)
	var over: float = clampf((rpm_val - peak_rpm) / maxf(800.0, redline - peak_rpm), 0.0, 1.0)
	return lerpf(1.0, 0.86, over * over)

func step_driving_physics(dt: float, world_ref: Node3D, sound_ref: Node) -> void:
	var car: Dictionary = GameState.save["car"]
	var spec: CarSpec = GameData.get_car_spec(str(car.get("specId", "coupe_84")))
	var w: Dictionary = GameState.get_weather_now()
	var perf: Dictionary = GameData.compute_car_performance(car, str(w["condition"]), float(w["roadWetness"]))
	var cal: Dictionary = car.get("calibration", {})
	var slots: Dictionary = car.get("slots", {})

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
	if shift_cooldown > 0.0:
		shift_cooldown = maxf(0.0, shift_cooldown - dt)
	if shift_reengage_timer > 0.0:
		shift_reengage_timer = maxf(0.0, shift_reengage_timer - dt)
	if shift_pop_timer > 0.0:
		shift_pop_timer = maxf(0.0, shift_pop_timer - dt)
	if GameState.shift_flash > 0.0:
		GameState.shift_flash = maxf(0.0, GameState.shift_flash - dt * 1.9)

	if landing_dip > 0.0:
		landing_dip = maxf(0.0, landing_dip - dt * 0.14)

	# Geometry & Mass modifiers from CarSpec / GLB
	var wb: float = maxf(1.6, actual_wheelbase if actual_wheelbase > 1.2 else spec.wheelbase_m)
	var tw: float = maxf(1.1, actual_track_width if actual_track_width > 0.9 else spec.track_width_m)
	var wheel_r: float = maxf(0.24, spec.wheel_radius_m)
	var mass_kg: float = maxf(650.0, float(perf["weightKg"]))
	var mass_ratio: float = clampf(1050.0 / mass_kg, 0.55, 1.35)
	var wb_agility: float = clampf(2.48 / wb, 0.76, 1.22)
	var tw_stability: float = clampf(tw / 1.48, 0.85, 1.20)
	var dt_mode: int = spec.drivetrain # 0=FWD, 1=RWD, 2=AWD

	var max_speed_ms: float = 12.5 if int(perf["looseBoltsCount"]) > 0 else (float(perf["topSpeedKmh"]) / 3.6) * (1.20 if GameState.nitro_active else 1.0)
	var yaw: float = float(car["yaw"])
	var cur_x: float = float(car["x"])
	var cur_y: float = float(car.get("y", 0.0))
	var cur_z: float = float(car["z"])

	var flat_fwd_x: float = sin(yaw)
	var flat_fwd_z: float = cos(yaw)
	var flat_right_x: float = cos(yaw)
	var flat_right_z: float = -sin(yaw)

	# 4-Corner Wheel + Center Ground Raycasts (Layer 1)
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var half_wb: float = wb * 0.48
	var half_tw: float = tw * 0.48
	var corner_offsets: Array = [
		Vector2(half_tw, half_wb),   # FL
		Vector2(-half_tw, half_wb),  # FR
		Vector2(half_tw, -half_wb),  # RL
		Vector2(-half_tw, -half_wb)  # RR
	]
	var hit_heights: Array = [-99999.0, -99999.0, -99999.0, -99999.0]
	var hit_normals_sum := Vector3.ZERO
	var valid_hits: int = 0
	var height_sum: float = 0.0
	var ray_top_off: float = 1.45
	var ray_bot_off: float = 1.85 if is_grounded else 1.25

	if space_state:
		for i in range(4):
			var off: Vector2 = corner_offsets[i]
			var wx: float = cur_x + flat_right_x * off.x + flat_fwd_x * off.y
			var wz: float = cur_z + flat_right_z * off.x + flat_fwd_z * off.y
			var q := PhysicsRayQueryParameters3D.create(
				Vector3(wx, cur_y + ray_top_off, wz),
				Vector3(wx, cur_y - ray_bot_off, wz),
				1
			)
			var h: Dictionary = space_state.intersect_ray(q)
			if not h.is_empty():
				var hn: Vector3 = h["normal"]
				if hn.y >= 0.50:
					var hy: float = float(h["position"].y)
					hit_heights[i] = hy
					height_sum += hy
					hit_normals_sum += hn
					valid_hits += 1

		# Center backup ray if corners missed narrow road seams
		if valid_hits == 0:
			var qc := PhysicsRayQueryParameters3D.create(
				Vector3(cur_x, cur_y + ray_top_off, cur_z),
				Vector3(cur_x, cur_y - ray_bot_off, cur_z),
				1
			)
			var hc: Dictionary = space_state.intersect_ray(qc)
			if not hc.is_empty() and float(hc["normal"].y) >= 0.50:
				height_sum = float(hc["position"].y)
				hit_normals_sum = hc["normal"]
				valid_hits = 1

	if valid_hits > 0:
		var target_y: float = height_sum / float(valid_hits)
		var avg_hn: Vector3 = hit_normals_sum.normalized()
		var target_normal: Vector3 = avg_hn

		var has_fl: bool = hit_heights[0] > -90000.0
		var has_fr: bool = hit_heights[1] > -90000.0
		var has_rl: bool = hit_heights[2] > -90000.0
		var has_rr: bool = hit_heights[3] > -90000.0
		if (has_fl or has_fr) and (has_rl or has_rr) and (has_fl or has_rl) and (has_fr or has_rr):
			var front_y: float = (hit_heights[0] + hit_heights[1]) * 0.5 if (has_fl and has_fr) else (hit_heights[0] if has_fl else hit_heights[1])
			var rear_y: float = (hit_heights[2] + hit_heights[3]) * 0.5 if (has_rl and has_rr) else (hit_heights[2] if has_rl else hit_heights[3])
			var left_y: float = (hit_heights[0] + hit_heights[2]) * 0.5 if (has_fl and has_rl) else (hit_heights[0] if has_fl else hit_heights[2])
			var right_y: float = (hit_heights[1] + hit_heights[3]) * 0.5 if (has_fr and has_rr) else (hit_heights[1] if has_fr else hit_heights[3])
			var p_fwd := (Vector3(flat_fwd_x, 0.0, flat_fwd_z) + Vector3.UP * clampf((front_y - rear_y) / wb, -0.95, 0.95)).normalized()
			var p_right := (Vector3(flat_right_x, 0.0, flat_right_z) + Vector3.UP * clampf((left_y - right_y) / tw, -0.75, 0.75)).normalized()
			var plane_n: Vector3 = p_fwd.cross(p_right).normalized()
			if plane_n.y > 0.45:
				target_normal = avg_hn.lerp(plane_n, 0.65).normalized()

		ground_normal = ground_normal.lerp(target_normal, minf(1.0, dt * 13.0)).normalized()

		if is_grounded:
			if (cur_y - target_y) > 0.52 and vel_y > 1.5:
				is_grounded = false
			else:
				var max_climb: float = maxf(0.45, Vector2(vel_x, vel_z).length() * dt * 1.65)
				var clamped_y: float = target_y if target_y <= cur_y else minf(target_y, cur_y + max_climb)
				var next_y: float = lerpf(cur_y, clamped_y, minf(1.0, dt * 24.0))
				vel_y = clampf((next_y - cur_y) / maxf(0.001, dt), -14.0, 14.0)
				cur_y = next_y
		else:
			vel_y -= 20.0 * dt
			cur_y += vel_y * dt
			if cur_y <= target_y + 0.08 and vel_y <= 1.5:
				landing_dip = clampf(-vel_y * 0.0045, 0.0, 0.036)
				if vel_y < -4.5:
					sound_ref.play_clunk()
				cur_y = target_y
				vel_y = 0.0
				is_grounded = true
	else:
		is_grounded = false
		vel_y -= 20.0 * dt
		cur_y += vel_y * dt
		ground_normal = ground_normal.lerp(Vector3.UP, minf(1.0, dt * 3.5)).normalized()

	car["y"] = cur_y

	# 3D Slope Tangent Frame
	var up_vec: Vector3 = ground_normal.normalized()
	var flat_fwd_v := Vector3(flat_fwd_x, 0.0, flat_fwd_z)
	var right_vec: Vector3 = up_vec.cross(flat_fwd_v)
	if right_vec.length_squared() < 0.0001:
		right_vec = Vector3(flat_right_x, 0.0, flat_right_z)
	else:
		right_vec = right_vec.normalized()
	var fwd_vec: Vector3 = right_vec.cross(up_vec).normalized()
	slope_fwd_y = fwd_vec.y

	var horiz_fwd_x: float = flat_fwd_x
	var horiz_fwd_z: float = flat_fwd_z
	var horiz_right_x: float = flat_right_x
	var horiz_right_z: float = flat_right_z

	var fwd_speed: float = 0.0 if in_countdown else (vel_x * horiz_fwd_x + vel_z * horiz_fwd_z)
	var lat_speed: float = 0.0 if in_countdown else (vel_x * horiz_right_x + vel_z * horiz_right_z)

	# Gearbox Ratios & RPM-Driven Torque Curve
	var ratios: PackedFloat32Array = spec.gear_ratios
	if ratios.is_empty():
		ratios = PackedFloat32Array([3.45, 2.15, 1.48, 1.10, 0.86])
	var gear_bias: float = float(cal.get("gearRatioBias", 0.0))
	var eff_final: float = spec.final_drive * (1.0 - gear_bias * 0.16)
	var eff_redline: float = spec.redline_rpm + (350.0 if int(perf["hp"]) > int(spec.base_hp) + 35 else 0.0)
	GameState.redline_rpm = eff_redline

	var has_turbo: bool = bool(perf["hasTurbo"]) or spec.car_id == "galant_vr4"
	var has_loud_exhaust: bool = str(slots.get("exhaust", {}).get("partId", "")) == "exhaust_titanium"

	if in_countdown:
		current_gear = 1
		shift_timer = 0.0
		shift_reaction_timer = 0.0
		GameState.is_shifting = false
		var target_rev: float = (eff_redline * 0.82 + sin(Time.get_ticks_msec() * 0.03) * 260.0) if wants_gas else 960.0
		current_rpm = lerpf(current_rpm, target_rev, minf(1.0, dt * 11.0))
		GameState.turbo_boost_bar = lerpf(GameState.turbo_boost_bar, 0.45 if (wants_gas and has_turbo) else 0.0, minf(1.0, dt * 6.0))
	elif fwd_speed < -0.35 or (fwd_speed <= 0.35 and brake > 0.0 and throttle == 0.0):
		current_gear = -1
		shift_timer = 0.0
		shift_reaction_timer = 0.0
		GameState.is_shifting = false
		var rev_wheel_rpm: float = (absf(minf(0.0, fwd_speed)) / (wheel_r * TAU)) * 60.0
		var target_rev_rpm: float = clampf(980.0 + rev_wheel_rpm * 3.15 * eff_final, 950.0, eff_redline * 0.90)
		current_rpm = lerpf(current_rpm, target_rev_rpm, minf(1.0, dt * 12.0))
		GameState.turbo_boost_bar = lerpf(GameState.turbo_boost_bar, 0.0, minf(1.0, dt * 8.0))
	else:
		if current_gear < 1:
			current_gear = 1
		var g_idx: int = clampi(current_gear - 1, 0, ratios.size() - 1)
		var g_ratio: float = float(ratios[g_idx])
		var wheel_rpm: float = (maxf(0.0, fwd_speed) / (wheel_r * TAU)) * 60.0
		var mech_rpm: float = wheel_rpm * g_ratio * eff_final

		# Clutch launch slip below ~10 m/s
		var launch_rpm: float = 950.0 + throttle * (3400.0 if dt_mode == 2 else 2550.0)
		var clutch_blend: float = clampf(fwd_speed / 10.5, 0.0, 1.0)
		var target_rpm: float = clampf(maxf(mech_rpm, lerpf(launch_rpm, mech_rpm, clutch_blend)), 920.0, eff_redline + 140.0)

		if shift_timer > 0.0:
			shift_timer = maxf(0.0, shift_timer - dt)
			GameState.is_shifting = true
			current_rpm = lerpf(current_rpm, target_rpm, minf(1.0, dt * 8.5))
			GameState.turbo_boost_bar = lerpf(GameState.turbo_boost_bar, 0.05, minf(1.0, dt * 14.0))
			if shift_timer <= 0.0:
				shift_reengage_timer = 0.14
		elif shift_reaction_timer > 0.0:
			shift_reaction_timer = maxf(0.0, shift_reaction_timer - dt)
			GameState.is_shifting = false
			var limiter_rpm: float = eff_redline - 90.0 + sin(Time.get_ticks_msec() * 0.05) * 110.0
			current_rpm = lerpf(current_rpm, clampf(maxf(target_rpm, limiter_rpm), 920.0, eff_redline + 120.0), minf(1.0, dt * 14.0))
			if throttle <= 0.05 or handbrake:
				shift_reaction_timer = 0.0
			elif shift_reaction_timer <= 0.0:
				current_gear += 1
				var tuned_shift: float = spec.shift_time_sec * (0.80 if int(perf["hp"]) > int(spec.base_hp) + 45 else 1.0)
				shift_timer = clampf(tuned_shift, 0.18, 0.85)
				shift_cooldown = 0.42
				GameState.shift_flash = 1.0
				if has_turbo or has_loud_exhaust:
					shift_pop_timer = 0.14
				sound_ref.play_shift(has_turbo, true)
		else:
			GameState.is_shifting = false
			current_rpm = lerpf(current_rpm, target_rpm, minf(1.0, dt * 14.0))

			# Auto-manual upshift: wait reaction delay near redline before clutching in (hold gears longer on uphill climbs)
			var is_climbing: bool = is_grounded and slope_fwd_y > 0.04
			var upshift_rpm: float = lerpf(eff_redline * 0.72, eff_redline - 220.0, throttle)
			if is_climbing:
				upshift_rpm = maxf(upshift_rpm, eff_redline - 120.0)
			var steep_hold: bool = is_climbing and slope_fwd_y > 0.14 and current_rpm < (eff_redline - 180.0)
			if shift_cooldown <= 0.0 and current_gear < ratios.size() and throttle > 0.1 and not handbrake and not steep_hold and current_rpm >= upshift_rpm:
				var react_time: float = spec.shift_reaction_delay * (0.80 if int(perf["hp"]) > int(spec.base_hp) + 45 else 1.0)
				if react_time > 0.02:
					shift_reaction_timer = react_time
				else:
					current_gear += 1
					var tuned_shift: float = spec.shift_time_sec * (0.80 if int(perf["hp"]) > int(spec.base_hp) + 45 else 1.0)
					shift_timer = clampf(tuned_shift, 0.18, 0.85)
					shift_cooldown = 0.42
					GameState.shift_flash = 1.0
					if has_turbo or has_loud_exhaust:
						shift_pop_timer = 0.14
					sound_ref.play_shift(has_turbo, true)

			# Auto-manual downshift when dropping below powerband (kicks down sooner on climbs!)
			elif shift_cooldown <= 0.0 and current_gear > 1:
				var down_thresh: float = 4050.0 if (is_climbing and throttle > 0.4) else (3200.0 if throttle > 0.5 else 2100.0)
				var prev_ratio: float = float(ratios[current_gear - 2])
				var projected_rpm: float = wheel_rpm * prev_ratio * eff_final
				if current_rpm < down_thresh and projected_rpm < eff_redline * 0.92:
					current_gear -= 1
					shift_timer = 0.13 if is_climbing else 0.20
					shift_cooldown = 0.35
					GameState.shift_flash = 0.70
					sound_ref.play_shift(false, false)

		# Turbo spool builds above 2600 RPM under throttle
		var max_psi: float = float(cal.get("turboPsi", 1.0)) if bool(perf["hasTurbo"]) else (0.85 if spec.car_id == "galant_vr4" else 0.0)
		var spool_target: float = 0.0
		if max_psi > 0.0 and throttle > 0.15 and not GameState.is_shifting:
			var spool_norm: float = clampf((current_rpm - 2400.0) / 2600.0, 0.0, 1.0)
			spool_target = max_psi * spool_norm
		GameState.turbo_boost_bar = lerpf(GameState.turbo_boost_bar, spool_target, minf(1.0, dt * 4.5))

	# Longitudinal weight transfer & Drivetrain launch bite
	var weight_transfer: float = clampf(-prev_accel / 18.0, -0.18, 0.18)
	var launch_bite: float = 1.24 if dt_mode == 2 else (1.02 if dt_mode == 0 else 0.94)
	var low_speed_t: float = 1.0 - minf(1.0, absf(fwd_speed) / 16.0)
	var traction_mult: float = lerpf(1.0, launch_bite, low_speed_t)

	var accel: float = 0.0
	if is_grounded:
		var climbing_now: bool = slope_fwd_y > 0.03
		if throttle > 0.0:
			if fwd_speed < -0.35:
				accel += 20.0 * float(perf["brakePower"]) * (0.85 + 0.15 * mass_ratio)
			elif current_gear >= 1:
				var g_ratio_now: float = float(ratios[clampi(current_gear - 1, 0, ratios.size() - 1)])
				var torque_curve: float = _eval_torque_curve(current_rpm, spec.peak_torque_rpm, eff_redline)
				var spool_mult: float = 1.0 + GameState.turbo_boost_bar * 0.16
				var dt_eff: float = 0.88 if dt_mode == 1 else (0.90 if dt_mode == 0 else 0.85)
				var arcade_drive: float = 1.34
				var wheel_force_n: float = (float(perf["torque"]) * torque_curve * spool_mult * g_ratio_now * eff_final * dt_eff * arcade_drive) / wheel_r
				var nitro_mult: float = 1.58 if GameState.nitro_active else 1.0
				var exit_mult: float = 1.20 if drift_exit_boost > 0.0 else 1.0
				var shift_drive: float = (0.45 if climbing_now else 0.0) if GameState.is_shifting else 1.0
				var clutch_bite: float = 1.0 - (shift_reengage_timer / 0.14) * 0.35 if shift_reengage_timer > 0.0 else 1.0
				var react_taper: float = 0.75 if shift_reaction_timer > 0.0 else 1.0
				var speed_headroom: float = clampf(1.0 - pow(maxf(0.0, fwd_speed) / maxf(10.0, max_speed_ms * 1.05), 4.0), 0.0, 1.0)
				accel = (wheel_force_n / mass_kg) * traction_mult * nitro_mult * exit_mult * shift_drive * clutch_bite * react_taper * speed_headroom
		if brake > 0.0:
			if fwd_speed > 0.35:
				accel -= 21.0 * float(perf["brakePower"]) * (0.85 + 0.15 * mass_ratio)
			elif throttle == 0.0:
				accel -= 6.5 * (0.9 + 0.1 * mass_ratio)

		# Uphill / downhill slope gravity along car tangent (balanced so hills tax speed without stalling climbs)
		var grav_scale: float = 0.52 if (slope_fwd_y > 0.0 and throttle > 0.1) else 0.76
		var slope_grav: float = -9.81 * slope_fwd_y * grav_scale
		if absf(fwd_speed) < 0.7 and (brake > 0.0 or handbrake or (throttle == 0.0 and absf(slope_fwd_y) < 0.16)):
			slope_grav = 0.0
		accel += slope_grav
		if climbing_now and throttle > 0.1 and fwd_speed >= -0.35:
			# Prevent rolling backwards when launching or flooring it on steep ramps
			accel = maxf(accel, 2.2 * throttle)

	prev_accel = lerpf(prev_accel, accel, minf(1.0, dt * 10.0))

	# Realistic Quadratic Aerodynamic Drag + Rolling Resistance
	var est_vmax_top: float = maxf(20.0, float(perf["topSpeedKmh"]) / 3.6)
	var top_ratio: float = float(ratios[ratios.size() - 1])
	var est_top_force: float = (float(perf["torque"]) * 0.88 * top_ratio * eff_final * 0.87 * 1.34) / wheel_r
	var aero_k: float = maxf(0.00042, ((est_top_force / mass_kg) - 0.16) / (est_vmax_top * est_vmax_top))
	var drag: float = aero_k * fwd_speed * absf(fwd_speed) + ((signf(fwd_speed) * 0.22 if is_grounded else 0.05) if absf(fwd_speed) > 0.05 else 0.0)

	var next_fwd: float = 0.0 if in_countdown else fwd_speed + (accel - drag) * dt
	if is_grounded and throttle == 0.0 and brake == 0.0 and absf(next_fwd) < 0.18 and absf(slope_fwd_y) < 0.16:
		next_fwd = 0.0
	next_fwd = clampf(next_fwd, -13.0, max_speed_ms * (1.08 if slope_fwd_y < -0.05 else 1.0))

	# Weighty, Progressive NFS MW Turn-In & Self-Centering
	var speed_factor: float = minf(1.0, absf(next_fwd) / 5.5)
	var speed_steer_fade: float = 1.0 - minf(0.64, absf(next_fwd) / 48.0)
	var target_steer: float = steer_in * 0.56 * speed_steer_fade
	var steer_rate: float = (4.8 * spec.steering_response * (0.85 + 0.15 * mass_ratio)) if absf(steer_in) > 0.05 else (7.6 * (0.75 + 0.25 * spec.steering_response))
	steer_angle = lerpf(steer_angle, target_steer, minf(1.0, dt * steer_rate))

	# Drivetrain & Front Bias Cornering Character
	var bias_turn_mod: float = 1.0 - (spec.front_weight_bias - 0.50) * 1.25
	var dt_turn_mod: float = 1.06 if dt_mode == 2 else 1.0
	if dt_mode == 0:
		dt_turn_mod = (1.0 - throttle * 0.22 * (absf(steer_angle) / 0.55)) + maxf(0.0, weight_transfer) * 0.75
	elif dt_mode == 1:
		dt_turn_mod = 1.0 + throttle * 0.28 * spec.drift_slip_factor * minf(1.0, absf(steer_angle) / 0.42)
	else:
		dt_turn_mod = 1.06 + throttle * 0.14 * spec.drift_slip_factor * minf(1.0, absf(steer_angle) / 0.42)

	var hb_yaw_mult: float = (1.42 * spec.drift_slip_factor) if (handbrake and absf(next_fwd) > 4.0) else 1.0
	var turn_authority: float = 1.0 if is_grounded else 0.08
	var turn_rate: float = steer_angle * 2.55 * wb_agility * bias_turn_mod * dt_turn_mod * hb_yaw_mult * speed_factor * turn_authority * (1.0 if next_fwd >= -0.2 else -1.0)

	# Slip angle & NFS MW Countersteer Stability Assist
	var slip_angle: float = 0.0
	if not in_countdown and is_grounded and absf(next_fwd) > 2.5:
		slip_angle = atan2(lat_speed, absf(next_fwd))
	GameState.drift_angle_deg = rad_to_deg(slip_angle)

	if is_grounded and not handbrake and absf(slip_angle) > 0.28:
		var excess: float = clampf(absf(slip_angle) - 0.28, 0.0, 0.65)
		var counter_yaw: float = -signf(slip_angle) * excess * spec.stability_assist * 2.85 * dt
		yaw += counter_yaw

	yaw += turn_rate * dt
	car["yaw"] = yaw

	# Aero downforce + Track width lateral grip
	var aero_downforce: float = (0.36 if bool(perf["hasAero"]) else 0.10) * pow(minf(1.0, absf(next_fwd) / 55.0), 2.0)
	var eff_grip: float = (float(perf["effectiveGrip"]) + aero_downforce) * tw_stability
	var lat_damp: float = 5.0 + eff_grip * 5.8
	if not is_grounded:
		lat_damp = 0.45
	elif handbrake:
		lat_damp = 1.65
	elif dt_mode == 1 and throttle > 0.5 and absf(steer_in) > 0.1 and current_gear <= 3:
		lat_damp = 3.4 + eff_grip * 3.8
	elif GameState.nitro_active:
		lat_damp += 2.4

	var next_lat: float = 0.0 if in_countdown else lerpf(lat_speed, 0.0, minf(1.0, dt * lat_damp))

	# Drift exit surge on releasing handbrake with gas
	if is_grounded and was_handbraking and not handbrake and absf(lat_speed) > 2.5 and throttle > 0.0 and not in_countdown:
		next_fwd = minf(max_speed_ms, next_fwd + minf(3.8, absf(lat_speed) * 0.28))
		drift_exit_boost = 0.60
	was_handbraking = handbrake and (not in_countdown)

	var n_fwd_x: float = sin(yaw)
	var n_fwd_z: float = cos(yaw)
	var n_right_x: float = cos(yaw)
	var n_right_z: float = -sin(yaw)

	# Uphill/downhill pitch reduces horizontal ground projection slightly: cos(asin(slope_fwd_y))
	var slope_horiz_cos: float = sqrt(maxf(0.15, 1.0 - slope_fwd_y * slope_fwd_y)) if is_grounded else 1.0
	if in_countdown:
		vel_x = 0.0
		vel_z = 0.0
		GameState.speed_ms = 0.0
		GameState.drift_angle_deg = 0.0
	else:
		var eff_fwd_horiz: float = next_fwd * slope_horiz_cos
		vel_x = n_fwd_x * eff_fwd_horiz + n_right_x * next_lat
		vel_z = n_fwd_z * eff_fwd_horiz + n_right_z * next_lat
		GameState.speed_ms = Vector2(vel_x, vel_z).length() / maxf(0.5, slope_horiz_cos)

	var nx: float = cur_x + vel_x * dt
	var nz: float = cur_z + vel_z * dt

	if not world_ref.custom_map_active:
		nx = clampf(nx, -265.0, 315.0)
		nz = clampf(nz, -205.0, 195.0)
		if not world_ref.collides_point(nx, cur_z, 1.35):
			car["x"] = nx
		else:
			vel_x *= -0.28
			sound_ref.play_clunk()
		if not world_ref.collides_point(float(car["x"]), nz, 1.35):
			car["z"] = nz
		else:
			vel_z *= -0.28
			sound_ref.play_clunk()
	else:
		# 3D Wall & Guardrail Sliding Collision against custom map Layer 1
		if space_state:
			var probe_dirs: Array = [
				{"dir": fwd_vec, "dist": wb * 0.5 + 0.95},
				{"dir": -fwd_vec, "dist": wb * 0.5 + 0.90},
				{"dir": right_vec, "dist": tw * 0.5 + 0.42},
				{"dir": -right_vec, "dist": tw * 0.5 + 0.42},
				{"dir": (fwd_vec * 0.72 + right_vec * 0.69).normalized(), "dist": 1.65},
				{"dir": (fwd_vec * 0.72 - right_vec * 0.69).normalized(), "dist": 1.65}
			]
			var test_pos := Vector3(nx, cur_y + 0.88 + maxf(0.0, slope_fwd_y) * 0.35, nz)
			for pd in probe_dirs:
				var dvec: Vector3 = pd["dir"]
				var dlen: float = float(pd["dist"])
				var qb := PhysicsRayQueryParameters3D.create(test_pos, test_pos + dvec * dlen, 1)
				var hb: Dictionary = space_state.intersect_ray(qb)
				if not hb.is_empty():
					var hn: Vector3 = hb["normal"]
					if absf(hn.y) < 0.42:
						var hit_p: Vector3 = hb["position"]
						var cur_dist: float = Vector2(hit_p.x - test_pos.x, hit_p.z - test_pos.z).length()
						var pen: float = dlen - cur_dist
						if pen > 0.0:
							var n2 := Vector2(hn.x, hn.z)
							if n2.length_squared() > 0.0001:
								n2 = n2.normalized()
								test_pos.x += n2.x * pen
								test_pos.z += n2.y * pen
								var v_into: float = vel_x * n2.x + vel_z * n2.y
								if v_into < 0.0:
									if v_into < -3.2:
										sound_ref.play_clunk()
									vel_x -= n2.x * v_into * 1.15
									vel_z -= n2.y * v_into * 1.15
									vel_x *= 0.94
									vel_z *= 0.94
			nx = test_pos.x
			nz = test_pos.z

		if not world_ref.is_inside_custom_bounds(nx, cur_y, nz):
			var sp: Vector3 = world_ref.custom_spawn_pos
			car["x"] = sp.x
			car["y"] = sp.y
			car["z"] = sp.z
			car["yaw"] = world_ref.custom_spawn_yaw
			vel_x = 0.0
			vel_y = 0.0
			vel_z = 0.0
			is_grounded = true
			GameState.show_toast("Volviste al inicio del tramo.")
		else:
			car["x"] = nx
			car["z"] = nz

	# True radius wheel spin, steering & suspension roll/pitch (including gear-shift nod & landing!)
	wheel_spin += (next_fwd / wheel_r) * dt
	for key in wheels.keys():
		var w_ref: Dictionary = wheels[key]
		w_ref["spin"].rotation.x = wheel_spin
		if key == "wheel_fl" or key == "wheel_fr":
			w_ref["steer"].rotation.y = steer_angle * 0.78

	var stiff_roll: float = maxf(0.55, spec.suspension_stiffness * tw_stability)
	var stiff_pitch: float = maxf(0.55, spec.suspension_stiffness * (wb / 2.5))
	var shift_dip: float = 0.009 if GameState.is_shifting else 0.0
	var target_roll: float = clampf(-steer_angle * minf(0.036, GameState.speed_ms * 0.0011) / stiff_roll, -0.040, 0.040)
	var target_pitch: float = clampf(-prev_accel * 0.0013 / stiff_pitch, -0.022, 0.032) + shift_dip + landing_dip
	body_roll = lerpf(body_roll, target_roll, minf(1.0, dt * 9.0))
	body_pitch = lerpf(body_pitch, target_pitch, minf(1.0, dt * 9.5))
	chassis_pivot.rotation.z = body_roll
	chassis_pivot.rotation.x = body_pitch

	# Tire Smoke & Screech Intensity (only when grounded!)
	var drift_slip: float = clampf((absf(GameState.drift_angle_deg) - 9.0) / 26.0, 0.0, 1.0) if (is_grounded and GameState.speed_ms > 5.0) else 0.0
	var hb_slide: float = 0.75 if (is_grounded and handbrake and GameState.speed_ms > 4.5 and not in_countdown) else 0.0
	var launch_spin: float = 0.45 if (is_grounded and in_countdown and wants_gas) else 0.0
	tire_slip_intensity = maxf(drift_slip, maxf(hb_slide, launch_spin))
	var emit_smoke: bool = is_grounded and tire_slip_intensity > 0.25
	if smoke_rl:
		smoke_rl.emitting = emit_smoke
	if smoke_rr:
		smoke_rr.emitting = emit_smoke
	sound_ref.update_tire_screech(true, tire_slip_intensity)

	# Sync HUD Telemetry
	GameState.speed_kmh = int(roundf(GameState.speed_ms * 3.6))
	GameState.gear = current_gear
	GameState.rpm = current_rpm

	var is_braking_lights: bool = (brake > 0.0 and fwd_speed > 0.35) or (throttle > 0.0 and fwd_speed < -0.35) or (current_gear == -1 and absf(fwd_speed) > 0.2)
	set_lights(GameState.headlights_on, is_braking_lights, GameState.nitro_active)
