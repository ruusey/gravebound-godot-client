class_name FxLuckyCrit
extends RefCounted

## LUCKY_CRIT (122): the Crit Gem's roll coming up. A four-pointed golden star snaps
## open across the target, turns a little and closes, a thin ring running out from it,
## while cut-gold facets spray off and wink out.

const FACETS := 11
const RAYS := 8


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, elapsed_ms: int) -> void:
	ground(canvas, fx, progress, colour, elapsed_ms)
	raised(canvas, fx, progress, colour, elapsed_ms)


static func standing_size(fx: Dictionary) -> Vector2:
	var radius: float = clampf(fx["radius"], 18.0, 160.0)
	return Vector2(radius * 2.0, radius * 2.0)


static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var radius: float = clampf(fx["radius"], 18.0, 160.0)
	var glow := FxKit.pulse(progress, 0.0, 0.12, 0.6)
	CircleStamp.disc(canvas, fx["pos"], radius * 0.95, Color(FxGem.GOLD[2], 0.22 * glow))


static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = clampf(fx["radius"], 18.0, 160.0)
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	var out := FxKit.ease_out(FxKit.phase(progress, 0.02, 0.45))
	Fx.ring(canvas, at, radius * (0.3 + 0.95 * out), 5.0 * (1.0 - out) + 1.0, Color(FxGem.GOLD[1], 0.9 * (1.0 - out)))
	var open := FxKit.pulse(progress, 0.0, 0.1, 0.62)
	if open > 0.0:
		var turn := -0.12 + 0.35 * progress
		for i in RAYS:
			var angle := TAU * i / RAYS + turn
			var reach := radius * (1.25 if i % 2 == 0 else 0.6) * FxKit.ease_out(open)
			FxKit.taper(canvas, at, Fx.polar(at, angle, reach), radius * (0.34 if i % 2 == 0 else 0.22) * open, 0.0, Color(FxGem.GOLD[2], 0.95))
			FxKit.taper(canvas, at, Fx.polar(at, angle, reach * 0.8), radius * 0.17 * open, 0.0, FxGem.GOLD[1])
			FxKit.taper(canvas, at, Fx.polar(at, angle, reach * 0.55), radius * 0.09 * open, 0.0, FxGem.GOLD[0])
		CircleStamp.disc(canvas, at, radius * 0.2 * open, FxGem.GOLD[0])
	var t := FxKit.phase(progress, 0.06, 1.0)
	for i in FACETS:
		var angle := TAU * i / FACETS + rng.randf_range(-0.25, 0.25)
		var spot := FxGem.thrown(at, Vector2(cos(angle), sin(angle) - 0.4), radius * rng.randf_range(0.8, 1.5), radius * 0.8, t)
		var size := radius * rng.randf_range(0.1, 0.17) * (1.0 - 0.5 * t)
		if t <= 0.0:
			continue
		# Each turns edge-on and back as it tumbles, flashing white when it faces us.
		var face := absf(sin(elapsed_ms * 0.012 + i * 1.7))
		var half := size * maxf(0.25, face)
		var shade: Color = FxGem.GOLD[0] if face > 0.85 else FxGem.GOLD[1 + i % 2]
		var alpha := 1.0 - FxKit.phase(t, 0.6, 1.0)
		Fx.polygon(canvas, [spot + Vector2(0, -size), spot + Vector2(half, 0), spot + Vector2(0, size), spot + Vector2(-half, 0)], Color(shade, alpha))
		Fx.polygon(canvas, [spot + Vector2(half, 0), spot + Vector2(0, size), spot], Color(FxGem.GOLD[3], alpha))
