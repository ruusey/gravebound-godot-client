class_name FxIceShatter
extends RefCounted

## ICE_SHATTER (121): a body frozen solid bursting out of its ice. For a beat the
## block is there, white-hot along its cracks; then it goes: a cold flash, slabs and
## splinters thrown up and out that tumble and drop, a glitter of ice dust hanging
## after them, and on the ground a ring of frost driving outward over cracked rime.

const BREAK := 0.1
const SLABS := 13
const SPLINTERS := 20
const DUST := 26
const FROST_ARMS := 9


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, elapsed_ms: int) -> void:
	ground(canvas, fx, progress, colour, elapsed_ms)
	raised(canvas, fx, progress, colour, elapsed_ms)


static func standing_size(fx: Dictionary) -> Vector2:
	var radius: float = clampf(fx["radius"], 20.0, 200.0)
	return Vector2(radius * 2.6, radius * 2.4)


static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = clampf(fx["radius"], 20.0, 200.0)
	var spread := FxKit.ease_out(FxKit.phase(progress, BREAK, 0.6))
	var fade := 1.0 - FxKit.phase(progress, 0.45, 1.0)
	if spread <= 0.0:
		return
	CircleStamp.disc(canvas, at, radius * (0.5 + 0.8 * spread), Color(FxGem.ICE[2], 0.16 * fade))
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	for i in FROST_ARMS:
		var angle := TAU * i / FROST_ARMS + rng.randf_range(-0.2, 0.2)
		var reach := radius * rng.randf_range(0.9, 1.35) * spread
		var tip := Fx.polar(at, angle, reach)
		Fx.line(canvas, at, tip, 3.0, Color(FxGem.ICE[1], 0.7 * fade))
		# Barbs, as frost feathers off a stem.
		for step in [0.45, 0.7]:
			var root := at.lerp(tip, step)
			for side in [-1.0, 1.0]:
				Fx.line(canvas, root, Fx.polar(root, angle + side * 0.8, reach * 0.2), 2.0, Color(FxGem.ICE[0], 0.6 * fade))
	Fx.ring(canvas, at, radius * (0.5 + 1.0 * spread), 7.0 * (1.0 - spread) + 1.5, Color(FxGem.ICE[0], 0.9 * (1.0 - spread)))
	Fx.ring(canvas, at, radius * (0.35 + 0.95 * spread), 4.0, Color(FxGem.ICE[3], 0.6 * (1.0 - spread)))


static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = clampf(fx["radius"], 20.0, 200.0)
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	if progress < BREAK:
		_block(canvas, at, radius * 0.72, progress / BREAK, rng)
		return
	var t := FxKit.phase(progress, BREAK, 1.0)
	var flash := 1.0 - FxKit.phase(progress, BREAK, 0.3)
	if flash > 0.0:
		CircleStamp.disc(canvas, at, radius * (0.7 + 0.5 * (1.0 - flash)), Color(FxGem.ICE[1], 0.4 * flash))
		CircleStamp.disc(canvas, at, radius * 0.5 * flash, Color(FxGem.ICE[0], 0.95 * flash))
		for i in 8:
			var ray := TAU * i / 8.0 + 0.2
			FxKit.taper(canvas, Fx.polar(at, ray, radius * 0.25), Fx.polar(at, ray, radius * (0.9 + 0.7 * (1.0 - flash)) * (1.0 if i % 2 == 0 else 0.65)),
				radius * 0.14 * flash, 0.0, Color(FxGem.ICE[0], 0.85 * flash))
	var solid := 1.0 - FxKit.phase(t, 0.62, 1.0)
	for i in SLABS + SPLINTERS:
		var slab := i < SLABS
		var angle := rng.randf_range(0.0, TAU)
		var from := at + Vector2.from_angle(angle) * radius * rng.randf_range(0.15, 0.6)
		var heading := Vector2(cos(angle), sin(angle) * 0.8 - 0.55)
		var reach := radius * (rng.randf_range(0.5, 1.0) if slab else rng.randf_range(0.8, 1.7))
		var spin := rng.randf_range(-7.0, 7.0)
		var long := radius * (rng.randf_range(0.4, 0.64) if slab else rng.randf_range(0.14, 0.3))
		var wide := long * (rng.randf_range(0.55, 0.8) if slab else 0.36)
		var spot := FxGem.thrown(from, heading, reach, radius * (1.5 if slab else 1.1), t)
		if spot.y > at.y + radius * 1.3:
			continue
		FxGem.splinter(canvas, spot, angle + spin * t, long * (1.0 - 0.35 * t), wide * (1.0 - 0.35 * t), FxGem.ICE, solid)
	for i in DUST:
		var angle := rng.randf_range(0.0, TAU)
		var spot := FxGem.thrown(at, Vector2(cos(angle), sin(angle) - 0.35), radius * rng.randf_range(0.5, 1.7), radius * 0.35, t)
		var size := rng.randf_range(1.2, 2.6)
		if (elapsed_ms / 60 + i) % 4 != 0:
			FxSunCourt.pixel(canvas, spot, size, Color(FxGem.ICE[i % 2], 1.0 - t))


## The block in its last moment, light breaking through its cracks.
static func _block(canvas: CanvasItem, at: Vector2, half: float, t: float, rng: RandomNumberGenerator) -> void:
	var cut := half * 0.3
	var size := half * (1.0 + 0.08 * t)
	Fx.polygon(canvas, [at + Vector2(-size + cut, -size), at + Vector2(size - cut, -size), at + Vector2(size, -size + cut),
		at + Vector2(size, size - cut), at + Vector2(size - cut, size), at + Vector2(-size + cut, size),
		at + Vector2(-size, size - cut), at + Vector2(-size, -size + cut)], Color(FxGem.ICE[2].lerp(FxGem.ICE[0], t), 0.6 + 0.3 * t))
	for i in 7:
		var crack := FxGem.jagged(at, Fx.polar(at, TAU * i / 7.0 + rng.randf_range(-0.3, 0.3), size * (0.5 + 0.6 * t)), 4, size * 0.14, rng)
		Fx.polyline(canvas, crack, 5.0, Color(FxGem.ICE[3], 0.7))
		Fx.polyline(canvas, crack, 2.5, FxGem.ICE[0])
