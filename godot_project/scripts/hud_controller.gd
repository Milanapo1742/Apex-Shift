extends CanvasLayer

class MinimapControl extends Control:
	func _draw() -> void:
		var center := size * 0.5
		var rad: float = minf(size.x, size.y) * 0.5 - 4.0
		draw_circle(center, rad, Color(0.03, 0.04, 0.06, 0.94))
		draw_arc(center, rad, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.16), 2.0, true)

		var is_driving: bool = GameState.mode in ["driving", "highway_cinematic"]
		var car: Dictionary = GameState.save.get("car", {})
		var px: float = float(car.get("x", 0.0)) if is_driving else float(GameState.save.get("playerX", 0.0))
		var pz: float = float(car.get("z", 0.0)) if is_driving else float(GameState.save.get("playerZ", 0.0))
		var yaw: float = float(car.get("yaw", 0.0)) if is_driving else float(GameState.save.get("playerYaw", 0.0))
		var scale_f: float = 0.34

		# City grid lines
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

class TachometerControl extends Control:
	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y * 0.5 + 4.0)
		var r: float = 86.0
		var max_scale_rpm: float = 8500.0
		var start_a: float = deg_to_rad(135.0)
		var span_a: float = deg_to_rad(255.0)

		# Outer metallic bezel & dark dial face
		draw_circle(c, r + 15.0, Color(0.02, 0.03, 0.05, 0.94))
		draw_arc(c, r + 14.0, 0.0, TAU, 56, Color(0.96, 0.62, 0.04, 0.35), 2.0, true)
		draw_arc(c, r, start_a, start_a + span_a, 48, Color(1, 1, 1, 0.12), 8.0, true)

		# Redline arc from car's redline_rpm to 8500
		var red_rpm: float = clampf(GameState.redline_rpm, 5200.0, 8200.0)
		var red_ratio: float = red_rpm / max_scale_rpm
		var red_start: float = start_a + span_a * red_ratio
		draw_arc(c, r, red_start, start_a + span_a, 18, Color("#dc2626"), 8.0, true)

		# Active RPM sweep arc
		var rpm_val: float = clampf(GameState.rpm, 0.0, max_scale_rpm)
		var ratio: float = rpm_val / max_scale_rpm
		var active_end: float = start_a + span_a * ratio
		var in_redline: bool = rpm_val >= (red_rpm - 250.0)
		var arc_col := Color("#ef4444") if in_redline else (Color("#22d3ee") if GameState.nitro_active else Color("#f59e0b"))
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

		# Outer Nitro / Boost side bar on the right-bottom edge
		var car_d: Dictionary = GameState.save.get("car", {})
		var perf: Dictionary = GameState.get_perf_now()
		var nitro_cap: float = float(perf.get("nitroCapacity", 0))
		if nitro_cap > 0.0:
			var n_frac: float = clampf(float(car_d.get("nitroCharge", 0.0)) / nitro_cap, 0.0, 1.0)
			var n_start: float = deg_to_rad(52.0)
			var n_span: float = deg_to_rad(-65.0)
			draw_arc(c, r + 9.0, n_start, n_start + n_span, 18, Color(0.05, 0.25, 0.4, 0.6), 4.0, true)
			if n_frac > 0.01:
				draw_arc(c, r + 9.0, n_start, n_start + n_span * n_frac, 18, Color("#38bdf8"), 4.0, true)

		# Sweeping RPM Needle
		draw_line(c, c + Vector2(cos(active_end), sin(active_end)) * (r - 10.0), Color("#ffffff") if GameState.shift_flash > 0.4 else Color("#f59e0b"), 3.0, true)
		draw_circle(c, 6.0, Color("#f59e0b"))

		# Shift Light LED + "CAMBIO" flash at top
		var shift_led_pos := c + Vector2(0.0, -r + 36.0)
		var led_on: bool = in_redline or GameState.shift_flash > 0.25
		var led_col := Color("#22d3ee") if GameState.shift_flash > 0.25 else (Color("#ef4444") if in_redline else Color(1, 1, 1, 0.14))
		draw_circle(shift_led_pos, 4.5, led_col)
		if led_on:
			draw_string(font, c + Vector2(-36.0, -r + 52.0), "CAMBIO!" if GameState.shift_flash > 0.25 else "CORTE", HORIZONTAL_ALIGNMENT_CENTER, 72.0, 10, led_col)

		# Animated Gear Badge (shows manual-style gear stepping)
		var gear_txt: String = "R" if GameState.gear == -1 else ("N" if GameState.gear == 0 else str(GameState.gear))
		var gear_box := Rect2(c + Vector2(22.0, 16.0), Vector2(30.0, 30.0))
		var g_bg := Color(0.13, 0.83, 0.93, 0.35) if GameState.shift_flash > 0.2 else Color(0.08, 0.1, 0.14, 0.9)
		var g_border := Color("#22d3ee") if GameState.shift_flash > 0.2 else Color("#f59e0b")
		draw_rect(gear_box, g_bg, true)
		draw_rect(gear_box, g_border, false, 1.5)
		draw_string(font, c + Vector2(22.0, 39.0), gear_txt, HORIZONTAL_ALIGNMENT_CENTER, 30.0, 20, Color.WHITE)

		# Digital Speed + Drivetrain + Boost / Drift
		var dt_lbl: String = str(perf.get("drivetrainLabel", "RWD"))
		draw_string(font, c + Vector2(-56.0, 28.0), str(GameState.speed_kmh), HORIZONTAL_ALIGNMENT_CENTER, 74.0, 28, Color.WHITE)
		draw_string(font, c + Vector2(-56.0, 44.0), "KM/H · %s" % dt_lbl, HORIZONTAL_ALIGNMENT_CENTER, 74.0, 10, Color("#94a3b8"))
		draw_string(font, c + Vector2(-38.0, -14.0), "x1000 RPM", HORIZONTAL_ALIGNMENT_CENTER, 76.0, 9, Color("#64748b"))

		if GameState.turbo_boost_bar > 0.08:
			draw_string(font, c + Vector2(-42.0, 62.0), "TURBO %.2f BAR" % GameState.turbo_boost_bar, HORIZONTAL_ALIGNMENT_CENTER, 84.0, 10, Color("#38bdf8"))

		var drift_abs: float = absf(GameState.drift_angle_deg)
		if drift_abs > 6.0 and GameState.speed_kmh > 18:
			var drift_col := Color("#22d3ee") if drift_abs > 16.0 else Color("#f59e0b")
			draw_string(font, c + Vector2(-44.0, -r - 22.0), "DRIFT %d°" % int(roundf(drift_abs)), HORIZONTAL_ALIGNMENT_CENTER, 88.0, 13, drift_col)

