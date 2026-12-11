extends CanvasLayer

var sound_ref: Node

@onready var _hud_root: Control = $HudRoot
@onready var _day_weather_lbl: Label = $HudRoot/TopBar/TopRow/DayWeatherLabel
@onready var _car_spec_lbl: Label = $HudRoot/TopBar/TopRow/CarSpecLabel
@onready var _economy_lbl: Label = $HudRoot/TopBar/TopRow/EconomyLabel
@onready var _minimap: MinimapControl = $HudRoot/Minimap
@onready var _tacho: TachometerControl = $HudRoot/Tachometer
@onready var _crosshair: Control = $HudRoot/Crosshair

@onready var _prompt_panel: PanelContainer = $HudRoot/PromptPanel
@onready var _prompt_title: Label = $HudRoot/PromptPanel/VBox/PromptTitle
@onready var _prompt_sub: Label = $HudRoot/PromptPanel/VBox/PromptSub
@onready var _prompt_hint: Label = $HudRoot/PromptPanel/VBox/PromptHint
@onready var _prompt_bar: ProgressBar = $HudRoot/PromptPanel/VBox/PromptBar

@onready var _hand_badge_panel: PanelContainer = $HudRoot/HandBadgePanel
@onready var _hand_badge: Label = $HudRoot/HandBadgePanel/HandBadgeLabel
@onready var _toast_panel: PanelContainer = $HudRoot/ToastPanel
@onready var _toast_lbl: Label = $HudRoot/ToastPanel/ToastLabel

@onready var _race_panel: PanelContainer = $HudRoot/RacePanel
@onready var _race_lbl: Label = $HudRoot/RacePanel/VBox/RaceLabel
@onready var _abandon_btn: Button = $HudRoot/RacePanel/VBox/AbandonButton
@onready var _countdown_lbl: Label = $HudRoot/CountdownLabel
@onready var _deliv_panel: PanelContainer = $HudRoot/DeliveryPanel
@onready var _deliv_lbl: Label = $HudRoot/DeliveryPanel/DeliveryLabel
@onready var _hw_cine_panel: PanelContainer = $HudRoot/HighwayCinePanel
@onready var _hw_cine_lbl: Label = $HudRoot/HighwayCinePanel/HighwayCineLabel

@onready var _title_overlay: ColorRect = $TitleOverlay
@onready var _new_btn: Button = $TitleOverlay/TitleCard/VBox/NewGameButton
@onready var _continue_btn: Button = $TitleOverlay/TitleCard/VBox/ContinueButton

@onready var _intro_overlay: ColorRect = $IntroOverlay
@onready var _start_btn: Button = $IntroOverlay/IntroCard/VBox/StartButton

@onready var _phone_panel: PanelContainer = $PhonePanel
@onready var _tab_weather: Button = $PhonePanel/VBox/Tabs/TabWeather
@onready var _tab_msgs: Button = $PhonePanel/VBox/Tabs/TabMessages
@onready var _tab_delivs: Button = $PhonePanel/VBox/Tabs/TabDeliveries
@onready var _tab_car: Button = $PhonePanel/VBox/Tabs/TabCar
@onready var _close_phone: Button = $PhonePanel/VBox/Tabs/ClosePhone
@onready var _phone_tab_content: VBoxContainer = $PhonePanel/VBox/Scroll/PhoneTabContent
var _phone_tab_idx: int = 0

@onready var _cal_panel: PanelContainer = $CalibrationPanel
@onready var _psi_slider: HSlider = $CalibrationPanel/VBox/PsiSlider
@onready var _psi_val_lbl: Label = $CalibrationPanel/VBox/PsiValLabel
@onready var _height_slider: HSlider = $CalibrationPanel/VBox/HeightSlider
@onready var _height_val_lbl: Label = $CalibrationPanel/VBox/HeightValLabel
@onready var _gear_slider: HSlider = $CalibrationPanel/VBox/GearSlider
@onready var _gear_val_lbl: Label = $CalibrationPanel/VBox/GearValLabel
@onready var _paint_grid: HBoxContainer = $CalibrationPanel/VBox/PaintGrid
@onready var _close_cal: Button = $CalibrationPanel/VBox/CloseCal

