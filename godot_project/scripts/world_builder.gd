extends Node3D

@export var custom_map_scene: PackedScene = null
@export var custom_map_path: String = ""
@export var auto_fix_custom_materials: bool = true

var custom_map_active: bool = false
var custom_map_root: Node3D = null
var custom_map_bounds: AABB = AABB()
var custom_spawn_pos: Vector3 = Vector3.ZERO
var custom_spawn_yaw: float = 0.0
var custom_spawn_marker_found: bool = false
var custom_spawn_resolved: bool = false
var _spawn_marker_priority: int = 0
var _map_bounds_init: bool = false

var colliders: Array = [] # Array of {"minX": float, "maxX": float, "minZ": float, "maxZ": float}
var shelf_slots: Array = []
var asphalt_mat: StandardMaterial3D
var garage_work_light: OmniLight3D
var street_lamp_mat: StandardMaterial3D
var window_glow_mat: StandardMaterial3D

var checkpoint_beacon: Node3D
var delivery_beacon: Node3D
var highway_curve: Curve3D
var traffic_cars: Array = []
var rival_cars: Array = []

var _rain_mm: MultiMeshInstance3D
var _rain_positions: PackedVector3Array = PackedVector3Array()
const RAIN_COUNT := 380

var sun_light: DirectionalLight3D
var world_env: WorldEnvironment
var sky_mat: ProceduralSkyMaterial
var env_res: Environment

func build_world(p_sun: DirectionalLight3D, p_env: WorldEnvironment) -> void:
	sun_light = p_sun
	world_env = p_env
	env_res = world_env.environment
	if env_res and env_res.sky and env_res.sky.sky_material is ProceduralSkyMaterial:
		sky_mat = env_res.sky.sky_material

	custom_map_active = _try_load_custom_map()
	GameState.custom_map_active = custom_map_active

	if custom_map_active:
		_build_beacons_and_rain()
	else:
		_build_terrain_and_water()
		_build_roads_and_highway()
		_build_circuit()
		_build_garage()
		_build_shops()
		_build_starter_area()
		_build_city_and_props()
		_build_traffic_and_rivals()
		_build_beacons_and_rain()

func _try_load_custom_map() -> bool:
	var packed: PackedScene = null
	var chosen_path: String = ""

	if custom_map_scene:
		packed = custom_map_scene
	elif custom_map_path != "" and ResourceLoader.exists(custom_map_path):
		chosen_path = custom_map_path
	elif ResourceLoader.exists("res://scenes/custom_map.tscn"):
		chosen_path = "res://scenes/custom_map.tscn"
	else:
		chosen_path = _find_scene_map_in_dir("res://scenes", ["main.tscn", "hud.tscn"])
		if chosen_path == "":
			if ResourceLoader.exists("res://custom_map.tscn"):
				chosen_path = "res://custom_map.tscn"
			else:
				chosen_path = _find_scene_map_in_dir("res://", [])
		if chosen_path == "":
			chosen_path = _find_first_map_in_dir("res://assets/maps")

	if packed == null and chosen_path != "":
		var res := ResourceLoader.load(chosen_path)
		if res is PackedScene:
			packed = res as PackedScene

	if packed == null:
		return false

	print("[ApexShift] Mapa custom cargado: ", chosen_path if chosen_path != "" else "<PackedScene>")

	var inst := packed.instantiate()
	if not inst is Node3D:
		if inst:
			inst.queue_free()
		return false

	custom_map_root = inst as Node3D
	custom_map_root.name = "CustomMap"
	add_child(custom_map_root)

	_map_bounds_init = false
	custom_map_bounds = AABB()
	custom_spawn_marker_found = false
	custom_spawn_resolved = false
	_spawn_marker_priority = 0
	_prepare_custom_map_tree(custom_map_root, false)

	if not _map_bounds_init:
		custom_map_bounds = AABB(Vector3(-250.0, -20.0, -250.0), Vector3(500.0, 100.0, 500.0))

	if not custom_spawn_marker_found:
		var c: Vector3 = custom_map_bounds.get_center()
		custom_spawn_pos = Vector3(c.x, custom_map_bounds.end.y + 2.0, c.z)
		custom_spawn_yaw = 0.0

	return true

func _find_first_map_in_dir(dir_path: String) -> String:
	var dir := DirAccess.open(dir_path)
	if not dir:
		return ""
	var candidates: Array[String] = []
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and not fname.begins_with(".") and not fname.ends_with(".import"):
			var clean: String = fname.trim_suffix(".remap")
			var low: String = clean.to_lower()
			if low.ends_with(".tscn") or low.ends_with(".scn") or low.ends_with(".glb") or low.ends_with(".gltf"):
				candidates.append(dir_path + "/" + clean)
		fname = dir.get_next()
	dir.list_dir_end()
	candidates.sort()
	# Prefer scene files over raw glb if both exist in assets/maps
	for c in candidates:
		var cl := c.to_lower()
		if cl.ends_with(".tscn") or cl.ends_with(".scn"):
			return c
	return candidates[0] if candidates.size() > 0 else ""

func _find_scene_map_in_dir(dir_path: String, exclude_names: Array) -> String:
	var dir := DirAccess.open(dir_path)
	if not dir:
		return ""
	var candidates: Array[String] = []
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and not fname.begins_with(".") and not fname.ends_with(".import"):
			var clean: String = fname.trim_suffix(".remap")
			var low: String = clean.to_lower()
			if (low.ends_with(".tscn") or low.ends_with(".scn")) and not exclude_names.has(low):
				var prefix: String = dir_path if dir_path.ends_with("/") else (dir_path + "/")
				candidates.append(prefix + clean)
		fname = dir.get_next()
	dir.list_dir_end()
	candidates.sort()
	return candidates[0] if candidates.size() > 0 else ""

func _get_spawn_marker_priority(node: Node) -> int:
	if not (node is Node3D):
		return 0
	var clean := str(node.name).to_lower().replace("_", "").replace("-", "").replace(" ", "")
	if clean == "carspawn" or clean == "playerspawn" or clean == "spawncar" or clean.begins_with("carspawn") or clean.begins_with("playerspawn"):
		return 5 if node is Marker3D else 4
	if clean == "spawnpoint" or clean == "spawn" or clean == "start":
		return 3 if node is Marker3D else 1
	if node is Marker3D and (clean == "marker3d" or clean.begins_with("marker3d")):
		return 2
	return 0

func _extract_marker_yaw(n3: Node3D) -> float:
	var fwd: Vector3 = n3.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() > 0.0001:
		fwd = fwd.normalized()
		return atan2(fwd.x, fwd.z)
	return n3.global_rotation.y

func find_spawn_marker_in_scene(root: Node) -> void:
	if root == null:
		return
	if root != custom_map_root:
		var prio: int = _get_spawn_marker_priority(root)
		if prio > _spawn_marker_priority:
			var n3 := root as Node3D
			custom_spawn_pos = n3.global_position
			custom_spawn_yaw = _extract_marker_yaw(n3)
			custom_spawn_marker_found = true
			custom_spawn_resolved = false
			_spawn_marker_priority = prio
	for child in root.get_children():
		if child == custom_map_root:
			continue
		find_spawn_marker_in_scene(child)

