class_name FxFirework
extends RefCounted

## FIREWORK (129): a rocket climbs from `pos` trailing sparks, then bursts into a
## two-ring blossom `radius` across whose petals droop and wink out. The burst lights the
## ground under it.

const PETALS := 18


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, elapsed_ms: int) -> void:
	ground(canvas, fx, progress, colour, elapsed_ms)
	raised(canvas, fx, progress, colour, elapsed_ms)


static func standing_size(fx: Dictionary) -> Vector2:
	var radius := _reach(fx)
	return Vector2(radius * 1.2, _height(radius) + radius * 1.2)


static func _reach(fx: Dictionary) -> float:
	return clampf(fx["radius"], 20.0, 200.0)


static func _height(radius: float) -> float:
	return radius * 0.9 + 40.0


static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var papers := FxJubilee.papers(fx)
	var glow := FxKit.pulse(progress, 0.3, 0.36, 0.9)
	CircleStamp.disc(canvas, at, _reach(fx), Fx.fade(papers[0], 0.16 * glow))
	Fx.ring(canvas, at, _reach(fx) * 0.98, 3.0, Fx.fade(papers[0], 0.5 * glow), 40)
	var launch := 1.0 - FxKit.phase(progress, 0.0, 0.2)
	FxKit.sparks(canvas, at, Vector2.UP, 2.4, 10, 26.0, FxKit.phase(progress, 0.0, 0.25), 14.0, 2.5, FxJubilee.WARM, launch,
		FxKit.seed_of(fx))


static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius := _reach(fx)
	var papers := FxJubilee.papers(fx)
	var peak := at - Vector2(0.0, _height(radius))
	var climb := FxKit.phase(progress, 0.0, 0.3)
	if climb < 1.0:
		var head := at.lerp(peak, FxKit.ease_out(climb))
		var tail := at.lerp(peak, FxKit.ease_out(maxf(0.0, climb - 0.25)))
		FxKit.taper(canvas, head, tail, 4.0, 0.0, FxJubilee.WARM)
		Fx.dot(canvas, head, 5.0, Color.WHITE)
		return
	var t := FxKit.phase(progress, 0.3, 1.0)
	var flash := FxKit.pulse(t, 0.0, 0.05, 0.3)
	CircleStamp.disc(canvas, peak, radius * 0.5 * flash, Color(1.0, 0.98, 0.9, 0.8 * flash))
	var fade := 1.0 - FxKit.phase(t, 0.55, 1.0)
	for layer in 2:
		var reach := radius * (1.0 if layer == 0 else 0.56)
		var tone: Color = papers[layer]
		for i in PETALS:
			var angle := TAU * (i + layer * 0.5) / PETALS
			var out := reach * FxKit.ease_out(t)
			var droop := Vector2(0.0, radius * 0.35 * t * t)
			var head := Fx.polar(peak, angle, out) + droop
			var tail := Fx.polar(peak, angle, reach * FxKit.ease_out(maxf(0.0, t - 0.16))) + droop * 0.6
			FxKit.taper(canvas, head, tail, 3.4, 0.0, Fx.fade(tone, fade))
			if (i + int(t * 22.0)) % 3 != 0:
				Fx.dot(canvas, head, 4.2, Fx.fade(papers[2], fade))