var sound_ref: Node

# Root containers
var _hud_root: Control
var _top_lbl: Label
var _minimap: MinimapControl
var _tacho: TachometerControl
var _crosshair: Control
var _prompt_panel: PanelContainer
var _prompt_title: Label
var _prompt_sub: Label
var _prompt_hint: Label
var _prompt_bar: ProgressBar
var _hand_badge: Label
var _toast_lbl: Label

var _race_panel: PanelContainer
var _race_lbl: Label
var _countdown_lbl: Label
var _deliv_lbl: Label

var _title_overlay: ColorRect
var _intro_overlay: ColorRect
var _continue_btn: Button

var _phone_panel: PanelContainer
var _phone_tab_content: VBoxContainer
var _phone_tab_idx: int = 0

var _cal_panel: PanelContainer
var _psi_slider: HSlider
var _psi_val_lbl: Label
var _height_slider: HSlider
var _height_val_lbl: Label
var _gear_slider: HSlider
var _gear_val_lbl: Label
var _paint_grid: HBoxContainer

var _hw_panel: PanelContainer
var _hw_cine_panel: PanelContainer
var _hw_cine_lbl: Label

func _ready() -> void:
	_build_ui()
	GameState.state_changed.connect(_refresh)
	_refresh()

func _style_panel(p: PanelContainer, bg: Color, border: Color = Color(1, 1, 1, 0.14)) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", sb)