func _prepare_custom_map_tree(node: Node, has_collision_ancestor: bool) -> void:
	var low_name := str(node.name).to_lower()
	var prio: int = _get_spawn_marker_priority(node)
	if prio > _spawn_marker_priority:
		var n3 := node as Node3D
		custom_spawn_pos = n3.global_position
		custom_spawn_yaw = _extract_marker_yaw(n3)
		custom_spawn_marker_found = true
		_spawn_marker_priority = prio

	var next_has_col: bool = has_collision_ancestor
	if node is CollisionObject3D:
		var co := node as CollisionObject3D
		co.collision_layer |= 1
		co.collision_mask |= 1
		next_has_col = true

	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh and mi.mesh.get_surface_count() > 0:
			_expand_bounds_for_mesh(mi)
			var is_non_solid_foliage := false
			if auto_fix_custom_materials:
				is_non_solid_foliage = _fix_mesh_materials(mi, low_name)
			if not next_has_col and not is_non_solid_foliage:
				var already_has_static := false
				for ch in mi.get_children():
					if ch is CollisionObject3D:
						var cco := ch as CollisionObject3D
						cco.collision_layer |= 1
						cco.collision_mask |= 1
						already_has_static = true
				if not already_has_static:
					mi.create_trimesh_collision()
					for ch in mi.get_children():
						if ch is CollisionObject3D:
							var nco := ch as CollisionObject3D
							nco.collision_layer = 1
							nco.collision_mask = 1

	for child in node.get_children():
		_prepare_custom_map_tree(child, next_has_col)

func _fix_mesh_materials(mi: MeshInstance3D, low_name: String) -> bool:
	var has_foliage_name: bool = (
		low_name.contains("grass") or low_name.contains("pasto")
		or low_name.contains("foliage") or low_name.contains("leaf")
		or low_name.contains("leaves") or low_name.contains("bush")
		or low_name.contains("canopy") or low_name.contains("crown")
		or low_name.contains("sprite") or low_name.contains("hedge")
		or low_name.contains("shrub")
	)
	var surf_count: int = mi.mesh.get_surface_count()
	var any_alpha_foliage := false
	for s in range(surf_count):
		var orig: Material = mi.get_active_material(s)
		if orig == null or not (orig is BaseMaterial3D):
			continue
		var bm := orig.duplicate() as BaseMaterial3D
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED

		var mname: String = str(orig.resource_name).to_lower()
		var is_glass: bool = mname.contains("glass") or mname.contains("window") or mname.contains("water")
		var is_foliage_mat: bool = has_foliage_name or mname.contains("tree") or mname.contains("leaf") or mname.contains("foliage") or mname.contains("grass") or mname.contains("bush") or mname.contains("hedge") or mname.contains("alpha")

		if bm.albedo_color.a < 0.05 and not is_glass:
			bm.albedo_color.a = 1.0

		if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and not is_glass:
			bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			bm.alpha_scissor_threshold = 0.35
			bm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
			if is_foliage_mat:
				any_alpha_foliage = true
		elif is_foliage_mat and bm.albedo_texture != null:
			bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			bm.alpha_scissor_threshold = 0.35
			bm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
			if has_foliage_name:
				any_alpha_foliage = true

		mi.set_surface_override_material(s, bm)
	return any_alpha_foliage

func _expand_bounds_for_mesh(mi: MeshInstance3D) -> void:
	var local_aabb: AABB = mi.mesh.get_aabb()
	var xf: Transform3D = mi.global_transform
	for i in range(8):
		var corner: Vector3 = xf * local_aabb.get_endpoint(i)
		if not _map_bounds_init:
			custom_map_bounds = AABB(corner, Vector3.ZERO)
			_map_bounds_init = true
		else:
			custom_map_bounds = custom_map_bounds.expand(corner)

func resolve_custom_map_spawn(space_state: PhysicsDirectSpaceState3D) -> void:
	if custom_spawn_resolved or not custom_map_active:
		return
	custom_spawn_resolved = true
	if space_state == null:
		return

	var top_y: float = custom_map_bounds.end.y + 35.0
	var bot_y: float = custom_map_bounds.position.y - 35.0

	if custom_spawn_marker_found:
		# First probe close to the marker height so bridges/roofs above don't hijack CarSpawn
		var q_near := PhysicsRayQueryParameters3D.create(
			Vector3(custom_spawn_pos.x, custom_spawn_pos.y + 0.9, custom_spawn_pos.z),
			Vector3(custom_spawn_pos.x, custom_spawn_pos.y - 6.0, custom_spawn_pos.z),
			1
		)
		var hit_near: Dictionary = space_state.intersect_ray(q_near)
		if not hit_near.is_empty() and float(hit_near["normal"].y) >= 0.45:
			custom_spawn_pos.y = float(hit_near["position"].y) + 0.08
			return

		var q_far := PhysicsRayQueryParameters3D.create(
			Vector3(custom_spawn_pos.x, custom_spawn_pos.y + 3.5, custom_spawn_pos.z),
			Vector3(custom_spawn_pos.x, bot_y, custom_spawn_pos.z),
			1
		)
		var hit_far: Dictionary = space_state.intersect_ray(q_far)
		if not hit_far.is_empty() and float(hit_far["normal"].y) >= 0.45:
			custom_spawn_pos.y = float(hit_far["position"].y) + 0.08
			print("[ApexShift] CarSpawn resuelto en suelo: ", custom_spawn_pos)
			return

		var q_top := PhysicsRayQueryParameters3D.create(
			Vector3(custom_spawn_pos.x, top_y, custom_spawn_pos.z),
			Vector3(custom_spawn_pos.x, bot_y, custom_spawn_pos.z),
			1
		)
		var hit_top: Dictionary = space_state.intersect_ray(q_top)
		if not hit_top.is_empty() and float(hit_top["normal"].y) >= 0.45:
			custom_spawn_pos.y = float(hit_top["position"].y) + 0.08
		print("[ApexShift] CarSpawn activo en: ", custom_spawn_pos, " yaw=", custom_spawn_yaw)
		return

	var center: Vector3 = custom_map_bounds.get_center()
	var half_x: float = maxf(6.0, custom_map_bounds.size.x * 0.30)
	var half_z: float = maxf(6.0, custom_map_bounds.size.z * 0.30)

	var candidates: Array[Vector2] = []
	if custom_map_bounds.has_point(Vector3(0.0, center.y, 0.0)):
		candidates.append(Vector2(0.0, 0.0))
	for gx in range(-2, 3):
		for gz in range(-2, 3):
			candidates.append(Vector2(center.x + float(gx) * half_x * 0.5, center.z + float(gz) * half_z * 0.5))

	var best_pos: Vector3 = Vector3(center.x, custom_map_bounds.position.y + 1.0, center.z)
	var found_any: bool = false
	var best_score: float = 1e12

	for pt in candidates:
		var q := PhysicsRayQueryParameters3D.create(
			Vector3(pt.x, top_y, pt.y),
			Vector3(pt.x, bot_y, pt.y),
			1
		)
		var hit: Dictionary = space_state.intersect_ray(q)
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		if n.y < 0.78:
			continue
		var hp: Vector3 = hit["position"]
		var dist_center: float = Vector2(hp.x - center.x, hp.z - center.z).length()
		# Prefer lower street-level surfaces over tall building roofs, biased slightly near center
		var score: float = hp.y * 4.0 + dist_center * 0.08
		if not found_any or score < best_score:
			found_any = true
			best_score = score
			best_pos = hp + Vector3(0.0, 0.08, 0.0)

	if found_any:
		custom_spawn_pos = best_pos
	print("[ApexShift] No se encontró CarSpawn en el mapa; usando spawn automático en: ", custom_spawn_pos)

