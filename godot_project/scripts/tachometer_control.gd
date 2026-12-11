@tool
extends Control
class_name TachometerControl

func _draw() -> void:
	var c := Vector2(size.x * 0.5, size.y * 0.5 + 4.0)
	var r: float = maxf(64.0, minf(size.x, size.y) * 0.5 - 24.0)
	var max_scale_rpm: float = 8500.0
	var start_a: float = deg_to_rad(135.0)
	var span_a: float = deg_to_rad(255.0)

	var is_editor: bool = Engine.is_editor_hint()
	var red_rpm: float = 6800.0 if is_editor else clampf(GameState.redline_rpm, 5200.0, 8200.0)
	var rpm_val: float = 4400.0 if is_editor else clampf(GameState.rpm, 0.0, max_scale_rpm)
	var nitro_on: bool = false if is_editor else GameState.nitro_active
	var shift_flash: float = 0.0 if is_editor else GameState.shift_flash
	var gear_val: int = 3 if is_editor else GameState.gear
	var speed_kmh: int = 124 if is_editor else GameState.speed_kmh
	var boost_bar: float = 0.85 if is_editor else GameState.turbo_boost_bar
	var drift_deg: float = 0.0 if is_editor else GameState.drift_angle_deg

	# Outer metallic bezel & dark dial face
	draw_circle(c, r + 15.0, Color(0.02, 0.03, 0.05, 0.94))
	draw_arc(c, r + 14.0, 0.0, TAU, 56, Color(0.96, 0.62, 0.04, 0.38), 2.0, true)
	draw_arc(c, r, start_a, start_a + span_a, 48, Color(1, 1, 1, 0.12), 8.0, true)

	# Redline arc
	var red_ratio: float = red_rpm / max_scale_rpm
	var red_start: float = start_a + span_a * red_ratio
	draw_arc(c, r, red_start, start_a + span_a, 18, Color("#dc2626"), 8.0, true)

	# Active RPM sweep arc
	var ratio: float = rpm_val / max_scale_rpm
	var active_end: float = start_a + span_a * ratio
	var in_redline: bool = rpm_val >= (red_rpm - 250.0)
	var arc_col := Color("#ef4444") if in_redline else (Color("#22d3ee") if nitro_on else Color("#f59e0b"))
	if ratio > 0.01:
		draw_arc(c, r, start_a, active_end, 36, arc_col, 8.0, true)

	# Numbered RPM ticks (0..8 x1000 RPM)
	var font := ThemeDB.fallback_font
	for step in range(17):
		var frac: float = (float(step) * 500.0) / max_scale_rpm
		if frac > 1.0:
			continue
		var ang: float = start_a + span_a * frac
		var is_major: bool = (step % 2 == 0)
		var is_red_tick: bool = (float(step) * 500.0) >= red_rpm
		var inner_r: float = r - (12.0 if is_major else 7.0)
		var outer_r: float = r + 3.0
		var tick_col := Color("#f87171") if is_red_tick else (Color.WHITE if is_major else Color(1, 1, 1, 0.45))
		draw_line(c + Vector2(cos(ang), sin(ang)) * inner_r, c + Vector2(cos(ang), sin(ang)) * outer_r, tick_col, 2.2 if is_major else 1.2, true)
		if is_major:
			var num_r: float = r - 23.0
			var num_pos := c + Vector2(cos(ang), sin(ang)) * num_r + Vector2(-5.0, 4.0)
			draw_string(font, num_pos, str(int(float(step) * 0.5)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tick_col)

	# Outer Nitro side bar on the right-bottom edge
	var nitro_cap: float = 100.0
	var nitro_charge: float = 75.0
	var dt_lbl: String = "AWD"
	if not is_editor:
		var car_d: Dictionary = GameState.save.get("car", {})
		var perf: Dictionary = GameState.get_perf_now()
		nitro_cap = float(perf.get("nitroCapacity", 0))
		nitro_charge = float(car_d.get("nitroCharge", 0.0))
		dt_lbl = str(perf.get("drivetrainLabel", "RWD"))
	if nitro_cap > 0.0:
		var n_frac: float = clampf(nitro_charge / nitro_cap, 0.0, 1.0)
		var n_start: float = deg_to_rad(52.0)
		var n_span: float = deg_to_rad(-65.0)
		draw_arc(c, r + 9.0, n_start, n_start + n_span, 18, Color(0.05, 0.25, 0.4, 0.6), 4.0, true)
		if n_frac > 0.01:
			draw_arc(c, r + 9.0, n_start, n_start + n_span * n_frac, 18, Color("#38bdf8"), 4.0, true)

	# Sweeping RPM Needle
	draw_line(c, c + Vector2(cos(active_end), sin(active_end)) * (r - 10.0), Color("#ffffff") if shift_flash > 0.4 else Color("#f59e0b"), 3.0, true)
	draw_circle(c, 6.0, Color("#f59e0b"))

	# Shift Light LED + "CAMBIO" flash at top
	var shift_led_pos := c + Vector2(0.0, -r + 36.0)
	var led_on: bool = in_redline or shift_flash > 0.25
	var led_col := Color("#22d3ee") if shift_flash > 0.25 else (Color("#ef4444") if in_redline else Color(1, 1, 1, 0.14))
	draw_circle(shift_led_pos, 4.5, led_col)
	if led_on:
		draw_string(font, c + Vector2(-36.0, -r + 52.0), "CAMBIO!" if shift_flash > 0.25 else "CORTE", HORIZONTAL_ALIGNMENT_CENTER, 72.0, 10, led_col)

	# Animated Gear Badge
	var gear_txt: String = "R" if gear_val == -1 else ("N" if gear_val == 0 else str(gear_val))
	var gear_box := Rect2(c + Vector2(22.0, 16.0), Vector2(30.0, 30.0))
	var g_bg := Color(0.13, 0.83, 0.93, 0.35) if shift_flash > 0.2 else Color(0.08, 0.1, 0.14, 0.9)
	var g_border := Color("#22d3ee") if shift_flash > 0.2 else Color("#f59e0b")
	draw_rect(gear_box, g_bg, true)
	draw_rect(gear_box, g_border, false, 1.5)
	draw_string(font, c + Vector2(22.0, 39.0), gear_txt, HORIZONTAL_ALIGNMENT_CENTER, 30.0, 20, Color.WHITE)

	# Digital Speed + Drivetrain + Boost / Drift
	draw_string(font, c + Vector2(-56.0, 28.0), str(speed_kmh), HORIZONTAL_ALIGNMENT_CENTER, 74.0, 28, Color.WHITE)
	draw_string(font, c + Vector2(-56.0, 44.0), "KM/H · %s" % dt_lbl, HORIZONTAL_ALIGNMENT_CENTER, 74.0, 10, Color("#94a3b8"))
	draw_string(font, c + Vector2(-38.0, -14.0), "x1000 RPM", HORIZONTAL_ALIGNMENT_CENTER, 76.0, 9, Color("#64748b"))

	if boost_bar > 0.08:
		draw_string(font, c + Vector2(-42.0, 62.0), "TURBO %.2f BAR" % boost_bar, HORIZONTAL_ALIGNMENT_CENTER, 84.0, 10, Color("#38bdf8"))

	var drift_abs: float = absf(drift_deg)
	if drift_abs > 6.0 and speed_kmh > 18:
		var drift_col := Color("#22d3ee") if drift_abs > 16.0 else Color("#f59e0b")
		draw_string(font, c + Vector2(-44.0, -r - 22.0), "DRIFT %d°" % int(roundf(drift_abs)), HORIZONTAL_ALIGNMENT_CENTER, 88.0, 13, drift_col)
