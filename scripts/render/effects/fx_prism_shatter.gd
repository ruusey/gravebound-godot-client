class_name FxPrismShatter
extends RefCounted

## PRISM_SHATTER (132): a crystal bursting. A white star, a hexagon of light thrown out
## to `radius`, and shards in every colour spinning away to skid and settle.

const SHARDS := 22


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = clampf(fx["radius"], 16.0, 240.0)
	var tones := FxPrism.tones(fx)
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	var out := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.4))
	var wave := 1.0 - FxKit.phase(progress, 0.1, 0.5)
	for layer in 3:
		var corners := PackedVector2Array()
		for i in 7:
			corners.append(Fx.polar(at, TAU * i / 6.0 + layer * 0.35 + progress * 0.8, radius * out * (1.0 - layer * 0.16)))
		Fx.polyline(canvas, corners, 6.0 - layer * 1.5, Fx.fade(tones[layer], wave))
	var flash := FxKit.pulse(progress, 0.0, 0.05, 0.3)
	CircleStamp.disc(canvas, at, radius * 0.55 * flash, Color(1.0, 1.0, 1.0, 0.55 * flash))
	FxKit.glint(canvas, at, radius * 1.3 * flash, 0.4, tones[0], flash)
	var fade := 1.0 - FxKit.phase(progress, 0.7, 1.0)
	for i in SHARDS:
		var angle := TAU * i / SHARDS + rng.randf_range(-0.13, 0.13)
		var reach := radius * rng.randf_range(0.5, 1.15)
		var turn := angle + rng.randf_range(-5.0, 5.0) * (1.0 - FxKit.ease_out(progress))
		FxPrism.shard(canvas, Fx.polar(at, angle, reach * FxKit.ease_out(progress)), turn,
			radius * rng.randf_range(0.14, 0.26), radius * 0.09, Fx.fade(tones[i % tones.size()], fade))