func is_inside_custom_bounds(x: float, y: float, z: float) -> bool:
	if not custom_map_active:
		return true
	var margin: float = 40.0
	return (
		x >= custom_map_bounds.position.x - margin and x <= custom_map_bounds.end.x + margin
		and z >= custom_map_bounds.position.z - margin and z <= custom_map_bounds.end.z + margin
		and y >= custom_map_bounds.position.y - 30.0
	)

func _make_mat(color: Color, roughness: float = 0.8, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m

func _add_interact_area(parent: Node3D, size: Vector3, local_pos: Vector3, kind: String, extra: Dictionary = {}) -> Area3D:
	var area := Area3D.new()
	area.collision_layer = 2
	area.collision_mask = 0
	area.position = local_pos
	area.set_meta("interact_kind", kind)
	for k in extra.keys():
		area.set_meta(k, extra[k])
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	area.add_child(cs)
	parent.add_child(area)
	return area

func _make_sign(text: String, bg: Color, fg: Color, width: float, height: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := BoxMesh.new()
	quad.size = Vector3(width, height, 0.14)
	mi.mesh = quad
	mi.material_override = _make_mat(bg, 0.5, 0.2)

	var lbl := Label3D.new()
	lbl.text = text
	lbl.modulate = fg
	lbl.font_size = 42
	lbl.pixel_size = 0.008
	lbl.position = Vector3(0.0, 0.0, 0.09)
	mi.add_child(lbl)

	var lbl_back := Label3D.new()
	lbl_back.text = text
	lbl_back.modulate = fg
	lbl_back.font_size = 42
	lbl_back.pixel_size = 0.008
	lbl_back.rotation.y = PI
	lbl_back.position = Vector3(0.0, 0.0, -0.09)
	mi.add_child(lbl_back)
	return mi

func _build_terrain_and_water() -> void:
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1400.0, 1400.0)
	ground.mesh = pm
	ground.material_override = _make_mat(Color("#2f3b2c"), 0.94, 0.02)
	add_child(ground)

	var ground_sb := StaticBody3D.new()
	ground_sb.collision_layer = 1
	ground_sb.collision_mask = 1
	var ground_cs := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(1400.0, 1.0, 1400.0)
	ground_cs.shape = ground_box
	ground_cs.position = Vector3(0.0, -0.5, 0.0)
	ground_sb.add_child(ground_cs)
	add_child(ground_sb)

	var water := MeshInstance3D.new()
	var wm := PlaneMesh.new()
	wm.size = Vector2(360.0, 280.0)
	water.mesh = wm
	water.position = Vector3(-280.0, 0.04, -220.0)
	water.material_override = _make_mat(Color("#0f293a"), 0.16, 0.55)
	add_child(water)

	# Distant perimeter hills
	var hill_mesh := CylinderMesh.new()
	hill_mesh.top_radius = 4.0
	hill_mesh.bottom_radius = 75.0
	hill_mesh.height = 42.0
	hill_mesh.radial_segments = 7
	var hill_mat := _make_mat(Color("#273228"), 0.95)
	for i in range(26):
		var angle: float = (float(i) / 26.0) * TAU
		var rad: float = 390.0 + float(i % 3) * 45.0
		var hm := MeshInstance3D.new()
		hm.mesh = hill_mesh
		hm.material_override = hill_mat
		hm.position = Vector3(cos(angle) * rad + 40.0, 14.0, sin(angle) * rad - 10.0)
		hm.scale = Vector3(1.0 + float(i % 4) * 0.35, 0.8 + float(i % 3) * 0.45, 1.0 + float((i + 1) % 3) * 0.3)
		hm.rotation.y = angle
		add_child(hm)

func _add_road_segment(x1: float, z1: float, x2: float, z2: float, width: float, y_off: float = 0.03) -> void:
	var dx: float = x2 - x1
	var dz: float = z2 - z1
	var length: float = Vector2(dx, dz).length() + width * 0.5
	var angle: float = atan2(dx, dz)

	var road := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(width, length)
	road.mesh = pm
	road.material_override = asphalt_mat
	road.position = Vector3((x1 + x2) * 0.5, y_off, (z1 + z2) * 0.5)
	road.rotation.y = angle
	add_child(road)

	var stripe_mat := _make_mat(Color("#d4d4d8"), 0.7)
	var stripe_count: int = max(2, int(floorf(length / 9.0)))
	var sm_mesh := PlaneMesh.new()
	sm_mesh.size = Vector2(0.28, 3.4)
	for i in range(stripe_count):
		var t: float = (float(i) + 0.5) / float(stripe_count) - 0.5
		var sx: float = (x1 + x2) * 0.5 + sin(angle) * (t * length)
		var sz: float = (z1 + z2) * 0.5 + cos(angle) * (t * length)
		var stripe := MeshInstance3D.new()
		stripe.mesh = sm_mesh
		stripe.material_override = stripe_mat
		stripe.position = Vector3(sx, y_off + 0.015, sz)
		stripe.rotation.y = angle
		add_child(stripe)

func _build_roads_and_highway() -> void:
	asphalt_mat = _make_mat(Color("#27272a"), 0.86, 0.08)

	# City Grid
	_add_road_segment(-150.0, -120.0, 120.0, -120.0, 13.0)
	_add_road_segment(-150.0, -24.0, 120.0, -24.0, 13.0)
	_add_road_segment(-150.0, 32.0, 145.0, 32.0, 13.0)
	_add_road_segment(-150.0, 88.0, 120.0, 88.0, 13.0)

	_add_road_segment(-135.0, -155.0, -135.0, 115.0, 13.0)
	_add_road_segment(-55.0, -155.0, -55.0, 115.0, 13.0)
	_add_road_segment(35.0, -155.0, 35.0, 115.0, 13.0)
	_add_road_segment(115.0, -155.0, 115.0, 115.0, 13.0)

	# Perimeter Highway Loop
	_add_road_segment(-178.0, -155.0, 280.0, -155.0, 18.0, 0.035)
	_add_road_segment(280.0, -155.0, 280.0, 135.0, 18.0, 0.035)
	_add_road_segment(280.0, 135.0, -178.0, 135.0, 18.0, 0.035)
	_add_road_segment(-178.0, 135.0, -178.0, -155.0, 18.0, 0.035)

	# Connectors
	_add_road_segment(-55.0, -155.0, -55.0, -120.0, 13.0, 0.032)
	_add_road_segment(-178.0, 32.0, -135.0, 32.0, 13.0, 0.032)
	_add_road_segment(115.0, 88.0, 115.0, 135.0, 13.0, 0.032)
	_add_road_segment(-178.0, -120.0, -135.0, -120.0, 13.0, 0.032)

	highway_curve = Curve3D.new()
	var pts: Array = [
		Vector3(-178.0, 0.0, -155.0),
		Vector3(40.0, 0.0, -155.0),
		Vector3(280.0, 0.0, -155.0),
		Vector3(280.0, 0.0, -10.0),
		Vector3(280.0, 0.0, 135.0),
		Vector3(40.0, 0.0, 135.0),
		Vector3(-178.0, 0.0, 135.0),
		Vector3(-178.0, 0.0, -10.0),
		Vector3(-178.0, 0.0, -155.0)
	]
	for p in pts:
		highway_curve.add_point(p)

	# Highway On-Ramp Gates
	var steel_mat := _make_mat(Color("#27272a"), 0.4, 0.6)
	for g in GameData.HIGHWAY_GATES:
		var arch := Node3D.new()
		arch.position = Vector3(float(g["x"]), 0.0, float(g["z"]))
		var p_mesh := BoxMesh.new()
		p_mesh.size = Vector3(0.45, 5.2, 0.45)
		var p1 := MeshInstance3D.new()
		p1.mesh = p_mesh
		p1.material_override = steel_mat
		p1.position = Vector3(-7.0, 2.6, 0.0)
		var p2 := MeshInstance3D.new()
		p2.mesh = p_mesh
		p2.material_override = steel_mat
		p2.position = Vector3(7.0, 2.6, 0.0)
		var sign_m := _make_sign("AUTOPISTA · VIAJE RÁPIDO", Color("#0f172a"), Color("#06b6d4"), 10.5, 1.15)
		sign_m.position = Vector3(0.0, 5.1, 0.0)
		arch.add_child(p1)
		arch.add_child(p2)
		arch.add_child(sign_m)
		if str(g["id"]) == "shops" or str(g["id"]) == "port":
			arch.rotation.y = PI * 0.5
		add_child(arch)

func _build_circuit() -> void:
	var c_pts: Array = [
		Vector2(152.0, 12.0),
		Vector2(152.0, 58.0),
		Vector2(185.0, 96.0),
		Vector2(245.0, 88.0),
		Vector2(252.0, 18.0),
		Vector2(222.0, -48.0),
		Vector2(170.0, -55.0),
		Vector2(152.0, -18.0)
	]
	for i in range(c_pts.size()):
		var a: Vector2 = c_pts[i]
		var b: Vector2 = c_pts[(i + 1) % c_pts.size()]
		_add_road_segment(a.x, a.y, b.x, b.y, 16.0, 0.04)

	_add_road_segment(115.0, 12.0, 152.0, 12.0, 13.0, 0.035)

	var gantry := Node3D.new()
	gantry.position = Vector3(152.0, 0.0, 12.0)
	var steel_mat := _make_mat(Color("#3f3f46"), 0.4, 0.7)
	var pole_m := BoxMesh.new()
	pole_m.size = Vector3(0.6, 6.2, 0.6)
	var p_l := MeshInstance3D.new()
	p_l.mesh = pole_m
	p_l.material_override = steel_mat
	p_l.position = Vector3(-9.0, 3.1, 0.0)
	var p_r := MeshInstance3D.new()
	p_r.mesh = pole_m
	p_r.material_override = steel_mat
	p_r.position = Vector3(9.0, 3.1, 0.0)
	var sign_m := _make_sign("APEX CIRCUIT · OFICIAL", Color("#111827"), Color("#f59e0b"), 18.5, 1.4)
	sign_m.position = Vector3(0.0, 6.2, 0.0)
	gantry.add_child(p_l)
	gantry.add_child(p_r)
	gantry.add_child(sign_m)
	add_child(gantry)

	var curb_mat := _make_mat(Color("#dc2626"), 0.8)
	var curb_m := BoxMesh.new()
	curb_m.size = Vector3(4.5, 0.14, 1.2)
	for pt in c_pts:
		var cm := MeshInstance3D.new()
		cm.mesh = curb_m
		cm.material_override = curb_mat
		cm.position = Vector3(pt.x, 0.08, pt.y)
		add_child(cm)

func _build_garage() -> void:
	var gx: float = float(GameData.WORLD_LOCATIONS["garage"]["x"])
	var gz: float = float(GameData.WORLD_LOCATIONS["garage"]["z"])
	var garage := Node3D.new()
	garage.position = Vector3(gx, 0.0, gz)
	add_child(garage)

	var conc_mat := _make_mat(Color("#52525b"), 0.85)
	var brick_mat := _make_mat(Color("#6b4438"), 0.88)
	var steel_mat := _make_mat(Color("#27272a"), 0.4, 0.6)

	var pad := MeshInstance3D.new()
	var pad_m := BoxMesh.new()
	pad_m.size = Vector3(15.0, 0.08, 15.0)
	pad.mesh = pad_m
	pad.material_override = conc_mat
	pad.position = Vector3(0.0, 0.04, 0.0)
	garage.add_child(pad)

	var apron := MeshInstance3D.new()
	var ap_m := BoxMesh.new()
	ap_m.size = Vector3(11.0, 0.06, 12.0)
	apron.mesh = ap_m
	apron.material_override = conc_mat
	apron.position = Vector3(0.0, 0.03, 12.0)
	garage.add_child(apron)

	var bw := MeshInstance3D.new()
	var bw_m := BoxMesh.new()
	bw_m.size = Vector3(15.0, 4.8, 0.45)
	bw.mesh = bw_m
	bw.material_override = brick_mat
	bw.position = Vector3(0.0, 2.4, -7.25)
	garage.add_child(bw)

	var lw := MeshInstance3D.new()
	var sw_m := BoxMesh.new()
	sw_m.size = Vector3(0.45, 4.8, 15.0)
	lw.mesh = sw_m
	lw.material_override = brick_mat
	lw.position = Vector3(-7.25, 2.4, 0.0)
	garage.add_child(lw)

	var rw := MeshInstance3D.new()
	rw.mesh = sw_m
	rw.material_override = brick_mat
	rw.position = Vector3(7.25, 2.4, 0.0)
	garage.add_child(rw)

	var rf := MeshInstance3D.new()
	var rf_m := BoxMesh.new()
	rf_m.size = Vector3(15.6, 0.35, 15.6)
	rf.mesh = rf_m
	rf.material_override = steel_mat
	rf.position = Vector3(0.0, 4.95, 0.0)
	garage.add_child(rf)

	var sign_m := _make_sign("MI TALLER · GARAGE 04", Color("#18181b"), Color("#f59e0b"), 6.4, 1.1)
	sign_m.position = Vector3(0.0, 4.3, 7.6)
	garage.add_child(sign_m)

	colliders.append({"minX": gx - 7.6, "maxX": gx + 7.6, "minZ": gz - 7.6, "maxZ": gz - 6.9})
	colliders.append({"minX": gx - 7.6, "maxX": gx - 6.9, "minZ": gz - 7.6, "maxZ": gz + 7.5})
	colliders.append({"minX": gx + 6.9, "maxX": gx + 7.6, "minZ": gz - 7.6, "maxZ": gz + 7.5})

	garage_work_light = OmniLight3D.new()
	garage_work_light.light_color = Color("#fff1d6")
	garage_work_light.omni_range = 22.0
	garage_work_light.light_energy = 2.4
	garage_work_light.position = Vector3(gx, 4.3, gz)
	add_child(garage_work_light)

	# Workbench
	var bench := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(6.2, 0.92, 1.1)
	bench.mesh = bm
	bench.material_override = _make_mat(Color("#3f3f46"), 0.6, 0.4)
	bench.position = Vector3(-2.5, 0.46, -6.2)
	garage.add_child(bench)

	# Toolboxes
	_make_toolbox(garage, "ratchet", "Caja de Llaves (Carraca)", Color("#dc2626"), Vector3(0.65, 0.34, 0.38), Vector3(-4.5, 1.1, -6.2))
	_make_toolbox(garage, "impact", "Maletín Llave de Impacto", Color("#0284c7"), Vector3(0.52, 0.24, 0.38), Vector3(-3.4, 1.04, -6.2))
	_make_toolbox(garage, "jack", "Gato Hidráulico de Piso", Color("#b91c1c"), Vector3(0.55, 0.22, 1.1), Vector3(4.6, 0.14, -1.8))
	_make_toolbox(garage, "caliper", "Estación de Calibración", Color("#eab308"), Vector3(0.7, 0.42, 0.44), Vector3(-1.8, 1.13, -6.2))
	_make_toolbox(garage, "paint", "Pistola de Pintura", Color("#10b981"), Vector3(0.42, 0.26, 0.32), Vector3(-0.4, 1.05, -6.2))

	# Chalkboard
	var board := _make_sign("PIZARRA · ESTADO Y RÉCORDS", Color("#1e293b"), Color("#e2e8f0"), 2.4, 1.4)
	board.position = Vector3(5.4, 2.2, -6.9)
	garage.add_child(board)
	_add_interact_area(garage, Vector3(2.4, 1.4, 0.4), Vector3(5.4, 2.2, -6.9), "workshop_board")

	# Storage Shelf (8 physical slots)
	var shelf_frame := MeshInstance3D.new()
	var sfm := BoxMesh.new()
	sfm.size = Vector3(1.1, 2.2, 5.4)
	shelf_frame.mesh = sfm
	shelf_frame.material_override = _make_mat(Color("#27272a"), 0.6, 0.5)
	shelf_frame.position = Vector3(6.1, 1.1, -3.6)
	garage.add_child(shelf_frame)

	for i in range(8):
		var row: int = i / 4
		var col: int = i % 4
		var slot_m := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.5, 0.36, 0.72)
		slot_m.mesh = sm
		slot_m.material_override = _make_mat(Color("#27272a"), 0.6)
		var pos := Vector3(5.65, 0.75 + float(row) * 0.9, -5.4 + float(col) * 1.15)
		slot_m.position = pos
		garage.add_child(slot_m)
		shelf_slots.append(slot_m)
		_add_interact_area(garage, Vector3(0.65, 0.48, 0.85), pos, "shelf_slot", {"shelf_index": i})

