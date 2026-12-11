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

@export_group("Caja de Cambios y Curva de Motor")
@export_range(5500.0, 9000.0, 100.0) var redline_rpm: float = 6500.0
@export_range(3000.0, 7500.0, 100.0) var peak_torque_rpm: float = 4200.0
@export_range(2.8, 5.2, 0.05) var final_drive: float = 4.25
@export_range(0.0, 0.40, 0.02) var shift_reaction_delay: float = 0.14
@export_range(0.10, 0.85, 0.02) var shift_time_sec: float = 0.46
@export var gear_ratios: PackedFloat32Array = PackedFloat32Array([3.45, 2.15, 1.48, 1.10, 0.86])

@export_group("Conducción Estilo NFS MW")
@export_range(0.3, 1.5, 0.02) var steering_response: float = 0.58
@export_range(0.2, 1.6, 0.05) var drift_slip_factor: float = 0.88
@export_range(0.1, 1.0, 0.05) var stability_assist: float = 0.72
@export_range(0.3, 1.4, 0.05) var suspension_stiffness: float = 0.56

func get_drivetrain_label() -> String:
	match drivetrain:
		0:
			return "FWD"
		1:
			return "RWD"
		2:
			return "AWD"
	return "RWD"
