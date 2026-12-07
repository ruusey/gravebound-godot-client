class_name FxDustBurst
extends RefCounted

## DUST_BURST (72): sand and grit kicked up off the ground. Fourteen tan
## puffs billow outward to just past the radius on an ease-out, a low dust
## ring rolls ahead of them, and grit flecks spray out and drop. Everything
## thins as it spreads.
##
## In the 2.5D view (FxStanding) the rolling ring and a thin haze lie on the
## floor, and the puffs stand as a low cloud billowing out across the
## billboard and up off the ground, the grit thrown up out of it on arcs.

const SAND := Color("c8a46a")
const DUST := Color("e0c890")
const SHADOW := Color("7a6040")
const PUFFS := 14
const GRIT := 18


static func spread(progress: float) -> float:
	return 1.0 - pow(1.0 - progress, 3.0)


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = maxf(fx["radius"], 16.0)
	_ring(canvas, at, radius, progress)
	_dust(canvas, fx, at, radius, progress, elapsed_ms, false)


## The 2.5D view's halves of draw (FxStanding): the ring rolling out ahead of
## the dust and a thin haze settling under it lie on the floor...
static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = maxf(fx["radius"], 16.0)
	CircleStamp.disc(canvas, at, radius * (0.3 + 0.85 * spread(progress)), Color(SAND, (1.0 - progress) * 0.2))
	_ring(canvas, at, radius, progress)


## ...and the dust stands: the puffs spread across the billboard by their
## sideways place in the burst and sit on the ground line, rising as they
## spread, and the grit is thrown up out of them and falls back.
static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	_dust(canvas, fx, fx["pos"], maxf(fx["radius"], 16.0), progress, elapsed_ms, true)


## How far the standing half reaches: (half its width, its height), the
## widest puff and the highest grit.
static func standing_size(fx: Dictionary) -> Vector2:
	var radius: float = maxf(fx["radius"], 16.0)
	return Vector2(radius * 1.6 + 4.0, radius * 1.4 + 8.0)


static func _ring(canvas: CanvasItem, at: Vector2, radius: float, progress: float) -> void:
	var alpha := 1.0 - progress
	Fx.ring(canvas, at, radius * (0.3 + 0.85 * spread(progress)), 8.0 * alpha + 1.0, Color(SHADOW, alpha * 0.5))


## The puffs and the grit round `at`. Flat, they spread over the floor and
## the grit drops down the screen; `standing`, only their sideways spread is
## kept, the puffs sitting on the ground line and lifting as they spread,
## some piled higher than others, and
## the grit thrown up on arcs.
static func _dust(canvas: CanvasItem, fx: Dictionary, at: Vector2, radius: float, progress: float,
		elapsed_ms: int, standing: bool) -> void:
	var alpha := 1.0 - progress
	var out := spread(progress)
	for i in PUFFS:
		var angle := i * TAU / PUFFS + sin(i * 1.7) * 0.3 + elapsed_ms * 0.0005
		var offset := Fx.polar(Vector2.ZERO, angle, radius * (0.15 + 0.8 * out) * (0.8 + 0.2 * sin(i * 3.1)))
		var size := radius * (0.22 + 0.25 * out)
		var centre := at + offset
		if standing:
			var pile := radius * 0.3 * out * fposmod(i * 0.618, 1.0)
			centre = at + Vector2(offset.x, -size * 0.6 - radius * 0.25 * out - pile)
		CircleStamp.disc(canvas, centre, size, Color(SAND, alpha * 0.35))
		CircleStamp.disc(canvas, centre, size * 0.6, Color(DUST, alpha * 0.4))
	var rng := Fx.rng_for(fx, 0)
	for i in GRIT:
		var angle := rng.randf() * TAU
		var reach := radius * (0.2 + out * rng.randf_range(0.8, 1.3))
		var spot := Fx.polar(at, angle, reach) + Vector2(0.0, progress * progress * 18.0 * Fx.S)
		if standing:
			var height := radius * (0.4 + 0.5 * fposmod(i * 0.618, 1.0)) * 4.0 * progress * (1.0 - progress)
			spot = at + Vector2(cos(angle) * reach, -height - 2.0)
		Fx.dot(canvas, spot, 2.0, Color(SHADOW, alpha * 0.9))