func _build_ui() -> void:
	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_root)

	# Top telemetry bar
	var top_bar := PanelContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 14
	top_bar.offset_top = 12
	top_bar.offset_right = -14
	top_bar.offset_bottom = 52
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(top_bar, Color(0.04, 0.05, 0.08, 0.9))
	_hud_root.add_child(top_bar)

	_top_lbl = Label.new()
	_top_lbl.add_theme_font_size_override("font_size", 14)
	_top_lbl.add_theme_color_override("font_color", Color("#f8fafc"))
	top_bar.add_child(_top_lbl)

	# Minimap bottom-left
	_minimap = MinimapControl.new()
	_minimap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_minimap.offset_left = 18
	_minimap.offset_top = -176
	_minimap.offset_right = 174
	_minimap.offset_bottom = -20
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_minimap)

	# Tachometer (Reloj de RPM estilo NFS MW) bottom-right
	_tacho = TachometerControl.new()
	_tacho.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_tacho.offset_left = -242
	_tacho.offset_top = -242
	_tacho.offset_right = -18
	_tacho.offset_bottom = -18
	_tacho.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_tacho)

	# Crosshair
	_crosshair = Control.new()
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.offset_left = -4
	_crosshair.offset_top = -4
	_crosshair.offset_right = 4
	_crosshair.offset_bottom = 4
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot := ColorRect.new()
	dot.color = Color("#f59e0b")
	dot.set_anchors_preset(Control.PRESET_FULL_RECT)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.add_child(dot)
	_hud_root.add_child(_crosshair)

	# Prompt Card
	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -190
	_prompt_panel.offset_top = -160
	_prompt_panel.offset_right = 190
	_prompt_panel.offset_bottom = -70
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(_prompt_panel, Color(0.04, 0.05, 0.08, 0.94), Color("#f59e0b"))
	var pv := VBoxContainer.new()
	_prompt_title = Label.new()
	_prompt_title.add_theme_font_size_override("font_size", 15)
	_prompt_sub = Label.new()
	_prompt_sub.add_theme_font_size_override("font_size", 12)
	_prompt_sub.add_theme_color_override("font_color", Color("#94a3b8"))
	_prompt_hint = Label.new()
	_prompt_hint.add_theme_font_size_override("font_size", 13)
	_prompt_hint.add_theme_color_override("font_color", Color("#fbbf24"))
	_prompt_bar = ProgressBar.new()
	_prompt_bar.max_value = 1.0
	_prompt_bar.show_percentage = false
	pv.add_child(_prompt_title)
	pv.add_child(_prompt_sub)
	pv.add_child(_prompt_hint)
	pv.add_child(_prompt_bar)
	_prompt_panel.add_child(pv)
	_hud_root.add_child(_prompt_panel)

	# Held item badge
	_hand_badge = Label.new()
	_hand_badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_hand_badge.offset_left = -310
	_hand_badge.offset_top = -54
	_hand_badge.offset_right = -20
	_hand_badge.offset_bottom = -20
	_hand_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hand_badge.add_theme_font_size_override("font_size", 14)
	_hand_badge.add_theme_color_override("font_color", Color("#fbbf24"))
	_hud_root.add_child(_hand_badge)

	# Toast
	_toast_lbl = Label.new()
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_lbl.offset_left = -260
	_toast_lbl.offset_top = 64
	_toast_lbl.offset_right = 260
	_toast_lbl.offset_bottom = 96
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 14)
	_toast_lbl.add_theme_color_override("font_color", Color("#22d3ee"))
	_hud_root.add_child(_toast_lbl)

	# Race panel + Abandonar button
	_race_panel = PanelContainer.new()
	_race_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_race_panel.offset_left = 18
	_race_panel.offset_top = 66
	_race_panel.offset_right = 330
	_race_panel.offset_bottom = 148
	_style_panel(_race_panel, Color(0.05, 0.06, 0.09, 0.92), Color("#f59e0b"))
	var rv := VBoxContainer.new()
	_race_lbl = Label.new()
	_race_lbl.add_theme_font_size_override("font_size", 13)
	var ab_btn := Button.new()
	ab_btn.text = "Abandonar Carrera [Backspace]"
	ab_btn.pressed.connect(func(): GameState.abandon_race())
	rv.add_child(_race_lbl)
	rv.add_child(ab_btn)
	_race_panel.add_child(rv)
	_hud_root.add_child(_race_panel)

	_countdown_lbl = Label.new()
	_countdown_lbl.set_anchors_preset(Control.PRESET_CENTER)
	_countdown_lbl.offset_left = -120
	_countdown_lbl.offset_top = -60
	_countdown_lbl.offset_right = 120
	_countdown_lbl.offset_bottom = 40
	_countdown_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_lbl.add_theme_font_size_override("font_size", 56)
	_countdown_lbl.add_theme_color_override("font_color", Color("#f59e0b"))
	_hud_root.add_child(_countdown_lbl)

	_deliv_lbl = Label.new()
	_deliv_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_deliv_lbl.offset_left = -360
	_deliv_lbl.offset_top = 68
	_deliv_lbl.offset_right = -20
	_deliv_lbl.offset_bottom = 110
	_deliv_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_deliv_lbl.add_theme_font_size_override("font_size", 14)
	_deliv_lbl.add_theme_color_override("font_color", Color("#22d3ee"))
	_hud_root.add_child(_deliv_lbl)

	# Title Overlay
	_title_overlay = ColorRect.new()
	_title_overlay.color = Color(0.02, 0.03, 0.05, 0.88)
	_title_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	var tv := VBoxContainer.new()
	tv.set_anchors_preset(Control.PRESET_CENTER)
	tv.offset_left = -220
	tv.offset_top = -130
	tv.offset_right = 220
	tv.offset_bottom = 130
	tv.add_theme_constant_override("separation", 12)
	var t_head := Label.new()
	t_head.text = "APEX SHIFT · GODOT 4 PROTOTYPE"
	t_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_head.add_theme_font_size_override("font_size", 26)
	t_head.add_theme_color_override("font_color", Color("#f59e0b"))
	var t_sub := Label.new()
	t_sub.text = "Mundo abierto · Taller manual en primera persona · Clima integrado"
	t_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var new_btn := Button.new()
	new_btn.text = "Nueva Carrera (Empezar de 0)"
	new_btn.pressed.connect(func(): GameState.start_new_game())
	_continue_btn = Button.new()
	_continue_btn.text = "Continuar Partida Guardada"
	_continue_btn.pressed.connect(func(): GameState.continue_saved_game())
	tv.add_child(t_head)
	tv.add_child(t_sub)
	tv.add_child(new_btn)
	tv.add_child(_continue_btn)
	_title_overlay.add_child(tv)
	add_child(_title_overlay)

	# Intro Overlay
	_intro_overlay = ColorRect.new()
	_intro_overlay.color = Color(0.03, 0.02, 0.02, 0.92)
	_intro_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	var iv := VBoxContainer.new()
	iv.set_anchors_preset(Control.PRESET_CENTER)
	iv.offset_left = -260
	iv.offset_top = -120
	iv.offset_right = 260
	iv.offset_bottom = 120
	iv.add_theme_constant_override("separation", 14)
	var i_txt := Label.new()
	i_txt.text = "REDADA EN EL PUERTO\n\nTe incautaron tu auto anterior en una carrera clandestina.\nSalís a pie sin un peso. Nico te debe $700 en la esquina\ny en el Lote de Usados venden un Coupé 84 por $650."
	i_txt.autowrap_mode = TextServer.AUTOWRAP_WORD
	i_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var i_btn := Button.new()
	i_btn.text = "Salir al Callejón [Empezar]"
	i_btn.pressed.connect(func(): GameState.skip_intro_to_foot())
	iv.add_child(i_txt)
	iv.add_child(i_btn)
	_intro_overlay.add_child(iv)
	add_child(_intro_overlay)

	# Smartphone Overlay
	_phone_panel = PanelContainer.new()
	_phone_panel.set_anchors_preset(Control.PRESET_CENTER)
	_phone_panel.offset_left = -240
	_phone_panel.offset_top = -240
	_phone_panel.offset_right = 240
	_phone_panel.offset_bottom = 240
	_style_panel(_phone_panel, Color(0.04, 0.05, 0.08, 0.98), Color("#06b6d4"))
	var ph_v := VBoxContainer.new()
	ph_v.add_theme_constant_override("separation", 8)
	var tabs := HBoxContainer.new()
	for idx_lbl in [[0, "Clima 100%"], [1, "Mensajes/GPS"], [2, "Entregas"], [3, "Mi Auto"]]:
		var b := Button.new()
		b.text = idx_lbl[1]
		var idx: int = idx_lbl[0]
		b.pressed.connect(func():
			_phone_tab_idx = idx
			_rebuild_phone_content()
		)
		tabs.add_child(b)
	var close_ph := Button.new()
	close_ph.text = "X"
	close_ph.pressed.connect(func(): GameState.toggle_phone())
	tabs.add_child(close_ph)
	ph_v.add_child(tabs)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(440, 390)
	_phone_tab_content = VBoxContainer.new()
	_phone_tab_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_phone_tab_content)
	ph_v.add_child(scroll)
	_phone_panel.add_child(ph_v)
	add_child(_phone_panel)

	# Calibration + Paint Modal
	_cal_panel = PanelContainer.new()
	_cal_panel.set_anchors_preset(Control.PRESET_CENTER)
	_cal_panel.offset_left = -220
	_cal_panel.offset_top = -200
	_cal_panel.offset_right = 220
	_cal_panel.offset_bottom = 200
	_style_panel(_cal_panel, Color(0.05, 0.06, 0.09, 0.98), Color("#f59e0b"))
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	var c_title := Label.new()
	c_title.text = "CALIBRACIÓN DE TALLER Y PINTURA"
	cv.add_child(c_title)

	_psi_val_lbl = Label.new()
	_psi_slider = HSlider.new()
	_psi_slider.min_value = 0.6
	_psi_slider.max_value = 1.8
	_psi_slider.step = 0.05
	_psi_slider.value_changed.connect(func(_v): _on_cal_changed())
	cv.add_child(_psi_val_lbl)
	cv.add_child(_psi_slider)

	_height_val_lbl = Label.new()
	_height_slider = HSlider.new()
	_height_slider.min_value = -35.0
	_height_slider.max_value = 15.0
	_height_slider.step = 5.0
	_height_slider.value_changed.connect(func(_v): _on_cal_changed())
	cv.add_child(_height_val_lbl)
	cv.add_child(_height_slider)

	_gear_val_lbl = Label.new()
	_gear_slider = HSlider.new()
	_gear_slider.min_value = -1.0
	_gear_slider.max_value = 1.0
	_gear_slider.step = 0.1
	_gear_slider.value_changed.connect(func(_v): _on_cal_changed())
	cv.add_child(_gear_val_lbl)
	cv.add_child(_gear_slider)

	var p_lbl := Label.new()
	p_lbl.text = "Pintura rápida ($60):"
	cv.add_child(p_lbl)
	_paint_grid = HBoxContainer.new()
	for pc in GameData.PAINT_COLORS:
		var pb := Button.new()
		pb.custom_minimum_size = Vector2(36, 28)
		pb.text = ""
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(str(pc["hex"]))
		pb.add_theme_stylebox_override("normal", sb)
		var hex_val: String = str(pc["hex"])
		pb.pressed.connect(func():
			if GameState.apply_paint_color(hex_val) and sound_ref:
				sound_ref.play_paint()
		)
		_paint_grid.add_child(pb)
	cv.add_child(_paint_grid)

	var c_close := Button.new()
	c_close.text = "Cerrar [ESC]"
	c_close.pressed.connect(func(): GameState.close_modals())
	cv.add_child(c_close)
	_cal_panel.add_child(cv)
	add_child(_cal_panel)

	# Highway Prompt Modal
	_hw_panel = PanelContainer.new()
	_hw_panel.set_anchors_preset(Control.PRESET_CENTER)
	_hw_panel.offset_left = -200
	_hw_panel.offset_top = -140
	_hw_panel.offset_right = 200
	_hw_panel.offset_bottom = 140
	_style_panel(_hw_panel, Color(0.04, 0.05, 0.09, 0.98), Color("#06b6d4"))
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 8)
	var hl := Label.new()
	hl.text = "ACCESO A AUTOPISTA · VIAJE RÁPIDO"
	hv.add_child(hl)
	for g in GameData.HIGHWAY_GATES:
		var gb := Button.new()
		gb.text = "Ir a: %s" % str(g["short"])
		var gid: String = str(g["id"])
		gb.pressed.connect(func(): GameState.choose_highway_fast_travel(gid))
		hv.add_child(gb)
	var h_cancel := Button.new()
	h_cancel.text = "Seguir manejando por mi cuenta"
	h_cancel.pressed.connect(func(): GameState.choose_highway_fast_travel(""))
	hv.add_child(h_cancel)
	_hw_panel.add_child(hv)
	add_child(_hw_panel)

	# Highway Cinematic Bar
	_hw_cine_panel = PanelContainer.new()
	_hw_cine_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hw_cine_panel.offset_left = -220
	_hw_cine_panel.offset_top = -90
	_hw_cine_panel.offset_right = 220
	_hw_cine_panel.offset_bottom = -30
	_style_panel(_hw_cine_panel, Color(0.04, 0.05, 0.08, 0.92), Color("#06b6d4"))
	_hw_cine_lbl = Label.new()
	_hw_cine_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hw_cine_panel.add_child(_hw_cine_lbl)
	add_child(_hw_cine_panel)

