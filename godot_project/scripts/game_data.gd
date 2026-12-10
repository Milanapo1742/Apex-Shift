extends Node

const FALLBACK_CAR_PATHS: Array = [
	"res://resources/cars/coupe_84.tres",
	"res://resources/cars/galant_vr4.tres"
]

var CAR_SPECS: Dictionary = {} # car_id -> CarSpec
var CAR_SPEC_LIST: Array = [] # Array of CarSpec

func _ready() -> void:
	_load_car_specs()

func _load_car_specs() -> void:
	CAR_SPECS.clear()
	CAR_SPEC_LIST.clear()
	var seen_paths: Dictionary = {}

	var dir := DirAccess.open("res://resources/cars")
	if dir:
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while fname != "":
			if not dir.current_is_dir():
				var clean_name: String = fname.trim_suffix(".remap")
				if clean_name.ends_with(".tres"):
					var full_path: String = "res://resources/cars/" + clean_name
					if not seen_paths.has(full_path):
						seen_paths[full_path] = true
						_register_car_path(full_path)
			fname = dir.get_next()
		dir.list_dir_end()

	for fp in FALLBACK_CAR_PATHS:
		if not seen_paths.has(fp):
			seen_paths[fp] = true
			_register_car_path(fp)

func _register_car_path(path: String) -> void:
	if not ResourceLoader.exists(path):
		return
	var res := ResourceLoader.load(path)
	if res is CarSpec:
		var spec := res as CarSpec
		if not CAR_SPECS.has(spec.car_id):
			CAR_SPECS[spec.car_id] = spec
			CAR_SPEC_LIST.append(spec)

func get_car_spec(car_id: String) -> CarSpec:
	if CAR_SPECS.has(car_id):
		return CAR_SPECS[car_id] as CarSpec
	if CAR_SPEC_LIST.size() > 0:
		return CAR_SPEC_LIST[0] as CarSpec
	return CarSpec.new()

