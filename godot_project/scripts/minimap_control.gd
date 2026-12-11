@tool
extends Control
class_name MinimapControl

func _draw() -> void:
	var center := size * 0.5
	var rad: float = minf(size.x, size.y) * 0.5 - 4.0
	draw_circle(center, rad, Color(0.03, 0.04, 0.06, 0.94))
	draw_arc(center, rad, 0.0, TAU, 48, Color(0.96, 0.62, 0.04, 0.35), 2.5, true)
	draw_arc(center, rad - 5.0, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.08), 1.0, true)

	if Engine.is_editor_hint():
		# Editor 2D preview
		draw_line(center + Vector2(-rad * 0.55, -20.0), center + Vector2(rad * 0.55, -20.0), Color(1, 1, 1, 0.14), 3.0)
		draw_line(center + Vector2(-12.0, -rad * 0.55), center + Vector2(-12.0, rad * 0.55), Color(1, 1, 1, 0.14), 3.0)
		draw_circle(center + Vector2(26.0, -24.0), 4.5, Color("#f59e0b"))
		draw_circle(center + Vector2(-34.0, 18.0), 4.5, Color("#22c55e"))
		var poly_ed := PackedVector2Array([
			center + Vector2(0.0, -9.0),
			center + Vector2(6.0, 6.0),
			center + Vector2(0.0, 2.5),
			center + Vector2(-6.0, 6.0)
		])
		draw_colored_polygon(poly_ed, Color("#ffffff"))
		return

	var is_driving: bool = GameState.mode in ["driving", "highway_cinematic"]
	var car: Dictionary = GameState.save.get("car", {})
	var px: float = float(car.get("x", 0.0)) if is_driving else float(GameState.save.get("playerX", 0.0))
	var pz: float = float(car.get("z", 0.0)) if is_driving else float(GameState.save.get("playerZ", 0.0))
	var yaw: float = float(car.get("yaw", 0.0)) if is_driving else float(GameState.save.get("playerYaw", 0.0))
	var scale_f: float = 0.34

	# City grid lines (procedural map only)
	if not GameState.custom_map_active:
		for rx in [-135.0, -55.0, 35.0, 115.0]:
			var sx: float = center.x + (rx - px) * scale_f
			draw_line(Vector2(sx, center.y + (-155.0 - pz) * scale_f), Vector2(sx, center.y + (135.0 - pz) * scale_f), Color(1, 1, 1, 0.1), 3.0)
		for rz in [-120.0, -24.0, 32.0, 88.0]:
			var sz: float = center.y + (rz - pz) * scale_f
			draw_line(Vector2(center.x + (-178.0 - px) * scale_f, sz), Vector2(center.x + (145.0 - px) * scale_f, sz), Color(1, 1, 1, 0.1), 3.0)

	var w: Dictionary = GameState.get_weather_now()
	var blips: Array = GameState.build_minimap_blips(bool(w["isNight"]))
	for b in blips:
		var dx: float = (float(b["x"]) - px) * scale_f
		var dz: float = (float(b["z"]) - pz) * scale_f
		var dist: float = Vector2(dx, dz).length()
		var bx: float = center.x + dx
		var by: float = center.y + dz
		if dist > rad - 8.0:
			var ang: float = atan2(dz, dx)
			bx = center.x + cos(ang) * (rad - 8.0)
			by = center.y + sin(ang) * (rad - 8.0)
		var kind: String = str(b["kind"])
		var col := Color("#a1a1aa")
		if kind == "garage": col = Color("#f59e0b")
		elif kind == "shop": col = Color("#06b6d4")
		elif kind == "circuit": col = Color("#22c55e")
		elif kind == "illegal": col = Color("#ef4444")
		elif kind == "debt": col = Color("#eab308")
		elif kind == "car": col = Color("#ffffff")
		elif kind == "gps": col = Color("#fbbf24")
		elif kind == "delivery": col = Color("#22d3ee")
		elif kind == "rival": col = Color("#f87171")
		draw_circle(Vector2(bx, by), 4.5, col)

	# Fixed player directional arrow
	var fx: float = sin(yaw) if is_driving else -sin(yaw)
	var fz: float = cos(yaw) if is_driving else -cos(yaw)
	var fwd2 := Vector2(fx, fz).normalized()
	var rgt2 := Vector2(-fwd2.y, fwd2.x)
	var poly := PackedVector2Array([
		center + fwd2 * 9.0,
		center - fwd2 * 6.0 + rgt2 * 6.0,
		center - fwd2 * 2.5,
		center - fwd2 * 6.0 - rgt2 * 6.0
	])
	draw_colored_polygon(poly, Color("#ffffff"))