func _on_cal_changed() -> void:
	var psi: float = _psi_slider.value
	var hm: float = _height_slider.value
	var gb: float = _gear_slider.value
	_psi_val_lbl.text = "Presión Turbo: %.2f BAR" % psi
	_height_val_lbl.text = "Altura Suspensión: %d mm" % int(hm)
	_gear_val_lbl.text = "Relación Caja: %.1f (Aceleración <-> Velocidad)" % gb
	GameState.update_calibration(psi, hm, gb)

func _rebuild_phone_content() -> void:
	for c in _phone_tab_content.get_children():
		c.queue_free()

	var w: Dictionary = GameState.get_weather_now()
	if _phone_tab_idx == 0:
		var forecast: Array = WeatherSystem.build_exact_forecast(float(GameState.save["worldMinutes"]))
		for b in forecast:
			var l := Label.new()
			l.text = "%s · %s · %d°C · Lluvia %d%% · Asfalto %d%%\n%s" % [str(b["hourLabel"]), str(b["label"]), int(b["tempC"]), int(b["rainIntensity"]), int(b["wetness"]), str(b["gripAdvice"])]
			l.autowrap_mode = TextServer.AUTOWRAP_WORD
			l.add_theme_font_size_override("font_size", 12)
			_phone_tab_content.add_child(l)
	elif _phone_tab_idx == 1:
		var msgs: Array = GameState.build_messages(bool(w["isNight"]))
		for m in msgs:
			var l := Label.new()
			l.text = "[%s] %s (%s):\n%s" % [str(m["timeLabel"]), str(m["sender"]), str(m["role"]), str(m["body"])]
			l.autowrap_mode = TextServer.AUTOWRAP_WORD
			l.add_theme_font_size_override("font_size", 12)
			_phone_tab_content.add_child(l)
			if m.has("gpsTarget"):
				var gb := Button.new()
				var tgt: Dictionary = m["gpsTarget"]
				gb.text = "Marcar GPS: %s" % str(tgt["label"])
				gb.pressed.connect(func():
					GameState.set_gps_target(tgt)
					GameState.toggle_phone()
				)
				_phone_tab_content.add_child(gb)
	elif _phone_tab_idx == 2:
		for m in GameData.DELIVERY_MISSIONS:
			var b := Button.new()
			b.text = "%s (+$%d · %ds)" % [str(m["title"]), int(m["rewardMoney"]), int(m["timeLimitSec"])]
			var mid: String = str(m["id"])
			b.pressed.connect(func(): GameState.start_delivery_mission(mid))
			_phone_tab_content.add_child(b)
	elif _phone_tab_idx == 3:
		var perf: Dictionary = GameState.get_perf_now()
		var active_id: String = str(perf.get("specId", "coupe_84"))
		var summary := Label.new()
		summary.text = "%s (%s · Clase %s)\n%d HP / %d Nm · Vel. Máx %d km/h · %d kg\nEntre ejes: %.2fm · Trocha: %.2fm · Reparto Del: %d%%\nAgarre efectivo: %.2f · Legalidad: %d%%" % [
			str(perf.get("displayName", "Auto")),
			str(perf.get("drivetrainLabel", "RWD")),
			str(perf["carClass"]),
			int(perf["hp"]),
			int(perf["torque"]),
			int(perf["topSpeedKmh"]),
			int(perf["weightKg"]),
			float(perf.get("wheelbaseM", 2.46)),
			float(perf.get("trackWidthM", 1.48)),
			int(roundf(float(perf.get("frontWeightBias", 0.52)) * 100.0)),
			float(perf.get("effectiveGrip", 1.0)),
			int(perf["legalityScore"])
		]
		summary.autowrap_mode = TextServer.AUTOWRAP_WORD
		summary.add_theme_font_size_override("font_size", 12)
		_phone_tab_content.add_child(summary)

		var issues: Array = perf["drivableIssues"]
		if issues.size() > 0:
			var il := Label.new()
			il.text = "Alertas: " + ", ".join(issues)
			il.add_theme_color_override("font_color", Color("#f87171"))
			il.autowrap_mode = TextServer.AUTOWRAP_WORD
			il.add_theme_font_size_override("font_size", 12)
			_phone_tab_content.add_child(il)

		var sep := HSeparator.new()
		_phone_tab_content.add_child(sep)

		var cat_head := Label.new()
		cat_head.text = "VEHÍCULOS DISPONIBLES (resources/cars/*.tres)"
		cat_head.add_theme_color_override("font_color", Color("#fbbf24"))
		cat_head.add_theme_font_size_override("font_size", 12)
		_phone_tab_content.add_child(cat_head)

		var owned_cars: Array = GameState.save.get("ownedCars", [])
		for item in GameData.CAR_SPEC_LIST:
			var sp := item as CarSpec
			var card := Label.new()
			card.text = "\n%s [%s] — %d HP · %d kg · Ejes %.2fm · Trocha %.2fm\n%s" % [
				sp.display_name,
				sp.get_drivetrain_label(),
				int(sp.base_hp),
				int(sp.base_weight_kg),
				sp.wheelbase_m,
				sp.track_width_m,
				sp.subtitle
			]
			card.autowrap_mode = TextServer.AUTOWRAP_WORD
			card.add_theme_font_size_override("font_size", 11)
			_phone_tab_content.add_child(card)

			var sid: String = sp.car_id
			if sid == active_id and bool(GameState.save["car"].get("owned", false)):
				var act_lbl := Label.new()
				act_lbl.text = "★ VEHÍCULO ACTIVO"
				act_lbl.add_theme_color_override("font_color", Color("#22c55e"))
				act_lbl.add_theme_font_size_override("font_size", 11)
				_phone_tab_content.add_child(act_lbl)
			elif owned_cars.has(sid):
				var sel_btn := Button.new()
				sel_btn.text = "Sacar al mundo: %s" % sp.display_name
				sel_btn.pressed.connect(func():
					GameState.switch_or_buy_car(sid, true)
					_rebuild_phone_content()
				)
				_phone_tab_content.add_child(sel_btn)
			else:
				var row := HBoxContainer.new()
				var buy_btn := Button.new()
				buy_btn.text = "Comprar ($%d)" % sp.price
				buy_btn.pressed.connect(func():
					if GameState.switch_or_buy_car(sid, false):
						_rebuild_phone_content()
				)
				var test_btn := Button.new()
				test_btn.text = "Probar gratis (.glb)"
				test_btn.pressed.connect(func():
					if GameState.switch_or_buy_car(sid, true):
						_rebuild_phone_content()
				)
				row.add_child(buy_btn)
				row.add_child(test_btn)
				_phone_tab_content.add_child(row)