func _make_toolbox(parent: Node3D, tool_id: String, label: String, color: Color, sz: Vector3, pos: Vector3) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	m.mesh = bm
	m.material_override = _make_mat(color, 0.35, 0.5)
	m.position = pos
	parent.add_child(m)
	_add_interact_area(parent, sz + Vector3(0.15, 0.25, 0.15), pos, "tool_box", {"tool_id": tool_id, "tool_label": label})

func _build_shops() -> void:
	_build_walk_in_shop(
		"TUNER HOUSE · MOTOR & TURBO",
		float(GameData.WORLD_LOCATIONS["tunerShop"]["x"]),
		float(GameData.WORLD_LOCATIONS["tunerShop"]["z"]),
		Color("#06b6d4"),
		["engine_intake_street", "engine_forged_sport", "turbo_street", "exhaust_titanium", "nitro_wet_kit"]
	)
	_build_walk_in_shop(
		"GRIP & CHASSIS · CUBIERTAS",
		float(GameData.WORLD_LOCATIONS["chassisShop"]["x"]),
		float(GameData.WORLD_LOCATIONS["chassisShop"]["z"]),
		Color("#f59e0b"),
		["tire_rain_sport", "tire_semislick", "tire_stock", "susp_coilovers", "brakes_brembo", "aero_gt_wing"]
	)
	_build_walk_in_shop(
		"GALPÓN CLANDESTINO · PUERTO",
		float(GameData.WORLD_LOCATIONS["portDistrict"]["x"]),
		float(GameData.WORLD_LOCATIONS["portDistrict"]["z"]),
		Color("#ef4444"),
		["turbo_twinscroll", "nitro_wet_kit"]
	)

