extends Node

const WEATHER_LABELS: Dictionary = {
	"clear": "Despejado",
	"cloudy": "Nublado",
	"rain": "Lluvia",
	"storm": "Tormenta",
	"fog": "Neblina"
}

func get_weather_for_block(block_index: int) -> Dictionary:
	if block_index <= 6:
		return {"condition": "clear", "rainIntensity": 0.0, "tempC": 21}

	var raw_val: float = absf(sin(float(block_index) * 12.9898 + 78.233) * 43758.5453)
	var seed_val: float = raw_val - floorf(raw_val)
	var hour_of_day: int = (block_index * 2) % 24

	var condition: String = "clear"
	var rain_intensity: float = 0.0

	if seed_val < 0.44:
		condition = "clear"
		rain_intensity = 0.0
	elif seed_val < 0.65:
		condition = "cloudy"
		rain_intensity = 0.0
	elif seed_val < 0.83:
		condition = "rain"
		rain_intensity = 0.52
	elif seed_val < 0.93:
		condition = "storm"
		rain_intensity = 0.92
	else:
		condition = "fog" if (hour_of_day >= 3 and hour_of_day <= 8) else "cloudy"
		rain_intensity = 0.0

	var base_temp: int = 24 if (hour_of_day >= 11 and hour_of_day <= 17) else (14 if (hour_of_day >= 21 or hour_of_day <= 6) else 18)
	var temp_offset: int = -3 if (condition == "rain" or condition == "storm") else (1 if condition == "clear" else -1)

	return {
		"condition": condition,
		"rainIntensity": rain_intensity,
		"tempC": base_temp + temp_offset
	}

func evaluate_weather_at(world_minutes: float, smoothed_wetness: float) -> Dictionary:
	var day_number: int = int(floorf(world_minutes / 1440.0)) + 1
	var minute_in_day: float = fposmod(world_minutes, 1440.0)
	var hour_float: float = minute_in_day / 60.0
	var hh: int = int(floorf(hour_float))
	var mm: int = int(floorf(fmod(minute_in_day, 60.0)))
	var clock_text: String = "%02d:%02d" % [hh, mm]

	var sun_angle: float = ((hour_float - 6.0) / 24.0) * TAU
	var sun_elevation: float = sin(sun_angle)
	var is_night: bool = hour_float >= 20.0 or hour_float < 6.0
	var is_dusk_or_dawn: bool = (hour_float >= 5.5 and hour_float < 7.5) or (hour_float >= 18.0 and hour_float < 20.5)

	var block_index: int = int(floorf(world_minutes / 120.0))
	var current_block: Dictionary = get_weather_for_block(block_index)
	var cond: String = str(current_block["condition"])

	return {
		"dayNumber": day_number,
		"hourFloat": hour_float,
		"clockText": clock_text,
		"isNight": is_night,
		"isDuskOrDawn": is_dusk_or_dawn,
		"condition": cond,
		"label": WEATHER_LABELS.get(cond, cond),
		"rainIntensity": float(current_block["rainIntensity"]),
		"roadWetness": smoothed_wetness,
		"sunElevation": sun_elevation
	}

func build_exact_forecast(world_minutes: float) -> Array:
	var start_block: int = int(floorf(world_minutes / 120.0))
	var blocks: Array = []
	var first_block: Dictionary = get_weather_for_block(start_block)
	var simulated_wetness: float = 0.6 if float(first_block["rainIntensity"]) > 0.0 else 0.05

	for i in range(6):
		var b_idx: int = start_block + i
		var data: Dictionary = get_weather_for_block(b_idx)
		var rain: float = float(data["rainIntensity"])
		if rain > 0.0:
			simulated_wetness = minf(1.0, simulated_wetness + rain * 0.65)
		else:
			simulated_wetness = maxf(0.0, simulated_wetness - 0.35)

		var block_start_hour: int = (b_idx * 2) % 24
		var hour_label: String = "%02d:00" % block_start_hour
		var cond: String = str(data["condition"])
		var grip_advice: String = "Asfalto seco · Ideal Semi-Slick"
		if simulated_wetness > 0.55:
			grip_advice = "Asfalto mojado · Recomendado Sport Lluvia"
		elif simulated_wetness > 0.2:
			grip_advice = "Húmedo · Precaución en curvas"
		elif cond == "fog":
			grip_advice = "Visibilidad reducida · Usar faros"

		blocks.append({
			"hourLabel": hour_label,
			"worldHour": block_start_hour,
			"condition": cond,
			"label": WEATHER_LABELS.get(cond, cond),
			"rainIntensity": int(roundf(rain * 100.0)),
			"wetness": int(roundf(simulated_wetness * 100.0)),
			"tempC": int(data["tempC"]),
			"gripAdvice": grip_advice
		})

	return blocks
