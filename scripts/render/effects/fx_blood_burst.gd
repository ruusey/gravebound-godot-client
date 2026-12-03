class_name FxBloodBurst
extends RefCounted

## BLOOD_BURST (114): a swollen body bursting in a spray of blood at `pos`,
## filling `radius`. A dark red flash and shockwave ring, gouts of blood thrown
## out that arc and fall, and splats left on the ground that fade away.

const BLOOD := Color("c8102e")
const DARK := Color("5a0010")
const BRIGHT := Color("ff4a5a")
const GOUTS := 14
const SPLATS := 9


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var tint := colour if int(fx.get("color", 0)) != 0 else BLOOD
	var radius: float = clampf(fx["radius"], 16.0, 160.0)
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	var fade := 1.0 - FxKit.phase(progress, 0.55, 1.0)
	# Splats land first so the rest draws over them.
	for i in SPLATS:
		var angle := rng.randf() * TAU
		var spot := Fx.polar(at, angle, radius * rng.randf_range(0.25, 0.95))
		var grown := FxKit.ease_out(FxKit.phase(progress, 0.1 + 0.02 * i, 0.4 + 0.02 * i))
		var size := radius * rng.randf_range(0.1, 0.22) * grown
		Fx.dot(canvas, spot, size * 2.0, Color(DARK, 0.85 * fade))
		Fx.dot(canvas, spot + Vector2(-0.25, -0.3) * size, size * 0.9, Color(tint, 0.7 * fade))
	var flash := 1.0 - FxKit.ease_out(FxKit.phase(progress, 0.0, 0.25))
	Fx.dot(canvas, at, radius * (0.7 + 0.8 * (1.0 - flash)), Color(BRIGHT, 0.75 * flash))
	var mist := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.6))
	Fx.dot(canvas, at, radius * 2.0 * (0.4 + 0.6 * mist), Color(tint, 0.28 * (1.0 - mist)))
	var wave := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.6))
	Fx.ring(canvas, at, radius * (0.2 + 0.85 * wave), 6.0 * (1.0 - wave) + 1.5, Color(tint, 0.9 * (1.0 - wave)))
	Fx.ring(canvas, at, radius * (0.1 + 0.6 * wave), 3.0, Color(DARK, 0.6 * (1.0 - wave)))
	# Gouts fly out and drop, as if thrown up and falling back.
	var flight := FxKit.phase(progress, 0.0, 0.7)
	for i in GOUTS:
		var angle := rng.randf() * TAU
		var reach := radius * rng.randf_range(0.6, 1.25)
		var out := FxKit.ease_out(flight) * reach
		var drop := Vector2(0.0, radius * 0.35 * flight * flight)
		var head := Fx.polar(at, angle, out) + drop
		var tail := Fx.polar(at, angle, out * 0.7) + drop * 0.6
		var alpha := 1.0 - FxKit.phase(flight, 0.6, 1.0)
		Fx.line(canvas, tail, head, 6.0, Color(tint, alpha))
		Fx.dot(canvas, head, 5.0, Color(BRIGHT, alpha))
