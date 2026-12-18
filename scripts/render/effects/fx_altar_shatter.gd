class_name FxAltarShatter
extends RefCounted

## ALTAR_SHATTER (120): a Sun Court altar breaking apart over `radius`. A
## flash, then its sun light dying at the heart while glowing cracks split
## out across the ground; sandstone chunks are thrown up and fall back
## tumbling, each over its own shadow, a cloud of sand dust spreads, and
## motes of gold drift up and twinkle out. Sunlit gold, or the server's colour.

const CRACKS := 6
const CHUNKS := 16
const MOTES := 18


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = clampf(fx["radius"], 24.0, 240.0)
	var colours := FxSunCourt.palette(fx)
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	var dust := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.7))
	CircleStamp.disc(canvas, at, radius * (0.3 + 0.9 * dust), Fx.fade(FxSunCourt.SAND[1], 0.3 * (1.0 - dust)))
	_cracks(canvas, at, radius, progress, colours, rng)
	var dying := 1.0 - FxKit.phase(progress, 0.05, 0.55)
	if dying > 0.0:
		CircleStamp.disc(canvas, at, radius * 0.34 * dying, Fx.fade(colours[2], 0.6 * dying))
		CircleStamp.disc(canvas, at, radius * 0.18 * dying, Fx.fade(colours[0], dying))
	var flash := FxKit.pulse(progress, 0.0, 0.04, 0.25)
	if flash > 0.0:
		CircleStamp.disc(canvas, at, radius * 0.8, Fx.fade(colours[0], 0.55 * flash))
	_chunks(canvas, at, radius, progress, rng)
	_motes(canvas, at, radius, progress, elapsed_ms, colours, rng)


## Jagged cracks of light running out from the heart, cooling as they fade.
static func _cracks(canvas: CanvasItem, at: Vector2, radius: float, progress: float, colours: Array,
		rng: RandomNumberGenerator) -> void:
	var grow := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.2))
	var fade := 1.0 - FxKit.phase(progress, 0.35, 0.85)
	for i in CRACKS:
		var angle := TAU * i / CRACKS + rng.randf_range(-0.3, 0.3)
		var points := PackedVector2Array([at])
		for step in range(1, 5):
			var along := radius * 0.9 * grow * step / 4.0
			points.append(Fx.polar(at, angle + rng.randf_range(-0.25, 0.25), along))
		if fade > 0.0 and grow > 0.0:
			FxKit.glow_path(canvas, points, 3.0, colours[1], fade)


## Sandstone blocks thrown up and falling back, tumbling, over shadows on the ground.
static func _chunks(canvas: CanvasItem, at: Vector2, radius: float, progress: float,
		rng: RandomNumberGenerator) -> void:
	var t := FxKit.phase(progress, 0.02, 0.75)
	var fade := 1.0 - FxKit.phase(progress, 0.75, 1.0)
	for i in CHUNKS:
		var angle := rng.randf() * TAU
		var reach := radius * rng.randf_range(0.45, 1.1)
		var lift := radius * rng.randf_range(0.3, 0.7)
		var size := rng.randf_range(6.0, 12.0)
		var spin := rng.randf_range(-6.0, 6.0)
		if t <= 0.0 or fade <= 0.0:
			continue
		var ground := Fx.polar(at, angle, reach * FxKit.ease_out(t))
		var height := sin(minf(t, 1.0) * PI) * lift
		CircleStamp.disc(canvas, ground, size * 0.6, Color(FxSunCourt.SAND[3], 0.35 * fade))
		var centre := ground - Vector2(0.0, height)
		var block := _square(centre, size, spin * t)
		Fx.polygon(canvas, block, Color(FxSunCourt.SAND[1 + i % 2], fade))
		Fx.polygon(canvas, _square(centre - Vector2(size, size) * 0.12, size * 0.5, spin * t),
			Color(FxSunCourt.SAND[0], fade))


## Gold motes drifting up off the wreck, blinking as they go.
static func _motes(canvas: CanvasItem, at: Vector2, radius: float, progress: float, elapsed_ms: int,
		colours: Array, rng: RandomNumberGenerator) -> void:
	var t := FxKit.phase(progress, 0.25, 1.0)
	for i in MOTES:
		var start := Fx.polar(at, rng.randf() * TAU, radius * sqrt(rng.randf()) * 0.8)
		var rise := radius * rng.randf_range(0.3, 0.6) * t
		if t <= 0.0 or (elapsed_ms / 70 + i) % 5 == 0:
			continue
		FxSunCourt.pixel(canvas, start - Vector2(0.0, rise), 3.0, Fx.fade(colours[4] if i % 2 == 0 else colours[2], 1.0 - t))


static func _square(centre: Vector2, size: float, angle: float) -> Array:
	var half := size * 0.5
	var points := []
	for corner in [Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)]:
		points.append(centre + corner.rotated(angle))
	return points
