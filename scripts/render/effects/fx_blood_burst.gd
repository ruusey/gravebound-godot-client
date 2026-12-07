class_name FxBloodBurst
extends RefCounted

## BLOOD_BURST (114): a swollen body bursting in a spray of blood at `pos`,
## filling `radius`. A dark red flash and shockwave ring, gouts of blood thrown
## out that arc and fall, and splats left on the ground that fade away.
##
## In the 2.5D view (FxStanding) the splats and the shockwave rings lie on the
## floor, and the flash, the mist and the gouts stand: they burst from the
## body's middle and the gouts arc out across the billboard and fall to the
## ground, where the splats are.

const BLOOD := Color("c8102e")
const DARK := Color("5a0010")
const BRIGHT := Color("ff4a5a")
const GOUTS := 14
const SPLATS := 9


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var tint := _tint(fx, colour)
	var radius := _radius(fx)
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	# Splats land first so the rest draws over them.
	_splats(canvas, at, radius, progress, tint, rng)
	_burst(canvas, at, radius, progress, tint)
	_rings(canvas, at, radius, progress, tint)
	_gouts(canvas, at, radius, progress, tint, rng, false)


## The 2.5D view's halves of draw (FxStanding): the splats and the
## shockwave rings lie on the floor...
static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var tint := _tint(fx, colour)
	var radius := _radius(fx)
	_splats(canvas, at, radius, progress, tint, FxKit.rng_seeded(FxKit.seed_of(fx)))
	_rings(canvas, at, radius, progress, tint)


## ...and the flash and the mist burst at the body's middle, with the gouts
## thrown out of it across the billboard and falling to the ground line. The
## splats' rolls are spent first so each gout keeps its flat-view scatter.
static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var tint := _tint(fx, colour)
	var radius := _radius(fx)
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	for _k in SPLATS * 3:
		rng.randf()
	_burst(canvas, at - Vector2(0.0, FxStanding.BODY_MID), radius, progress, tint)
	_gouts(canvas, at, radius, progress, tint, rng, true)


## How far the standing half reaches: (half its width, its height), the
## mist at its widest round the body's middle.
static func standing_size(fx: Dictionary) -> Vector2:
	var radius := _radius(fx)
	return Vector2(radius * 2.0 + 4.0, FxStanding.BODY_MID + radius * 2.0 + 4.0)


static func _tint(fx: Dictionary, colour: Color) -> Color:
	return colour if int(fx.get("color", 0)) != 0 else BLOOD


static func _radius(fx: Dictionary) -> float:
	return clampf(fx["radius"], 16.0, 160.0)


## The splats left on the ground, each growing in on its own beat and fading
## with the rest.
static func _splats(canvas: CanvasItem, at: Vector2, radius: float, progress: float, tint: Color,
		rng: RandomNumberGenerator) -> void:
	var fade := 1.0 - FxKit.phase(progress, 0.55, 1.0)
	for i in SPLATS:
		var angle := rng.randf() * TAU
		var spot := Fx.polar(at, angle, radius * rng.randf_range(0.25, 0.95))
		var grown := FxKit.ease_out(FxKit.phase(progress, 0.1 + 0.02 * i, 0.4 + 0.02 * i))
		var size := radius * rng.randf_range(0.1, 0.22) * grown
		Fx.dot(canvas, spot, size * 2.0, Color(DARK, 0.85 * fade))
		Fx.dot(canvas, spot + Vector2(-0.25, -0.3) * size, size * 0.9, Color(tint, 0.7 * fade))


## The bright flash of the burst and the mist of blood spreading off it.
static func _burst(canvas: CanvasItem, at: Vector2, radius: float, progress: float, tint: Color) -> void:
	var flash := 1.0 - FxKit.ease_out(FxKit.phase(progress, 0.0, 0.25))
	Fx.dot(canvas, at, radius * (0.7 + 0.8 * (1.0 - flash)), Color(BRIGHT, 0.75 * flash))
	var mist := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.6))
	Fx.dot(canvas, at, radius * 2.0 * (0.4 + 0.6 * mist), Color(tint, 0.28 * (1.0 - mist)))


## The shockwave: a ring of blood and a darker one inside it.
static func _rings(canvas: CanvasItem, at: Vector2, radius: float, progress: float, tint: Color) -> void:
	var wave := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.6))
	Fx.ring(canvas, at, radius * (0.2 + 0.85 * wave), 6.0 * (1.0 - wave) + 1.5, Color(tint, 0.9 * (1.0 - wave)))
	Fx.ring(canvas, at, radius * (0.1 + 0.6 * wave), 3.0, Color(DARK, 0.6 * (1.0 - wave)))


## Gouts thrown out and dropping. Flat, they fly over the floor and drop down
## the screen, as if thrown up and falling back; `standing`, they keep only
## their sideways reach, thrown up from the body's middle and falling to the
## ground line by the end of their flight.
static func _gouts(canvas: CanvasItem, at: Vector2, radius: float, progress: float, tint: Color,
		rng: RandomNumberGenerator, standing: bool) -> void:
	var flight := FxKit.phase(progress, 0.0, 0.7)
	for i in GOUTS:
		var angle := rng.randf() * TAU
		var reach := radius * rng.randf_range(0.6, 1.25)
		var out := FxKit.ease_out(flight) * reach
		var drop := Vector2(0.0, radius * 0.35 * flight * flight)
		var head := Fx.polar(at, angle, out) + drop
		var tail := Fx.polar(at, angle, out * 0.7) + drop * 0.6
		if standing:
			var throw := radius * (0.8 + 1.2 * fposmod(i * 0.618, 1.0))
			head = at + Vector2(cos(angle) * out, -_height(throw, flight))
			tail = at + Vector2(cos(angle) * out * 0.7, -_height(throw, flight * 0.75))
		var alpha := 1.0 - FxKit.phase(flight, 0.6, 1.0)
		Fx.line(canvas, tail, head, 6.0, Color(tint, alpha))
		Fx.dot(canvas, head, 5.0, Color(BRIGHT, alpha))


## A standing gout's height `flight` of the way through its arc: from the
## body's middle, up by as much as a quarter of `throw`, down to the floor.
static func _height(throw: float, flight: float) -> float:
	return FxStanding.BODY_MID * (1.0 - flight) + throw * flight * (1.0 - flight)