func _process(_delta: float) -> void:
	_minimap.queue_redraw()
	if GameState.mode in ["driving", "highway_cinematic"]:
		_tacho.queue_redraw()
	_refresh_live_text()

func _refresh_live_text() -> void:
	var w: Dictionary = GameState.get_weather_now()
	var perf: Dictionary = GameState.get_perf_now()
	_top_lbl.text = "DÍA %d · %s  |  %s (%d%% mojado)  |  $%d  |  %d REP  |  %s (%s · %s · %d HP)" % [
		int(w["dayNumber"]), str(w["clockText"]), str(w["label"]),
		int(roundf(float(w["roadWetness"]) * 100.0)),
		int(GameState.save.get("money", 0)), int(GameState.save.get("reputation", 0)),
		str(perf.get("displayName", "Auto")), str(perf.get("drivetrainLabel", "RWD")),
		str(perf["carClass"]), int(perf["hp"])
	]

	_toast_lbl.visible = GameState.toast_text != ""
	_toast_lbl.text = GameState.toast_text

	var pr: Dictionary = GameState.current_prompt
	_prompt_panel.visible = not pr.is_empty() and not GameState.has_any_modal() and GameState.mode in ["foot", "driving"]
	if _prompt_panel.visible:
		_prompt_title.text = str(pr.get("title", ""))
		_prompt_sub.text = str(pr.get("subtitle", ""))
		_prompt_sub.visible = _prompt_sub.text != ""
		_prompt_hint.text = str(pr.get("actionHint", ""))
		var hp_val: float = float(pr.get("holdProgress", 0.0))
		_prompt_bar.visible = hp_val > 0.01
		_prompt_bar.value = hp_val

	if not GameState.active_race.is_empty():
		var ar: Dictionary = GameState.active_race
		var def: Dictionary = ar["def"]
		var cd: float = float(ar["countdownSec"])
		_countdown_lbl.visible = cd > 0.0
		if cd > 0.0:
			var c_int: int = int(ceilf(cd))
			_countdown_lbl.text = "¡YA!" if c_int <= 0 else str(c_int)
		_race_panel.visible = true
		var wps: Array = def["waypoints"]
		_race_lbl.text = "%s\nVuelta %d/%d · CP %d/%d · %.1fs" % [
			str(def["name"]), int(ar["lap"]), int(def["laps"]),
			int(ar["checkpoint"]) + 1, wps.size(), float(ar["elapsedSec"])
		]
	else:
		_race_panel.visible = false
		_countdown_lbl.visible = false

	if not GameState.active_delivery.is_empty():
		var ad: Dictionary = GameState.active_delivery
		var m: Dictionary = ad["mission"]
		_deliv_lbl.visible = true
		_deliv_lbl.text = "%s · %ds restante" % [str(m["title"]), int(ceilf(float(ad["remainingSec"])))]
	else:
		_deliv_lbl.visible = false

	if not GameState.highway_active.is_empty():
		_hw_cine_panel.visible = true
		var ha: Dictionary = GameState.highway_active
		_hw_cine_lbl.text = "VIAJE EN AUTOPISTA (%s) -> %s · [ESPACIO] Saltar" % ["TEMERARIO" if str(ha["profile"]) == "reckless" else "SEGURO", str(ha["destLabel"])]
	else:
		_hw_cine_panel.visible = false