const PARTS_CATALOG: Dictionary = {
	"engine_stock": {
		"id": "engine_stock",
		"name": "Motor 1.6L Carburado de Serie",
		"shortName": "Motor 1.6L Serie",
		"category": "engine",
		"tier": 1,
		"price": 0,
		"shop": "stock",
		"hpBonus": 0.0,
		"torqueBonus": 0.0,
		"dryGrip": 0.0,
		"wetGrip": 0.0,
		"brakeBonus": 0.0,
		"topSpeedBonus": 0.0,
		"weightDelta": 0.0,
		"nitroCap": 0.0,
		"legalityDelta": 0.0,
		"colorHex": 0x6b7280,
		"note": "Confiable y legal, potencia modesta para empezar."
	},
	"engine_intake_street": {
		"id": "engine_intake_street",
		"name": "Admisión Deportiva + Árbol Levas Calle",
		"shortName": "Admisión Calle",
		"category": "engine",
		"tier": 2,
		"price": 420,
		"shop": "tuner",
		"hpBonus": 32.0,
		"torqueBonus": 26.0,
		"dryGrip": 0.0,
		"wetGrip": 0.0,
		"brakeBonus": 0.0,
		"topSpeedBonus": 14.0,
		"weightDelta": -6.0,
		"nitroCap": 0.0,
		"legalityDelta": -8.0,
		"colorHex": 0xd97706,
		"note": "Mejor respuesta en altas RPM sin llamar demasiado la atención."
	},
	"engine_forged_sport": {
		"id": "engine_forged_sport",
		"name": "Bloque 2.0L Pistones Forjados Sport",
		"shortName": "Bloque 2.0L Forjado",
		"category": "engine",
		"tier": 3,
		"price": 1150,
		"shop": "tuner",
		"hpBonus": 78.0,
		"torqueBonus": 68.0,
		"dryGrip": 0.0,
		"wetGrip": 0.0,
		"brakeBonus": 0.0,
		"topSpeedBonus": 32.0,
		"weightDelta": -10.0,
		"nitroCap": 0.0,
		"legalityDelta": -22.0,
		"colorHex": 0xef4444,
		"note": "Preparado para soportar presión de turbo alta."
	},
	"turbo_street": {
		"id": "turbo_street",
		"name": "Kit Turbo T25 + Intercooler Frontal",
		"shortName": "Turbo T25 Calle",
		"category": "turbo",
		"tier": 2,
		"price": 680,
		"shop": "tuner",
		"hpBonus": 54.0,
		"torqueBonus": 62.0,
		"dryGrip": 0.0,
		"wetGrip": 0.0,
		"brakeBonus": 0.0,
		"topSpeedBonus": 24.0,
		"weightDelta": 12.0,
		"nitroCap": 0.0,
		"legalityDelta": -18.0,
		"colorHex": 0x06b6d4,
		"note": "Empuje notable desde 3.500 RPM con válvula de descarga."
	},
	"turbo_twinscroll": {
		"id": "turbo_twinscroll",
		"name": "Turbo Twin-Scroll Competición",
		"shortName": "Turbo Twin-Scroll",
		"category": "turbo",
		"tier": 4,
		"price": 1750,
		"shop": "underground",
		"hpBonus": 125.0,
		"torqueBonus": 135.0,
		"dryGrip": 0.0,
		"wetGrip": 0.0,
		"brakeBonus": 0.0,
		"topSpeedBonus": 48.0,
		"weightDelta": 16.0,
		"nitroCap": 0.0,
		"legalityDelta": -36.0,
		"colorHex": 0xf59e0b,
		"note": "Pieza clandestina de alto caudal. Requiere buenas cubiertas en lluvia."
	},
	"exhaust_stock": {
		"id": "exhaust_stock",
		"name": "Escape Silenciado Original",
		"shortName": "Escape Serie",
		"category": "exhaust",
		"tier": 1,
		"price": 0,
		"shop": "stock",
		"hpBonus": 0.0,
		"torqueBonus": 0.0,
		"dryGrip": 0.0,
		"wetGrip": 0.0,
		"brakeBonus": 0.0,
		"topSpeedBonus": 0.0,
		"weightDelta": 0.0,
		"nitroCap": 0.0,
		"legalityDelta": 0.0,
		"colorHex": 0x52525b,
		"note": "Silencioso, homologado para calle."
	},
	"exhaust_titanium": {
		"id": "exhaust_titanium",
		"name": "Línea Completa Titanio Sin Catalizador",
		"shortName": "Escape Titanio",
		"category": "exhaust",
		"tier": 3,
		"price": 390,
		"shop": "tuner",
		"hpBonus": 24.0,
		"torqueBonus": 22.0,
		"dryGrip": 0.0,
		"wetGrip": 0.0,
		"brakeBonus": 0.0,
		"topSpeedBonus": 12.0,
		"weightDelta": -14.0,
		"nitroCap": 0.0,
		"legalityDelta": -20.0,
		"colorHex": 0x38bdf8,
		"note": "Reduce peso y libera gases con petardeos al soltar el acelerador."
	},
	"nitro_wet_kit": {
		"id": "nitro_wet_kit",
		"name": "Botella Óxido Nitroso N2O (10 lb)",
		"shortName": "Kit Nitro N2O",
		"category": "nitro",
		"tier": 3,
		"price": 780,
		"shop": "tuner",
		"hpBonus": 8.0,
		"torqueBonus": 8.0,
		"dryGrip": 0.0,
		"wetGrip": 0.0,
		"brakeBonus": 0.0,
		"topSpeedBonus": 10.0,
		"weightDelta": 9.0,
		"nitroCap": 100.0,
		"legalityDelta": -25.0,
		"colorHex": 0x0ea5e9,
		"note": "Inyección directa con Shift al manejar. Ilegal en vía pública."
	},
	"tire_stock": {
		"id": "tire_stock",
		"name": "Cubierta Económica 185/65",
		"shortName": "Cubierta Serie",
		"category": "tires",
		"tier": 1,
		"price": 90,
		"shop": "stock",
		"hpBonus": 0.0,
		"torqueBonus": 0.0,
		"dryGrip": 0.0,
		"wetGrip": 0.0,
		"brakeBonus": 0.0,
		"topSpeedBonus": 0.0,
		"weightDelta": 0.0,
		"nitroCap": 0.0,
		"legalityDelta": 0.0,
		"colorHex": 0x9ca3af,
		"note": "Compuesto duro de serie. Patina fácil con lluvia o mucha potencia."
	},
	"tire_rain_sport": {
		"id": "tire_rain_sport",
		"name": "Neumático All-Weather Sport",
		"shortName": "Sport Lluvia",
		"category": "tires",
		"tier": 2,
		"price": 165,
		"shop": "chassis",
		"hpBonus": 0.0,
		"torqueBonus": 0.0,
		"dryGrip": 0.08,
		"wetGrip": 0.16,
		"brakeBonus": 0.06,
		"topSpeedBonus": 2.0,
		"weightDelta": -1.0,
		"nitroCap": 0.0,
		"legalityDelta": -2.0,
		"colorHex": 0x06b6d4,
		"note": "Canales profundos para evacuar agua. Gran agarre en noches lluviosas."
	},
	"tire_semislick": {
		"id": "tire_semislick",
		"name": "Semi-Slick Competición R-Compound",
		"shortName": "Semi-Slick Pro",
		"category": "tires",
		"tier": 3,
		"price": 260,
		"shop": "chassis",
		"hpBonus": 0.0,
		"torqueBonus": 0.0,
		"dryGrip": 0.19,
		"wetGrip": -0.05,
		"brakeBonus": 0.12,
		"topSpeedBonus": 6.0,
		"weightDelta": -2.0,
		"nitroCap": 0.0,
		"legalityDelta": -8.0,
		"colorHex": 0xf59e0b,
		"note": "Agarre brutal en pista seca. ¡Cuidado extremo si llueve!"
	},
	"susp_stock": {
		"id": "susp_stock",
		"name": "Amortiguadores Hidráulicos de Serie",
		"shortName": "Suspensión Serie",
		"category": "suspension",
		"tier": 1,
		"price": 0,
		"shop": "stock",
		"hpBonus": 0.0,
		"torqueBonus": 0.0,
		"dryGrip": 0.0,
		"wetGrip": 0.0,
		"brakeBonus": 0.0,
		"topSpeedBonus": 0.0,
		"weightDelta": 0.0,
		"nitroCap": 0.0,
		"legalityDelta": 0.0,
		"colorHex": 0x52525b,
		"note": "Cómoda en baches, blanda en curvas rápidas."
	},
	"susp_coilovers": {
		"id": "susp_coilovers",
		"name": "Coilovers Regulables Circuito",
		"shortName": "Coilovers Sport",
		"category": "suspension",
		"tier": 3,
		"price": 540,
		"shop": "chassis",
		"hpBonus": 0.0,
		"torqueBonus": 0.0,
		"dryGrip": 0.14,
		"wetGrip": 0.08,
		"brakeBonus": 0.05,
		"topSpeedBonus": 5.0,
		"weightDelta": -8.0,
		"nitroCap": 0.0,
		"legalityDelta": -10.0,
		"colorHex": 0xeab308,
		"note": "Baja el centro de gravedad y permite regular altura en el taller."
	},
	"brakes_stock": {
		"id": "brakes_stock",
		"name": "Discos Macizos de Serie",
		"shortName": "Frenos Serie",
		"category": "brakes",
		"tier": 1,
		"price": 0,
		"shop": "stock",
		"hpBonus": 0.0,
		"torqueBonus": 0.0,
		"dryGrip": 0.0,
		"wetGrip": 0.0,
		"brakeBonus": 0.0,
		"topSpeedBonus": 0.0,
		"weightDelta": 0.0,
		"nitroCap": 0.0,
		"legalityDelta": 0.0,
		"colorHex": 0x71717a,
		"note": "Frenada estándar de fábrica."
	},
	"brakes_brembo": {
		"id": "brakes_brembo",
		"name": "Pinzas 4 Pistones + Discos Perforados",
		"shortName": "Frenos 4-Pistones",
		"category": "brakes",
		"tier": 3,
		"price": 460,
		"shop": "chassis",
		"hpBonus": 0.0,
		"torqueBonus": 0.0,
		"dryGrip": 0.04,
		"wetGrip": 0.05,
		"brakeBonus": 0.45,
		"topSpeedBonus": 0.0,
		"weightDelta": -4.0,
		"nitroCap": 0.0,
		"legalityDelta": -5.0,
		"colorHex": 0xdc2626,
		"note": "Acorta la distancia de frenado antes de chicanas y cruces."
	},
	"aero_gt_wing": {
		"id": "aero_gt_wing",
		"name": "Alerón GT Fibra + Splitter",
		"shortName": "Kit Aero GT",
		"category": "aero",
		"tier": 4,
		"price": 620,
		"shop": "chassis",
		"hpBonus": 0.0,
		"torqueBonus": 0.0,
		"dryGrip": 0.18,
		"wetGrip": 0.14,
		"brakeBonus": 0.06,
		"topSpeedBonus": 8.0,
		"weightDelta": -5.0,
		"nitroCap": 0.0,
		"legalityDelta": -18.0,
		"colorHex": 0x18181b,
		"note": "Carga aerodinámica real en curvas de alta velocidad."
	}
}

