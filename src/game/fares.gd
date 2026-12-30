class_name Fares
extends RefCounted
## Mumbai meter fares (revised 1 Sep 2026): the minimum fare covers the
## first 1.5 km, then a rate per km; +25% from midnight to 5 am. The game
## map is half scale, so a game metre is two real metres on the meter.

const REAL_PER_GAME_M := 2.0
const BASE_KM := 1.5
const RATES := {                  ## kind -> [minimum fare, per km after BASE_KM]
	"auto": [27.0, 18.22],
	"taxi": [33.0, 21.90],
	"bike_taxi": [15.0, 10.27],   ## ZipZap Pillion: flat start then per km, no minimum distance
}
const NIGHT := 1.25


static func real_km(game_m: float) -> float:
	return game_m * REAL_PER_GAME_M / 1000.0


## Fare in whole rupees for `km` real kilometres. `hour` -1 = daytime.
static func meter(kind: String, km: float, hour := -1) -> int:
	var r: Array = RATES.get(kind, RATES.taxi)
	var base_km := 0.0 if kind == "bike_taxi" else BASE_KM
	var f: float = r[0] + maxf(0.0, km - base_km) * r[1]
	if hour >= 0 and hour < 5:
		f *= NIGHT
	return int(roundf(f))


static func for_game_m(kind: String, game_m: float, hour := -1) -> int:
	return meter(kind, real_km(game_m), hour)