func _build_walk_in_shop(title: String, cx: float, cz: float, accent: Color, part_ids: Array) -> void:
	var sg := Node3D.new()
	sg.position = Vector3(cx, 0.0, cz)
	add_child(sg)

	var conc_mat := _make_mat(Color("#52525b"), 0.85)
	var brick_mat := _make_mat(Color("#6b4438"), 0.88)
	var steel_mat := _make_mat(Color("#27272a"), 0.4, 0.6)

	var fl := MeshInstance3D.new()
	var fl_m := BoxMesh.new()
	fl_m.size = Vector3(14.0, 0.08, 12.0)
	fl.mesh = fl_m
	fl.material_override = conc_mat
	fl.position = Vector3(0.0, 0.04, 0.0)
	sg.add_child(fl)

	var bw := MeshInstance3D.new()
	var bw_m := BoxMesh.new()
	bw_m.size = Vector3(14.0, 4.4, 0.4)
	bw.mesh = bw_m
	bw.material_override = brick_mat
	bw.position = Vector3(0.0, 2.2, -5.8)
	sg.add_child(bw)

	var sw_m := BoxMesh.new()
	sw_m.size = Vector3(0.4, 4.4, 12.0)
	var lw := MeshInstance3D.new()
	lw.mesh = sw_m
	lw.material_override = brick_mat
	lw.position = Vector3(-6.8, 2.2, 0.0)
	sg.add_child(lw)

	var rw := MeshInstance3D.new()
	rw.mesh = sw_m
	rw.material_override = brick_mat
	rw.position = Vector3(6.8, 2.2, 0.0)
	sg.add_child(rw)

	var rf := MeshInstance3D.new()
	var rf_m := BoxMesh.new()
	rf_m.size = Vector3(14.5, 0.35, 12.5)
	rf.mesh = rf_m
	rf.material_override = steel_mat
	rf.position = Vector3(0.0, 4.55, 0.0)
	sg.add_child(rf)

	var sign_m := _make_sign(title, Color("#0f172a"), accent, 8.5, 1.3)
	sign_m.position = Vector3(0.0, 3.8, 6.1)
	sg.add_child(sign_m)

	var shop_light := OmniLight3D.new()
	shop_light.omni_range = 18.0
	shop_light.light_energy = 1.6
	shop_light.position = Vector3(0.0, 3.8, 0.0)
	sg.add_child(shop_light)

	colliders.append({"minX": cx - 7.1, "maxX": cx + 7.1, "minZ": cz - 6.1, "maxZ": cz - 5.4})
	colliders.append({"minX": cx - 7.1, "maxX": cx - 6.4, "minZ": cz - 6.1, "maxZ": cz + 6.0})
	colliders.append({"minX": cx + 6.4, "maxX": cx + 7.1, "minZ": cz - 6.1, "maxZ": cz + 6.0})

	var ped_mat := _make_mat(Color("#1e293b"), 0.6)
	var ped_m := BoxMesh.new()
	ped_m.size = Vector3(1.1, 0.85, 1.1)
	for idx in range(part_ids.size()):
		var pid: String = str(part_ids[idx])
		if not GameData.PARTS_CATALOG.has(pid):
			continue
		var spec: Dictionary = GameData.PARTS_CATALOG[pid]
		var px: float = -4.6 + float(idx % 5) * 2.3
		var pz: float = -2.4 if idx < 5 else 1.2

		var ped := MeshInstance3D.new()
		ped.mesh = ped_m
		ped.material_override = ped_mat
		ped.position = Vector3(px, 0.425, pz)
		sg.add_child(ped)

		var part_mi := MeshInstance3D.new()
		if str(spec["category"]) == "tires":
			var cm := CylinderMesh.new()
			cm.top_radius = 0.32
			cm.bottom_radius = 0.32
			cm.height = 0.24
			part_mi.mesh = cm
		elif str(spec["category"]) == "turbo":
			var tm := TorusMesh.new()
			tm.inner_radius = 0.15
			tm.outer_radius = 0.28
			part_mi.mesh = tm
		else:
			var bm := BoxMesh.new()
			bm.size = Vector3(0.62, 0.36, 0.48)
			part_mi.mesh = bm
		part_mi.material_override = _make_mat(GameData.color_from_rgb_int(int(spec["colorHex"])), 0.28, 0.65)
		part_mi.position = Vector3(px, 1.15, pz)
		sg.add_child(part_mi)
		_add_interact_area(sg, Vector3(0.9, 0.9, 0.9), Vector3(px, 1.15, pz), "shop_part", {"part_id": pid})