const SLOT_CATEGORY_MAP: Dictionary = {
	"engine": "engine",
	"turbo": "turbo",
	"exhaust": "exhaust",
	"suspension": "suspension",
	"brakes": "brakes",
	"aero": "aero",
	"nitro": "nitro",
	"wheel_fl": "tires",
	"wheel_fr": "tires",
	"wheel_rl": "tires",
	"wheel_rr": "tires"
}

const SLOT_BOLTS_MAX: Dictionary = {
	"engine": 3,
	"turbo": 3,
	"exhaust": 2,
	"suspension": 2,
	"brakes": 2,
	"aero": 3,
	"nitro": 2,
	"wheel_fl": 4,
	"wheel_fr": 4,
	"wheel_rl": 4,
	"wheel_rr": 4
}

const SLOT_LABELS: Dictionary = {
	"engine": "Bloque / Admisión",
	"turbo": "Turbocompresor",
	"exhaust": "Sistema de Escape",
	"suspension": "Suspensión",
	"brakes": "Frenos",
	"aero": "Aerodinámica Trasera",
	"nitro": "Botella Nitro (Baúl)",
	"wheel_fl": "Rueda Del. Izq.",
	"wheel_fr": "Rueda Del. Der.",
	"wheel_rl": "Rueda Tras. Izq.",
	"wheel_rr": "Rueda Tras. Der."
}

