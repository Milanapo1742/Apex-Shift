extends Resource
class_name CarSpec

@export_group("Identidad y Modelo")
@export var car_id: String = "coupe_84"
@export var display_name: String = "Coupé 84 Base"
@export var subtitle: String = "Tracción trasera liviano · Ideal para empezar"
@export var price: int = 650
@export var model_scene: PackedScene
@export var model_path: String = ""
@export var default_paint: Color = Color("#7f8c8d")

@export_group("Geometría y Peso")
@export var auto_detect_dimensions_from_glb: bool = true
@export_range(1.8, 3.4, 0.01) var wheelbase_m: float = 2.46
@export_range(1.2, 2.0, 0.01) var track_width_m: float = 1.48
@export_range(0.24, 0.48, 0.01) var wheel_radius_m: float = 0.34
@export_range(650.0, 2200.0, 10.0) var base_weight_kg: float = 1040.0
@export_range(0.38, 0.65, 0.01) var front_weight_bias: float = 0.51

@export_group("Tren Motriz y Motor Base")
@export_enum("FWD", "RWD", "AWD") var drivetrain: int = 1
@export var base_hp: float = 105.0
@export var base_torque: float = 135.0
@export var base_top_speed_kmh: float = 158.0
@export var base_dry_grip: float = 0.90
@export var base_wet_grip: float = 0.64
@export var base_brake_power: float = 1.0

@export_group("Conducción Estilo NFS MW")
@export_range(0.6, 1.8, 0.05) var steering_response: float = 1.15
@export_range(0.2, 1.6, 0.05) var drift_slip_factor: float = 0.92
@export_range(0.1, 1.0, 0.05) var stability_assist: float = 0.68
@export_range(0.3, 1.4, 0.05) var suspension_stiffness: float = 0.65

func get_drivetrain_label() -> String:
	match drivetrain:
		0:
			return "FWD"
		1:
			return "RWD"
		2:
			return "AWD"
	return "RWD"