func _refresh() -> void:
	var m: String = GameState.mode
	_title_overlay.visible = (m == "title")
	_continue_btn.visible = GameState.has_saved_game()
	_intro_overlay.visible = (m == "intro")

	var playing: bool = m in ["foot", "driving", "highway_cinematic"]
	_hud_root.visible = playing
	_crosshair.visible = (m == "foot") and not GameState.has_any_modal()
	_tacho.visible = (m == "driving" or m == "highway_cinematic")

	if GameState.held_part_id != "" and GameData.PARTS_CATALOG.has(GameState.held_part_id):
		_hand_badge.text = "En mano: %s [Q guardar]" % str(GameData.PARTS_CATALOG[GameState.held_part_id]["shortName"])
	elif GameState.held_tool != "none":
		_hand_badge.text = "Herramienta: %s [Q soltar]" % GameState.held_tool.to_upper()
	else:
		_hand_badge.text = "[TAB] Celular"

	_phone_panel.visible = GameState.phone_open
	if _phone_panel.visible:
		_rebuild_phone_content()

	_cal_panel.visible = GameState.calibration_open or GameState.paint_open
	if _cal_panel.visible:
		var cal: Dictionary = GameState.save["car"]["calibration"]
		_psi_slider.set_value_no_signal(float(cal["turboPsi"]))
		_height_slider.set_value_no_signal(float(cal["rideHeightMm"]))
		_gear_slider.set_value_no_signal(float(cal["gearRatioBias"]))
		_psi_val_lbl.text = "Presión Turbo: %.2f BAR" % _psi_slider.value
		_height_val_lbl.text = "Altura Suspensión: %d mm" % int(_height_slider.value)
		_gear_val_lbl.text = "Relación Caja: %.1f" % _gear_slider.value

	_hw_panel.visible = GameState.highway_prompt_district != ""