const WORLD_LOCATIONS: Dictionary = {
	"introSpawn": {"x": 24.0, "z": 34.0, "label": "Callejón del Barrio"},
	"debtContact": {"x": 32.0, "z": 42.0, "label": "Nico (Deudor)"},
	"usedCarLot": {"x": 42.0, "z": 54.0, "label": "Lote de Usados"},
	"garage": {"x": -55.0, "z": -42.0, "label": "Tu Taller"},
	"tunerShop": {"x": -115.0, "z": 48.0, "label": "Tuner House (Motor/Turbo)"},
	"chassisShop": {"x": 78.0, "z": -85.0, "label": "Grip & Chassis (Cubiertas/Aero)"},
	"officialCircuit": {"x": 165.0, "z": 12.0, "label": "Autódromo Oficial Apex"},
	"portDistrict": {"x": -135.0, "z": -135.0, "label": "Puerto Clandestino"},
	"downtownCenter": {"x": -12.0, "z": 78.0, "label": "Centro Urbano"}
}

const DELIVERY_MISSIONS: Array = [
	{
		"id": "deliv_legal_1",
		"title": "Entrega Legal: Repuestos al Centro",
		"pickupLabel": "Lote de Usados",
		"dropoffLabel": "Café del Centro",
		"pickupX": 46.0,
		"pickupZ": 58.0,
		"dropoffX": -12.0,
		"dropoffZ": 78.0,
		"rewardMoney": 190,
		"rewardRep": 15,
		"timeLimitSec": 65.0,
		"earlyOnly": true
	},
	{
		"id": "deliv_legal_2",
		"title": "Entrega Legal: Aceite al Autódromo",
		"pickupLabel": "Grip & Chassis",
		"dropoffLabel": "Boxes del Autódromo",
		"pickupX": 72.0,
		"pickupZ": -76.0,
		"dropoffX": 156.0,
		"dropoffZ": 12.0,
		"rewardMoney": 260,
		"rewardRep": 25,
		"timeLimitSec": 75.0,
		"earlyOnly": true
	},
	{
		"id": "deliv_legal_3",
		"title": "Mensajería Urgente: Bujías al Taller",
		"pickupLabel": "Tuner House",
		"dropoffLabel": "Tu Taller",
		"pickupX": -108.0,
		"pickupZ": 44.0,
		"dropoffX": -52.0,
		"dropoffZ": -32.0,
		"rewardMoney": 230,
		"rewardRep": 20,
		"timeLimitSec": 70.0,
		"earlyOnly": true
	}
]