func _make_npc(shirt: Color, pos: Vector3, rot_y: float, kind: String) -> void:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = rot_y

	var legs := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.42, 0.85, 0.28)
	legs.mesh = lm
	legs.material_override = _make_mat(Color("#1e293b"), 0.85)
	legs.position = Vector3(0.0, 0.425, 0.0)
	g.add_child(legs)

	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.5, 0.68, 0.3)
	torso.mesh = tm
	torso.material_override = _make_mat(shirt, 0.75)
	torso.position = Vector3(0.0, 1.18, 0.0)
	g.add_child(torso)

	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.28, 0.3, 0.28)
	head.mesh = hm
	head.material_override = _make_mat(Color("#d6a682"), 0.7)
	head.position = Vector3(0.0, 1.68, 0.0)
	g.add_child(head)

	_add_interact_area(g, Vector3(1.2, 2.0, 1.2), Vector3(0.0, 1.0, 0.0), kind)
	add_child(g)

func _build_starter_area() -> void:
	var nico_x: float = float(GameData.WORLD_LOCATIONS["debtContact"]["x"])
	var nico_z: float = float(GameData.WORLD_LOCATIONS["debtContact"]["z"])
	_make_npc(Color("#eab308"), Vector3(nico_x, 0.0, nico_z), -PI * 0.65, "npc_nico")

	var awning := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(4.0, 0.15, 3.0)
	awning.mesh = am
	awning.material_override = _make_mat(Color("#991b1b"), 0.7)
	awning.position = Vector3(nico_x, 2.8, nico_z)
	add_child(awning)

	var lot_x: float = float(GameData.WORLD_LOCATIONS["usedCarLot"]["x"])
	var lot_z: float = float(GameData.WORLD_LOCATIONS["usedCarLot"]["z"])
	var pad := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(16.0, 0.06, 14.0)
	pad.mesh = pm
	pad.material_override = _make_mat(Color("#52525b"), 0.85)
	pad.position = Vector3(lot_x, 0.03, lot_z - 4.0)
	add_child(pad)

	var sign_m := _make_sign("AUTOS USADOS · CONTADO", Color("#18181b"), Color("#eab308"), 6.5, 1.1)
	sign_m.position = Vector3(lot_x, 3.2, lot_z + 2.5)
	add_child(sign_m)

	_make_npc(Color("#3b82f6"), Vector3(lot_x + 3.2, 0.0, lot_z - 2.0), PI * 0.8, "npc_dealer")

