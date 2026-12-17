class_name ExposureCurve
extends RefCounted

## How quickly a speed tile's effect builds while the player stands on it, and
## fades once they step off: tiles.json data.exposureCurve. A tile with a curve
## starts at no effect and reaches its full slowFactor after the ramp; off it, the
## built-up exposure drains over the decay. Counted in whole movement ticks.
##
## Mirror of the server's ExposureCurve enum: add a curve on both sides.

## name -> [rampMs, decayMs]
const CURVES := {
	"SLOW": [4000, 2000],
	"MEDIUM": [2500, 1250],
	"FAST": [1200, 600],
}


## Ticks on the tile to reach its full effect; 0 for an unknown curve name.
static func ramp_ticks(curve: String) -> int:
	if not CURVES.has(curve):
		return 0
	return maxi(1, _round(CURVES[curve][0] * GameConstants.TICK_RATE / 1000.0))


## Ticks of exposure lost per tick off the tile: a full meter empties over decayMs.
static func drain_per_tick(curve: String) -> int:
	if not CURVES.has(curve):
		return 0
	var decay_ticks := maxi(1, _round(CURVES[curve][1] * GameConstants.TICK_RATE / 1000.0))
	return maxi(1, _round(float(ramp_ticks(curve)) / decay_ticks))


## How much of the tile's full effect applies after `ticks` on it, 0 to 1.
static func strength_at(curve: String, ticks: int) -> float:
	var ramp := ramp_ticks(curve)
	if ramp <= 0:
		return 1.0
	return clampf(float(ticks) / ramp, 0.0, 1.0)


## Java's Math.round: half rounds up.
static func _round(value: float) -> int:
	return floori(value + 0.5)