const RACES_CATALOG: Array = [
	{
		"id": "race_track_rookie",
		"name": "Copa Oficial Iniciación (Cat. D)",
		"kind": "official",
		"minRep": 0,
		"minClass": "D",
		"nightOnly": false,
		"dayPreferred": true,
		"laps": 2,
		"entryFee": 0,
		"rewardMoney": 380,
		"rewardRep": 35,
		"startX": 152.0,
		"startZ": 12.0,
		"startYaw": 0.0,
		"waypoints": [
			Vector2(152.0, 58.0),
			Vector2(185.0, 96.0),
			Vector2(245.0, 88.0),
			Vector2(252.0, 18.0),
			Vector2(222.0, -48.0),
			Vector2(170.0, -55.0),
			Vector2(152.0, -18.0),
			Vector2(152.0, 12.0)
		],
		"rivalNames": ["Lucas (Stock 84)", "Mati (Coupé D)"],
		"rivalPace": 0.72
	},
	{
		"id": "race_track_club",
		"name": "Trofeo Club Sport (Cat. C)",
		"kind": "official",
		"minRep": 40,
		"minClass": "C",
		"nightOnly": false,
		"dayPreferred": true,
		"laps": 2,
		"entryFee": 100,
		"rewardMoney": 720,
		"rewardRep": 55,
		"startX": 152.0,
		"startZ": 12.0,
		"startYaw": 0.0,
		"waypoints": [
			Vector2(152.0, 58.0),
			Vector2(185.0, 96.0),
			Vector2(245.0, 88.0),
			Vector2(252.0, 18.0),
			Vector2(222.0, -48.0),
			Vector2(170.0, -55.0),
			Vector2(152.0, -18.0),
			Vector2(152.0, 12.0)
		],
		"rivalNames": ["Valentín (Club C)", "Santi (Aspirado)"],
		"rivalPace": 0.86
	},
	{
		"id": "race_night_dock",
		"name": "Clandestina: Sprint del Puerto",
		"kind": "illegal",
		"minRep": 80,
		"minClass": "C",
		"nightOnly": true,
		"dayPreferred": false,
		"laps": 1,
		"entryFee": 200,
		"rewardMoney": 1150,
		"rewardRep": 85,
		"unlockPartId": "turbo_twinscroll",
		"startX": -120.0,
		"startZ": -120.0,
		"startYaw": PI * 0.5,
		"waypoints": [
			Vector2(-45.0, -120.0),
			Vector2(35.0, -120.0),
			Vector2(85.0, -72.0),
			Vector2(65.0, 25.0),
			Vector2(-12.0, 78.0),
			Vector2(-95.0, 62.0)
		],
		"rivalNames": ["Rocco \"Válvula\"", "Kira (Silvia)"],
		"rivalPace": 0.96
	},
	{
		"id": "race_night_apex_king",
		"name": "Clandestina: Rey de la Medianoche",
		"kind": "illegal",
		"minRep": 150,
		"minClass": "B",
		"nightOnly": true,
		"dayPreferred": false,
		"laps": 1,
		"entryFee": 350,
		"rewardMoney": 2200,
		"rewardRep": 140,
		"startX": -15.0,
		"startZ": 88.0,
		"startYaw": -PI * 0.5,
		"waypoints": [
			Vector2(-95.0, 88.0),
			Vector2(-145.0, 32.0),
			Vector2(-140.0, -65.0),
			Vector2(-95.0, -125.0),
			Vector2(40.0, -125.0),
			Vector2(92.0, -45.0),
			Vector2(45.0, 58.0),
			Vector2(-15.0, 88.0)
		],
		"rivalNames": ["Dante (Blacklist)", "Vega (Twin-Turbo)"],
		"rivalPace": 1.08
	}
]

const PAINT_COLORS: Array = [
	{"name": "Gris Imprimación", "hex": "#7f8c8d"},
	{"name": "Blanco Puro", "hex": "#e2e8f0"},
	{"name": "Obsidiana", "hex": "#18181b"},
	{"name": "Rojo Corsa", "hex": "#dc2626"},
	{"name": "Ámbar Nocturno", "hex": "#d97706"},
	{"name": "Azul Cobalto", "hex": "#2563eb"},
	{"name": "Verde British", "hex": "#15803d"},
	{"name": "Cian Eléctrico", "hex": "#0891b2"}
]

