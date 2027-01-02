class_name FxPyreGeyser
extends RefCounted

## PYRE_GEYSER (129): the river of fire breaks through the floor. The ground splits and
## glows out to `radius`, a column of flame stands up out of it and sinks again, and embers
## go on climbing. Firelight, or shades of the server's colour.

const TONGUES := 9
const CRACKS := 9
const EMBERS := 22
const FLAME := [Color("f0702c"), Color("ffc058"), Color("fff2b8"), Color("7a2416")]


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, elapsed_ms: int) -> void:
	ground(canvas, fx, progress, colour, elapsed_ms)
	raised(canvas, fx, progress, colour, elapsed_ms)


static func standing_size(fx: Dictionary) -> Vector2:
	var radius := _reach(fx)
	return Vector2(radius * 1.15, _height(radius) * 1.35)


static func _reach(fx: Dictionary) -> float:
	return clampf(fx["radius"], 20.0, 240.0)


static func _height(radius: float) -> float:
	return radius * 1.3 + 50.0


static func _tones(fx: Dictionary) -> Array:
	if not FxGeneric.custom(fx):
		return FLAME
	var base := FxGeneric.colour_of(fx)
	return [base, FxGeneric.lighter(base, 0.4), FxGeneric.lighter(base, 0.8), Color(base.darkened(0.6), base.a)]


static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius := _reach(fx)
	var tones := _tones(fx)
	var heat := FxKit.pulse(progress, 0.0, 0.12, 0.85)
	CircleStamp.disc(canvas, at, radius, Fx.fade(tones[3], 0.42 * heat))
	CircleStamp.disc(canvas, at, radius * 0.6, Fx.fade(tones[0], 0.4 * heat))
	CircleStamp.disc(canvas, at, radius * 0.3, Fx.fade(tones[1], 0.55 * heat))
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx) + 5)
	var open := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.15))
	var cooling := 1.0 - FxKit.phase(progress, 0.45, 1.0)
	for i in CRACKS:
		var angle := TAU * (i + rng.randf_range(-0.25, 0.25)) / CRACKS
		var bend := rng.randf_range(-0.35, 0.35)
		var knee := Fx.polar(at, angle, radius * 0.42 * open)
		var tip := Fx.polar(knee, angle + bend * 2.0, radius * rng.randf_range(0.2, 0.5) * open)
		FxKit.taper(canvas, at, knee, 4.5, 3.0, Fx.fade(tones[1], cooling))
		FxKit.taper(canvas, knee, tip, 3.0, 0.0, Fx.fade(tones[0], cooling))
	Fx.ring(canvas, at, radius * open, 3.0, Fx.fade(tones[1], 0.8 * (1.0 - FxKit.phase(progress, 0.1, 0.4))), 44)


static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius := _reach(fx)
	var tones := _tones(fx)
	var tall := _height(radius) * FxKit.ease_out(FxKit.phase(progress, 0.0, 0.16)) * (1.0 - FxKit.ease_in(FxKit.phase(progress, 0.35, 0.8)))
	var fade := 1.0 - FxKit.phase(progress, 0.55, 0.82)
	if tall > 2.0:
		for layer in 3:
			var wide: float = radius * [0.5, 0.34, 0.16][layer]
			var high: float = tall * [1.0, 0.82, 0.6][layer]
			for i in TONGUES - layer * 2:
				var across := (i + 0.5) / (TONGUES - layer * 2) * 2.0 - 1.0
				var lick := 0.75 + 0.25 * sin(elapsed_ms * 0.018 + i * 2.1 + layer)
				var foot := at + Vector2(across * wide, absf(across) * -radius * 0.05)
				var tip := at + Vector2(across * wide * 0.45 + sin(elapsed_ms * 0.011 + i * 1.7) * radius * 0.08,
					-high * (1.0 - across * across * 0.45) * lick)
				FxKit.taper(canvas, foot, tip, wide * 0.62, 0.0, Fx.fade(tones[layer], fade * [0.75, 0.85, 0.95][layer]))
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	for i in EMBERS:
		var t := FxKit.phase(progress, rng.randf() * 0.25, 0.6 + rng.randf() * 0.4)
		var angle := rng.randf_range(-PI * 0.85, -PI * 0.15)
		var reach := _height(radius) * rng.randf_range(0.5, 1.2)
		var spot := Fx.polar(at, angle, reach * FxKit.ease_out(t)) + Vector2(sin(elapsed_ms * 0.007 + i) * 5.0, radius * 0.4 * t * t)
		if t > 0.0 and t < 1.0:
			Fx.dot(canvas, spot, lerpf(3.6, 1.2, t), Fx.fade(tones[1 if i % 3 else 2], 1.0 - t * t))