func _build_city_and_props() -> void:
	var wall_a := _make_mat(Color("#334155"), 0.85)
	var wall_b := _make_mat(Color("#3f3f46"), 0.88)
	window_glow_mat = _make_mat(Color("#0f172a"), 0.2)
	window_glow_mat.emission_enabled = true
	window_glow_mat.emission = Color("#fde68a")
	window_glow_mat.emission_energy_multiplier = 0.0

	var buildings: Array = [
		[-12.0, 62.0, 16.0, 14.0, 14.0],
		[-82.0, 62.0, 18.0, 18.0, 14.0],
		[0.0, 108.0, 24.0, 22.0, 14.0],
		[-85.0, 108.0, 20.0, 16.0, 14.0],
		[65.0, 62.0, 16.0, 12.0, 14.0],
		[65.0, 108.0, 18.0, 24.0, 14.0],
		[15.0, -62.0, 20.0, 15.0, 16.0],
		[-95.0, -65.0, 16.0, 11.0, 14.0],
		[-15.0, -88.0, 22.0, 19.0, 14.0],
		[15.0, 12.0, 14.0, 10.0, 12.0],
		[82.0, 12.0, 18.0, 14.0, 14.0],
		[-95.0, 8.0, 18.0, 12.0, 14.0]
	]
	for i in range(buildings.size()):
		var b: Array = buildings[i]
		var x: float = b[0]
		var z: float = b[1]
		var w: float = b[2]
		var h: float = b[3]
		var d: float = b[4]

		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w, h, d)
		mi.mesh = bm
		mi.material_override = wall_a if (i % 2 == 0) else wall_b
		mi.position = Vector3(x, h * 0.5, z)
		add_child(mi)

		if h >= 7.0:
			var bands: int = int(floorf((h - 3.0) / 3.2))
			var band_m := BoxMesh.new()
			band_m.size = Vector3(w + 0.08, 0.9, d + 0.08)
			for j in range(bands):
				var band := MeshInstance3D.new()
				band.mesh = band_m
				band.material_override = window_glow_mat
				band.position = Vector3(x, 3.2 + float(j) * 3.2, z)
				add_child(band)

		colliders.append({
			"minX": x - w * 0.5 - 0.3,
			"maxX": x + w * 0.5 + 0.3,
			"minZ": z - d * 0.5 - 0.3,
			"maxZ": z + d * 0.5 + 0.3
		})

	# Streetlights
	street_lamp_mat = _make_mat(Color("#e2e8f0"), 0.2)
	street_lamp_mat.emission_enabled = true
	street_lamp_mat.emission = Color("#fef08a")
	street_lamp_mat.emission_energy_multiplier = 0.0
	var post_mat := _make_mat(Color("#27272a"), 0.3, 0.7)
	var pole_m := CylinderMesh.new()
	pole_m.top_radius = 0.12
	pole_m.bottom_radius = 0.16
	pole_m.height = 6.2
	var bulb_m := BoxMesh.new()
	bulb_m.size = Vector3(0.55, 0.14, 0.28)
	var lamp_coords: Array = [
		[-55.0, -16.0], [-15.0, -16.0], [25.0, -16.0], [75.0, -16.0],
		[-95.0, 24.0], [-35.0, 24.0], [35.0, 24.0], [85.0, 24.0],
		[-55.0, 80.0], [0.0, 80.0], [60.0, 80.0],
		[-125.0, -112.0], [-55.0, -112.0], [35.0, -112.0],
		[142.0, 12.0], [195.0, 88.0], [244.0, 18.0], [185.0, -48.0]
	]
	for lc in lamp_coords:
		var pole := MeshInstance3D.new()
		pole.mesh = pole_m
		pole.material_override = post_mat
		pole.position = Vector3(lc[0], 3.1, lc[1])
		add_child(pole)
		var bulb := MeshInstance3D.new()
		bulb.mesh = bulb_m
		bulb.material_override = street_lamp_mat
		bulb.position = Vector3(lc[0], 5.98, lc[1])
		add_child(bulb)

	# Trees
	var trunk_m := CylinderMesh.new()
	trunk_m.top_radius = 0.24
	trunk_m.bottom_radius = 0.35
	trunk_m.height = 2.4
	var crown_m := CylinderMesh.new()
	crown_m.top_radius = 0.1
	crown_m.bottom_radius = 1.8
	crown_m.height = 4.4
	var trunk_mat := _make_mat(Color("#4b382a"), 0.9)
	var crown_mat := _make_mat(Color("#2d4a2b"), 0.9)
	for i in range(44):
		var angle: float = (float(i) / 44.0) * TAU
		var rad: float = 205.0 + float(i % 5) * 28.0
		var tx: float = cos(angle) * rad + 35.0
		var tz: float = sin(angle) * rad - 10.0
		var sc: float = 0.85 + float(i % 4) * 0.15
		var t_mi := MeshInstance3D.new()
		t_mi.mesh = trunk_m
		t_mi.material_override = trunk_mat
		t_mi.position = Vector3(tx, 1.2 * sc, tz)
		t_mi.scale = Vector3.ONE * sc
		add_child(t_mi)
		var c_mi := MeshInstance3D.new()
		c_mi.mesh = crown_m
		c_mi.material_override = crown_mat
		c_mi.position = Vector3(tx, 3.8 * sc, tz)
		c_mi.scale = Vector3.ONE * sc
		add_child(c_mi)

func _build_traffic_and_rivals() -> void:
	var hw_loop: Array = [
		Vector2(-178.0, -155.0), Vector2(280.0, -155.0), Vector2(280.0, 135.0), Vector2(-178.0, 135.0)
	]
	var city_loop: Array = [
		Vector2(-55.0, -24.0), Vector2(115.0, -24.0), Vector2(115.0, 88.0), Vector2(-55.0, 88.0)
	]
	var t_colors: Array = [Color("#94a3b8"), Color("#475569"), Color("#334155"), Color("#7f1d1d"), Color("#1e3a8a"), Color("#d97706")]
	var body_m := BoxMesh.new()
	body_m.size = Vector3(1.85, 0.95, 4.2)
	var cab_m := BoxMesh.new()
	cab_m.size = Vector3(1.55, 0.55, 2.0)
	var cab_mat := _make_mat(Color("#0f172a"), 0.2)

	for i in range(8):
		var is_hw: bool = i < 5
		var path: Array = hw_loop if is_hw else city_loop
		var root := Node3D.new()
		var bm := MeshInstance3D.new()
		bm.mesh = body_m
		bm.material_override = _make_mat(t_colors[i % t_colors.size()], 0.4, 0.5)
		bm.position = Vector3(0.0, 0.65, 0.0)
		var cm := MeshInstance3D.new()
		cm.mesh = cab_m
		cm.material_override = cab_mat
		cm.position = Vector3(0.0, 1.32, 0.0)
		root.add_child(bm)
		root.add_child(cm)
		add_child(root)
		traffic_cars.append({
			"node": root,
			"path": path,
			"seg": i % path.size(),
			"t": fmod(float(i) * 0.23, 1.0),
			"speed": 24.0 + float(i % 3) * 4.0 if is_hw else 13.0 + float(i % 2) * 3.0
		})

	# 2 Rival Cars
	var r_colors: Array = [Color("#ef4444"), Color("#06b6d4")]
	var w_m := CylinderMesh.new()
	w_m.top_radius = 0.34
	w_m.bottom_radius = 0.34
	w_m.height = 0.24
	var w_mat := _make_mat(Color("#18181b"), 0.85)
	for i in range(2):
		var rr := Node3D.new()
		var r_bm := MeshInstance3D.new()
		var r_box := BoxMesh.new()
		r_box.size = Vector3(1.9, 0.72, 4.3)
		r_bm.mesh = r_box
		r_bm.material_override = _make_mat(r_colors[i], 0.22, 0.65)
		r_bm.position = Vector3(0.0, 0.62, 0.0)
		var r_cm := MeshInstance3D.new()
		r_cm.mesh = cab_m
		r_cm.material_override = cab_mat
		r_cm.position = Vector3(0.0, 1.18, -0.2)
		rr.add_child(r_bm)
		rr.add_child(r_cm)
		var wheels: Array = []
		for wc in [Vector2(0.9, 1.35), Vector2(-0.9, 1.35), Vector2(0.9, -1.35), Vector2(-0.9, -1.35)]:
			var wm := MeshInstance3D.new()
			wm.mesh = w_m
			wm.material_override = w_mat
			wm.rotation.z = PI * 0.5
			wm.position = Vector3(wc.x, 0.34, wc.y)
			rr.add_child(wm)
			wheels.append(wm)
		rr.visible = false
		add_child(rr)
		rival_cars.append({"node": rr, "wheels": wheels})