const HIGHWAY_GATES: Array = [
	{"id": "garage", "label": "Autopista Norte · Acceso Taller", "short": "Tu Taller", "x": -55.0, "z": -148.0, "entryX": -55.0, "entryZ": -136.0, "entryYaw": 0.0, "t": 0.08},
	{"id": "circuit", "label": "Autopista Sur · Acceso Autódromo", "short": "Autódromo Oficial Apex", "x": 115.0, "z": 128.0, "entryX": 115.0, "entryZ": 112.0, "entryYaw": PI, "t": 0.36},
	{"id": "shops", "label": "Autopista Oeste · Acceso Tiendas", "short": "Distrito de Tiendas", "x": -170.0, "z": 32.0, "entryX": -152.0, "entryZ": 32.0, "entryYaw": PI * 0.5, "t": 0.72},
	{"id": "port", "label": "Autopista Puerto · Acceso Clandestino", "short": "Puerto Clandestino", "x": -170.0, "z": -120.0, "entryX": -150.0, "entryZ": -120.0, "entryYaw": PI * 0.5, "t": 0.94}
]

func color_from_rgb_int(c: int) -> Color:
	var r: float = float((c >> 16) & 0xFF) / 255.0
	var g: float = float((c >> 8) & 0xFF) / 255.0
	var b: float = float(c & 0xFF) / 255.0
	return Color(r, g, b, 1.0)

func create_starter_car_state(spec_id: String = "coupe_84") -> Dictionary:
	var spec := get_car_spec(spec_id)
	return {
		"owned": false,
		"specId": spec.car_id,
		"x": 42.0,
		"y": 0.0,
		"z": 48.0,
		"yaw": PI * 0.75,
		"paintColor": "#" + spec.default_paint.to_html(false),
		"hoodOpen": false,
		"trunkOpen": false,
		"jacked": false,
		"slots": {
			"engine": {"partId": "engine_stock", "boltsTight": 3, "boltsMax": 3},
			"turbo": {"partId": "", "boltsTight": 0, "boltsMax": 3},
			"exhaust": {"partId": "exhaust_stock", "boltsTight": 2, "boltsMax": 2},
			"suspension": {"partId": "susp_stock", "boltsTight": 2, "boltsMax": 2},
			"brakes": {"partId": "brakes_stock", "boltsTight": 2, "boltsMax": 2},
			"aero": {"partId": "", "boltsTight": 0, "boltsMax": 3},
			"nitro": {"partId": "", "boltsTight": 0, "boltsMax": 2},
			"wheel_fl": {"partId": "tire_stock", "boltsTight": 4, "boltsMax": 4},
			"wheel_fr": {"partId": "tire_stock", "boltsTight": 4, "boltsMax": 4},
			"wheel_rl": {"partId": "tire_stock", "boltsTight": 4, "boltsMax": 4},
			"wheel_rr": {"partId": "tire_stock", "boltsTight": 4, "boltsMax": 4}
		},
		"trunkParts": [],
		"garageShelfParts": [],
		"calibration": {
			"turboPsi": 1.0,
			"rideHeightMm": 0.0,
			"gearRatioBias": 0.0
		},
		"nitroCharge": 0.0
	}

