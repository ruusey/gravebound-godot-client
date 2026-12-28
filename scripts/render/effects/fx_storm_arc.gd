class_name FxStormArc
extends RefCounted

## STORM_ARC (124): the Lightning Gem's bolt leaping from one body (pos) to the next
## (target). A broad storm-blue bolt with a gold edge and a white-hot heart strikes
## across, a thinner strand winding round it, re-forking as it crackles, then breaks up
## into beads; both bodies flare, and the one it reaches is wrapped in small arcs and
## throws sparks.

const FORKS := 6
const CLING := 5


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var from: Vector2 = fx["pos"]
	var target := FxKit.line_end(fx)
	var reached := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.14))
	var alpha := 1.0 - FxKit.phase(progress, 0.45, 0.9)
	var to := from.lerp(target, reached)
	var distance := from.distance_to(to)
	var rng := Fx.rng_for(fx, elapsed_ms, 18)
	if distance > 1.0 and alpha > 0.0:
		var steps := maxi(4, int(distance / 9.0))
		var kink := clampf(distance * 0.12, 4.0, 13.0)
		var bolt := FxGem.jagged(from, to, steps, kink, rng)
		var strand := FxGem.jagged(from, to, steps, kink * 1.7, rng)
		Fx.polyline(canvas, bolt, 34.0, Color(FxGem.STORM[3], 0.2 * alpha))
		Fx.polyline(canvas, bolt, 22.0, Color(FxGem.STORM[3], 0.4 * alpha))
		Fx.polyline(canvas, strand, 6.0, Color(FxGem.STORM[3], 0.8 * alpha))
		Fx.polyline(canvas, strand, 2.6, Color(FxGem.STORM[2], alpha))
		Fx.polyline(canvas, bolt, 14.0, Color(FxGem.STORM[3], 0.95 * alpha))
		Fx.polyline(canvas, bolt, 9.0, Color(FxGem.STORM[2], alpha))
		Fx.polyline(canvas, bolt, 5.6, Color(FxGem.STORM[1], alpha))
		Fx.polyline(canvas, bolt, 2.6, Color(FxGem.STORM[0], alpha))
		for i in FORKS:
			var root := bolt[rng.randi_range(1, bolt.size() - 2)]
			var end := root + (to - from).normalized().rotated(rng.randf_range(0.5, 1.2) * (1.0 if i % 2 == 0 else -1.0)) * rng.randf_range(13.0, 30.0)
			var fork := FxGem.jagged(root, end, 3, 4.5, rng)
			Fx.polyline(canvas, fork, 7.0, Color(FxGem.STORM[3], 0.8 * alpha))
			Fx.polyline(canvas, fork, 2.8, Color(FxGem.STORM[1], alpha))
		CircleStamp.disc(canvas, from, 11.0 * alpha, Color(FxGem.STORM[2], 0.45 * alpha))
		CircleStamp.disc(canvas, from, 4.5 * alpha, Color(FxGem.STORM[0], 0.9 * alpha))
	# What is left of the path hangs as beads of charge.
	var beads := FxKit.pulse(progress, 0.45, 0.6, 1.0)
	if beads > 0.0:
		var still := FxKit.rng_seeded(FxKit.seed_of(fx))
		for i in maxi(3, int(from.distance_to(target) / 14.0)):
			var spot := from.lerp(target, still.randf()) + Vector2(still.randf_range(-5.0, 5.0), still.randf_range(-5.0, 5.0) - 5.0 * progress)
			FxSunCourt.pixel(canvas, spot, 3.2 * beads, Color(FxGem.STORM[1 + i % 2], beads))
	if reached < 1.0:
		return
	var hit := 1.0 - FxKit.phase(progress, 0.14, 0.85)
	CircleStamp.disc(canvas, target, 24.0 * hit, Color(FxGem.STORM[2], 0.4 * hit))
	CircleStamp.disc(canvas, target, 10.0 * hit, Color(FxGem.STORM[1], 0.9 * hit))
	CircleStamp.disc(canvas, target, 5.5 * hit, Color(FxGem.STORM[0], hit))
	var around := Fx.rng_for(fx, elapsed_ms + 7, 14)
	for i in CLING:
		var angle := TAU * i / CLING + around.randf_range(-0.6, 0.6)
		var cling := FxGem.jagged(Fx.polar(target, angle, around.randf_range(7.0, 12.0)), Fx.polar(target, angle + 1.1, around.randf_range(17.0, 26.0)), 4, 4.5, around)
		Fx.polyline(canvas, cling, 6.5, Color(FxGem.STORM[2], hit))
		Fx.polyline(canvas, cling, 2.6, Color(FxGem.STORM[0], hit))
	FxKit.sparks(canvas, target, (target - from).normalized(), PI * 1.3, 10, 36.0, FxKit.phase(progress, 0.14, 0.9), 14.0, 2.4,
		FxGem.STORM[1], 1.0, FxKit.seed_of(fx))