func _make_beacon(color: Color) -> Node3D:
	var bg := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, 0.22)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.4
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.1
	cm.bottom_radius = 2.4
	cm.height = 16.0
	beam.mesh = cm
	beam.material_override = mat
	beam.position = Vector3(0.0, 8.0, 0.0)
	bg.add_child(beam)

	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 4.1
	rm.outer_radius = 4.8
	ring.mesh = rm
	ring.material_override = mat
	ring.position = Vector3(0.0, 0.12, 0.0)
	bg.add_child(ring)

	bg.visible = false
	return bg

func _build_beacons_and_rain() -> void:
	checkpoint_beacon = _make_beacon(Color("#f59e0b"))
	delivery_beacon = _make_beacon(Color("#06b6d4"))
	add_child(checkpoint_beacon)
	add_child(delivery_beacon)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = RAIN_COUNT
	var streak := BoxMesh.new()
	streak.size = Vector3(0.03, 0.85, 0.03)
	mm.mesh = streak

	_rain_mm = MultiMeshInstance3D.new()
	_rain_mm.multimesh = mm
	var r_mat := StandardMaterial3D.new()
	r_mat.albedo_color = Color(0.8, 0.88, 0.96, 0.55)
	r_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rain_mm.material_override = r_mat
	_rain_mm.visible = false
	add_child(_rain_mm)

	_rain_positions.resize(RAIN_COUNT)
	for i in range(RAIN_COUNT):
		_rain_positions[i] = Vector3((randf() - 0.5) * 50.0, randf() * 22.0, (randf() - 0.5) * 50.0)

func update_shelf_visuals(shelf_parts: Array) -> void:
	for i in range(shelf_slots.size()):
		var mi: MeshInstance3D = shelf_slots[i]
		var mat := mi.material_override as StandardMaterial3D
		if i < shelf_parts.size() and GameData.PARTS_CATALOG.has(str(shelf_parts[i])):
			var spec: Dictionary = GameData.PARTS_CATALOG[str(shelf_parts[i])]
			mat.albedo_color = GameData.color_from_rgb_int(int(spec["colorHex"]))
			mi.scale = Vector3.ONE
		else:
			mat.albedo_color = Color("#27272a")
			mi.scale = Vector3(0.8, 0.15, 0.8)

func update_traffic(dt: float) -> void:
	for tc in traffic_cars:
		var path: Array = tc["path"]
		var seg: int = int(tc["seg"])
		var a: Vector2 = path[seg]
		var b: Vector2 = path[(seg + 1) % path.size()]
		var seg_len: float = maxf(1.0, (b - a).length())
		var t: float = float(tc["t"]) + (float(tc["speed"]) * dt) / seg_len
		if t >= 1.0:
			t -= 1.0
			seg = (seg + 1) % path.size()
			tc["seg"] = seg
			a = path[seg]
			b = path[(seg + 1) % path.size()]
		tc["t"] = t
		var yaw: float = atan2(b.x - a.x, b.y - a.y)
		var right_x: float = cos(yaw) * 3.2
		var right_z: float = -sin(yaw) * 3.2
		var node: Node3D = tc["node"]
		node.position = Vector3(lerpf(a.x, b.x, t) + right_x, 0.0, lerpf(a.y, b.y, t) + right_z)
		node.rotation.y = yaw

func update_atmosphere(w: Dictionary, cam_pos: Vector3, dt: float) -> void:
	var elev: float = float(w["sunElevation"])
	var is_night: bool = bool(w["isNight"])
	var rain_int: float = float(w["rainIntensity"])
	var wetness: float = float(w["roadWetness"])
	var cond: String = str(w["condition"])

	var day_sky := Color("#7dd3fc")
	var dusk_sky := Color("#fb923c")
	var night_sky := Color("#090d16")
	var rain_sky := Color("#334155")
	var fog_sky := Color("#64748b")

	var active := day_sky
	if elev <= -0.15:
		active = night_sky
	elif elev <= 0.22:
		var t: float = (elev + 0.15) / 0.37
		active = night_sky.lerp(dusk_sky, sin(t * PI * 0.5))
		if elev > 0.05:
			active = active.lerp(day_sky, (elev - 0.05) / 0.17)

	if cond == "rain" or cond == "storm" or cond == "cloudy":
		active = active.lerp(rain_sky, 0.65 if cond == "storm" else 0.42)
	elif cond == "fog":
		active = active.lerp(fog_sky, 0.58)

	if sky_mat:
		sky_mat.sky_top_color = active.darkened(0.25)
		sky_mat.sky_horizon_color = active
		sky_mat.ground_horizon_color = active.darkened(0.4)
	if env_res:
		env_res.fog_light_color = active
		env_res.fog_density = 0.014 if cond == "fog" else (0.008 if cond == "storm" else 0.0036)
		env_res.ambient_light_color = Color("#1e293b") if is_night else active
		env_res.ambient_light_energy = 0.45 if is_night else 0.65

	if sun_light:
		var sun_up: float = maxf(0.0, elev)
		sun_light.look_at_from_position(Vector3(80.0, maxf(25.0, 110.0 * absf(elev) + 20.0), 65.0), Vector3.ZERO, Vector3.UP)
		if is_night:
			sun_light.light_color = Color("#93c5fd")
			sun_light.light_energy = 0.4
		else:
			sun_light.light_color = Color("#fdba74") if elev < 0.25 else Color("#fffbeb")
			sun_light.light_energy = maxf(0.35, 0.55 + sun_up * 1.25 - rain_int * 0.45)

	if asphalt_mat:
		asphalt_mat.roughness = 0.88 - wetness * 0.68
		asphalt_mat.metallic = 0.06 + wetness * 0.34

	var lamp_alpha: float = 1.8 if is_night else (0.9 if elev < 0.15 else 0.0)
	if street_lamp_mat:
		street_lamp_mat.emission_energy_multiplier = lamp_alpha
	if window_glow_mat:
		window_glow_mat.emission_energy_multiplier = 0.85 if is_night else 0.0
	if garage_work_light:
		garage_work_light.light_energy = 3.0 if is_night else 1.6

	_rain_mm.visible = rain_int > 0.05
	if _rain_mm.visible:
		var mm := _rain_mm.multimesh
		for i in range(RAIN_COUNT):
			var p: Vector3 = _rain_positions[i]
			p.y -= dt * (22.0 + rain_int * 14.0)
			if p.y < 0.0:
				p.y = 20.0 + randf() * 4.0
				p.x = cam_pos.x + (randf() - 0.5) * 50.0
				p.z = cam_pos.z + (randf() - 0.5) * 50.0
			_rain_positions[i] = p
			mm.set_instance_transform(i, Transform3D(Basis(), p))

func collides_point(x: float, z: float, radius: float) -> bool:
	for c in colliders:
		if x + radius > float(c["minX"]) and x - radius < float(c["maxX"]) and z + radius > float(c["minZ"]) and z - radius < float(c["maxZ"]):
			return true
	return false