func compute_car_performance(car: Dictionary, weather: String, road_wetness01: float) -> Dictionary:
	var spec := get_car_spec(str(car.get("specId", "coupe_84")))

	var hp: float = spec.base_hp
	var torque: float = spec.base_torque
	var top_speed_kmh: float = spec.base_top_speed_kmh
	var dry_grip: float = spec.base_dry_grip
	var wet_grip: float = spec.base_wet_grip
	var brake_power: float = spec.base_brake_power
	var weight_kg: float = spec.base_weight_kg
	var nitro_capacity: float = 0.0
	var legality_score: float = 100.0
	var has_turbo: bool = false
	var has_aero: bool = false
	var loose_bolts_count: int = 0
	var drivable_issues: Array = []

	var wheel_keys: Array = ["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"]
	var missing_wheels: int = 0
	var slots: Dictionary = car.get("slots", {})

	for key in slots.keys():
		var slot: Dictionary = slots[key]
		var pid: String = str(slot.get("partId", ""))
		if pid == "":
			if wheel_keys.has(key):
				missing_wheels += 1
			if key == "engine":
				drivable_issues.append("Falta el motor")
			continue

		if not PARTS_CATALOG.has(pid):
			continue
		var pspec: Dictionary = PARTS_CATALOG[pid]

		var bolts_tight: int = int(slot.get("boltsTight", 0))
		var bolts_max: int = int(slot.get("boltsMax", 1))
		if bolts_tight < bolts_max:
			var missing: int = bolts_max - bolts_tight
			loose_bolts_count += missing
			drivable_issues.append("%s sin apretar (%d/%d)" % [SLOT_LABELS.get(key, key), bolts_tight, bolts_max])

		var factor: float = 0.25 if wheel_keys.has(key) else 1.0
		hp += float(pspec["hpBonus"]) * factor
		torque += float(pspec["torqueBonus"]) * factor
		top_speed_kmh += float(pspec["topSpeedBonus"]) * factor
		dry_grip += float(pspec["dryGrip"]) * factor
		wet_grip += float(pspec["wetGrip"]) * factor
		brake_power += float(pspec["brakeBonus"]) * factor
		weight_kg += float(pspec["weightDelta"]) * factor
		nitro_capacity += float(pspec["nitroCap"]) * factor
		legality_score += float(pspec["legalityDelta"]) * factor

		if key == "turbo":
			has_turbo = true
		if key == "aero":
			has_aero = true

	if missing_wheels > 0:
		drivable_issues.push_front("Faltan %d rueda(s)" % missing_wheels)
	if bool(car.get("jacked", false)):
		drivable_issues.append("Auto levantado en el gato hidráulico")

	var cal: Dictionary = car.get("calibration", {})
	var turbo_psi: float = float(cal.get("turboPsi", 1.0))
	var ride_height_mm: float = float(cal.get("rideHeightMm", 0.0))
	var gear_bias: float = float(cal.get("gearRatioBias", 0.0))

	if has_turbo:
		var psi_boost: float = (turbo_psi - 1.0) * 38.0
		hp += psi_boost
		torque += psi_boost * 1.1
		legality_score -= maxf(0.0, (turbo_psi - 1.0) * 12.0)

	var height_grip_bonus: float = maxf(0.0, -ride_height_mm) * 0.0025
	dry_grip += height_grip_bonus
	top_speed_kmh += gear_bias * 14.0
	var accel_gear_factor: float = 1.0 - gear_bias * 0.14

	# Drivetrain influences wet traction & launch stability
	var dt_wet_bonus: float = 0.10 if spec.drivetrain == 2 else (0.04 if spec.drivetrain == 0 else 0.0)
	var rain_penalty: float = 0.12 if weather == "storm" else (0.06 if weather == "rain" else 0.0)
	var effective_grip: float = dry_grip * (1.0 - road_wetness01) + (wet_grip + dt_wet_bonus - rain_penalty) * road_wetness01

	legality_score = clampf(roundf(legality_score), 0.0, 100.0)
	var driving_profile: String = "reckless" if (legality_score < 65.0 or hp >= 185.0) else "safe"

	var power_ratio: float = (hp / (maxf(500.0, weight_kg) / 1000.0)) * accel_gear_factor
	var accel_power: float = maxf(0.55, power_ratio / 105.0)

	var car_class: String = "D"
	if hp >= 310.0:
		car_class = "S"
	elif hp >= 235.0:
		car_class = "A"
	elif hp >= 175.0:
		car_class = "B"
	elif hp >= 132.0:
		car_class = "C"

	return {
		"specId": spec.car_id,
		"displayName": spec.display_name,
		"drivetrain": spec.drivetrain,
		"drivetrainLabel": spec.get_drivetrain_label(),
		"wheelbaseM": spec.wheelbase_m,
		"trackWidthM": spec.track_width_m,
		"frontWeightBias": spec.front_weight_bias,
		"hp": int(roundf(hp)),
		"torque": int(roundf(torque)),
		"topSpeedKmh": int(roundf(top_speed_kmh)),
		"accelPower": accel_power,
		"dryGrip": snappedf(dry_grip, 0.01),
		"wetGrip": snappedf(wet_grip, 0.01),
		"effectiveGrip": snappedf(maxf(0.45, effective_grip), 0.01),
		"brakePower": snappedf(brake_power, 0.01),
		"weightKg": int(roundf(weight_kg)),
		"nitroCapacity": int(roundf(nitro_capacity)),
		"hasTurbo": has_turbo,
		"hasAero": has_aero,
		"legalityScore": int(legality_score),
		"drivingProfile": driving_profile,
		"carClass": car_class,
		"drivableIssues": drivable_issues,
		"looseBoltsCount": loose_bolts_count
	}
