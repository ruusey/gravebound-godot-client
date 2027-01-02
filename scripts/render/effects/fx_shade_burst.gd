class_name FxShadeBurst
extends RefCounted

## SHADE_BURST (127): the dead let go of something. Cold light spills out to `radius`,
## a ragged ring of mist rolls after it, and gaunt skulls tear free and climb,
## trailing smoke. Ghost-green, or shades of the server's colour. A small one is drawn with
## less in it: a whole horde can let go at once.

const WISPS := Vector2(3, 9)
const MIST := Vector2(7, 20)
const TAIL := 6
const FULL_RADIUS := 150.0
const GHOST := [Color("70dca4"), Color("bdf8ce"), Color("f4fff2"), Color("1d5c58")]


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, elapsed_ms: int) -> void:
	ground(canvas, fx, progress, colour, elapsed_ms)
	raised(canvas, fx, progress, colour, elapsed_ms)


static func standing_size(fx: Dictionary) -> Vector2:
	var radius := _reach(fx)
	return Vector2(radius * 1.2, radius * 1.7)


static func _reach(fx: Dictionary) -> float:
	return clampf(fx["radius"], 18.0, 260.0)


## How many of something a burst this size gets, between the least and the most.
static func _share(fx: Dictionary, few_to_many: Vector2) -> int:
	return roundi(lerpf(few_to_many.x, few_to_many.y, minf(1.0, _reach(fx) / FULL_RADIUS)))


static func _tones(fx: Dictionary) -> Array:
	if not FxGeneric.custom(fx):
		return GHOST
	var base := FxGeneric.colour_of(fx)
	return [base, FxGeneric.lighter(base, 0.45), FxGeneric.lighter(base, 0.85), Color(base.darkened(0.55), base.a)]


static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius := _reach(fx)
	var tones := _tones(fx)
	var out := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.45))
	var fade := 1.0 - FxKit.phase(progress, 0.3, 0.85)
	CircleStamp.disc(canvas, at, radius * out, Fx.fade(tones[3], 0.34 * fade))
	CircleStamp.disc(canvas, at, radius * 0.5 * out, Fx.fade(tones[0], 0.24 * fade))
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx) + 11)
	var mist := _share(fx, MIST)
	for i in mist:
		var angle := TAU * (i + rng.randf_range(-0.4, 0.4)) / mist
		var root := Fx.polar(at, angle + progress * 0.4, radius * out * rng.randf_range(0.35, 0.6))
		var tip := Fx.polar(at, angle + progress * 0.4 + 0.25, radius * out * rng.randf_range(0.85, 1.05))
		FxKit.taper(canvas, root, tip, radius * 0.13, 0.0, Fx.fade(tones[i % 2], 0.24 * fade))
	Fx.ring(canvas, at, radius * out, 2.5, Fx.fade(tones[1], 0.7 * fade), 44 if radius > 60.0 else 22)


static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius := _reach(fx)
	var tones := _tones(fx)
	var size := clampf(radius * 0.085, 3.5, 9.0)
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	var wisps := _share(fx, WISPS)
	for i in wisps:
		var start := rng.randf() * 0.3
		var side := (i + 0.5) / wisps * 2.0 - 1.0 + rng.randf_range(-0.1, 0.1)
		var climb := radius * rng.randf_range(0.9, 1.6) * (1.1 - absf(side) * 0.4)
		var swing := rng.randf() * TAU
		var t := FxKit.phase(progress, start, 0.75 + rng.randf() * 0.25)
		if t <= 0.0 or t >= 1.0:
			continue
		var fade := FxKit.phase(t, 0.0, 0.12) * (1.0 - FxKit.phase(t, 0.55, 1.0))
		var spine := PackedVector2Array()
		for step in TAIL:
			var back := maxf(0.0, t - step * 0.055)
			spine.append(at + Vector2(radius * side * (0.55 + back * 0.5) + sin(back * 7.0 + swing) * radius * 0.07,
				-climb * FxKit.ease_out(back)))
		for step in TAIL - 1:
			var thin := 1.0 - step / float(TAIL - 1)
			FxKit.taper(canvas, spine[step], spine[step + 1], size * 1.5 * thin, size * 1.5 * maxf(0.0, thin - 1.0 / (TAIL - 1)),
				Fx.fade(tones[0], fade * 0.75 * thin))
		_skull(canvas, spine[0], size, fade, tones)


## A long skull with its jaw hanging open.
static func _skull(canvas: CanvasItem, at: Vector2, size: float, fade: float, tones: Array) -> void:
	var bone := Fx.fade(tones[2], fade)
	var dark := Color(0.03, 0.05, 0.09, fade)
	var s := size * 0.62
	Fx.polygon(canvas, [at + Vector2(-s, -s * 0.7), at + Vector2(-s * 0.5, -s * 1.5), at + Vector2(s * 0.5, -s * 1.5),
		at + Vector2(s, -s * 0.7), at + Vector2(s * 0.8, s * 0.3), at + Vector2(s * 0.45, s * 1.7),
		at + Vector2(-s * 0.45, s * 1.7), at + Vector2(-s * 0.8, s * 0.3)], bone)
	for eye: float in [-1.0, 1.0]:
		Fx.polygon(canvas, [at + Vector2(eye * s * 0.12, -s * 0.15), at + Vector2(eye * s * 0.72, -s * 0.65),
			at + Vector2(eye * s * 0.66, s * 0.1)], dark)
	Fx.polygon(canvas, [at + Vector2(-s * 0.32, s * 0.55), at + Vector2(s * 0.32, s * 0.55), at + Vector2(0.0, s * 1.5)], dark)
