class_name FxStormArc
extends RefCounted

## STORM_ARC (124): the Lightning Gem's bolt leaping from one body (pos) to the next
## (target). A storm-blue bolt with a gold heart strikes across, re-forking as it
## crackles, then breaks up into beads; the body it reaches is wrapped in small arcs
## and throws sparks.

const FORKS := 4
const CLING := 4


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var from: Vector2 = fx["pos"]
	var target := FxKit.line_end(fx)
	var reached := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.14))
	var alpha := 1.0 - FxKit.phase(progress, 0.3, 0.8)
	var to := from.lerp(target, reached)
	var distance := from.distance_to(to)
	var rng := Fx.rng_for(fx, elapsed_ms, 18)
	if distance > 1.0 and alpha > 0.0:
		var steps := maxi(4, int(distance / 9.0))
		var kink := clampf(distance * 0.09, 3.0, 9.0)
		var bolt := FxGem.jagged(from, to, steps, kink, rng)
		Fx.polyline(canvas, bolt, 18.0, Color(FxGem.STORM[3], 0.22 * alpha))
		Fx.polyline(canvas, bolt, 9.0, Color(FxGem.STORM[3], 0.85 * alpha))
		Fx.polyline(canvas, bolt, 5.0, Color(FxGem.STORM[2], alpha))
		Fx.polyline(canvas, bolt, 2.4, Color(FxGem.STORM[1], alpha))
		for i in FORKS:
			var root := bolt[rng.randi_range(1, bolt.size() - 2)]
			var end := root + (to - from).normalized().rotated(rng.randf_range(0.5, 1.2) * (1.0 if i % 2 == 0 else -1.0)) * rng.randf_range(8.0, 20.0)
			var fork := FxGem.jagged(root, end, 3, 3.0, rng)
			Fx.polyline(canvas, fork, 4.5, Color(FxGem.STORM[3], 0.7 * alpha))
			Fx.polyline(canvas, fork, 1.8, Color(FxGem.STORM[1], alpha))
	# What is left of the path hangs as beads of charge.
	var beads := FxKit.pulse(progress, 0.3, 0.45, 1.0)
	if beads > 0.0:
		var still := FxKit.rng_seeded(FxKit.seed_of(fx))
		for i in maxi(3, int(from.distance_to(target) / 14.0)):
			var spot := from.lerp(target, still.randf()) + Vector2(still.randf_range(-5.0, 5.0), still.randf_range(-5.0, 5.0) - 5.0 * progress)
			FxSunCourt.pixel(canvas, spot, 2.4 * beads, Color(FxGem.STORM[1 + i % 2], beads))
	if reached < 1.0:
		return
	var hit := 1.0 - FxKit.phase(progress, 0.14, 0.85)
	CircleStamp.disc(canvas, target, 15.0 * hit, Color(FxGem.STORM[3], 0.35 * hit))
	CircleStamp.disc(canvas, target, 6.5 * hit, Color(FxGem.STORM[1], 0.9 * hit))
	CircleStamp.disc(canvas, target, 3.5 * hit, Color(FxGem.STORM[0], hit))
	var around := Fx.rng_for(fx, elapsed_ms + 7, 14)
	for i in CLING:
		var angle := TAU * i / CLING + around.randf_range(-0.6, 0.6)
		var cling := FxGem.jagged(Fx.polar(target, angle, around.randf_range(5.0, 9.0)), Fx.polar(target, angle + 1.1, around.randf_range(13.0, 19.0)), 4, 3.5, around)
		Fx.polyline(canvas, cling, 4.5, Color(FxGem.STORM[2], hit))
		Fx.polyline(canvas, cling, 1.8, Color(FxGem.STORM[0], hit))
	FxKit.sparks(canvas, target, (target - from).normalized(), PI * 1.3, 7, 26.0, FxKit.phase(progress, 0.14, 0.9), 14.0, 2.4,
		FxGem.STORM[1], 1.0, FxKit.seed_of(fx))