@onready var _hw_panel: PanelContainer = $HighwayPromptPanel
@onready var _gates_list: VBoxContainer = $HighwayPromptPanel/VBox/GatesList
@onready var _cancel_hw: Button = $HighwayPromptPanel/VBox/CancelHighway

func _ready() -> void:
	_wire_scene_controls()
	GameState.state_changed.connect(_refresh)
	_refresh()

func _wire_scene_controls() -> void:
	_abandon_btn.pressed.connect(func(): GameState.abandon_race())
	_new_btn.pressed.connect(func(): GameState.start_new_game())
	_continue_btn.pressed.connect(func(): GameState.continue_saved_game())
	_start_btn.pressed.connect(func(): GameState.skip_intro_to_foot())

	_tab_weather.pressed.connect(func():
		_phone_tab_idx = 0
		_rebuild_phone_content()
	)
	_tab_msgs.pressed.connect(func():
		_phone_tab_idx = 1
		_rebuild_phone_content()
	)
	_tab_delivs.pressed.connect(func():
		_phone_tab_idx = 2
		_rebuild_phone_content()
	)
	_tab_car.pressed.connect(func():
		_phone_tab_idx = 3
		_rebuild_phone_content()
	)
	_close_phone.pressed.connect(func(): GameState.toggle_phone())

	_psi_slider.value_changed.connect(func(_v): _on_cal_changed())
	_height_slider.value_changed.connect(func(_v): _on_cal_changed())
	_gear_slider.value_changed.connect(func(_v): _on_cal_changed())
	_close_cal.pressed.connect(func(): GameState.close_modals())

	for c in _paint_grid.get_children():
		c.queue_free()
	for pc in GameData.PAINT_COLORS:
		var pb := Button.new()
		pb.custom_minimum_size = Vector2(36, 28)
		pb.text = ""
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(str(pc["hex"]))
		sb.set_corner_radius_all(4)
		pb.add_theme_stylebox_override("normal", sb)
		var hex_val: String = str(pc["hex"])
		pb.pressed.connect(func():
			if GameState.apply_paint_color(hex_val) and sound_ref:
				sound_ref.play_paint()
		)
		_paint_grid.add_child(pb)

	for c in _gates_list.get_children():
		c.queue_free()
	for g in GameData.HIGHWAY_GATES:
		var gb := Button.new()
		gb.text = "Ir a: %s" % str(g["short"])
		var gid: String = str(g["id"])
		gb.pressed.connect(func(): GameState.choose_highway_fast_travel(gid))
		_gates_list.add_child(gb)
	_cancel_hw.pressed.connect(func(): GameState.choose_highway_fast_travel(""))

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
	_day_weather_lbl.text = "DÍA %d · %s  |  %s (%d%% mojado)" % [
		int(w["dayNumber"]), str(w["clockText"]), str(w["label"]),
		int(roundf(float(w["roadWetness"]) * 100.0))
	]
	_car_spec_lbl.text = "%s · %s · CLASE %s · %d HP" % [
		str(perf.get("displayName", "Auto")), str(perf.get("drivetrainLabel", "RWD")),
		str(perf["carClass"]), int(perf["hp"])
	]
	_economy_lbl.text = "$%d   ·   %d REP" % [
		int(GameState.save.get("money", 0)), int(GameState.save.get("reputation", 0))
	]

	_toast_panel.visible = GameState.toast_text != ""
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
		_deliv_panel.visible = true
		_deliv_lbl.text = "%s · %ds restante" % [str(m["title"]), int(ceilf(float(ad["remainingSec"])))]
	else:
		_deliv_panel.visible = false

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
	_hand_badge_panel.visible = (m == "foot")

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
