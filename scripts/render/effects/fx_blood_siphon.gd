class_name FxBloodSiphon
extends RefCounted

## BLOOD_SIPHON (125): the Vampiric Gem drinking. Blood beads out of the struck body
## (pos), runs to the wielder (target) in one thick rope with a thinner one twisting round it,
## and is taken in with a small crimson bloom.

const DROPS := 10
const BOW := 0.13
const TWISTS := 1.5


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var from: Vector2 = fx["pos"]
	var to := FxKit.line_end(fx)
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	var wound := FxKit.pulse(progress, 0.0, 0.1, 0.4)
	CircleStamp.disc(canvas, from, 8.0 * wound, Color(FxGem.BLOOD[2], 0.6 * wound))
	Fx.ring(canvas, from, 5.0 + 10.0 * FxKit.phase(progress, 0.0, 0.4), 3.0, Color(FxGem.BLOOD[1], 0.8 * wound))
	_thread(canvas, from, to, 0.0, 1.0, progress)
	_thread(canvas, from, to, 5.0, 0.55, progress)
	for i in DROPS:
		var start := float(i) / DROPS * 0.38
		var t := FxKit.phase(progress, start, start + 0.55)
		var off := rng.randf_range(-6.0, 6.0)
		var size := rng.randf_range(2.4, 4.4)
		if t <= 0.0 or t >= 1.0:
			continue
		# Slow to pull free of the body, then drawn in ever faster.
		var along := t * t * (1.6 - 0.6 * t)
		var spot := _at(from, to, off, along)
		var behind := _at(from, to, off, maxf(0.0, along - 0.07))
		FxKit.taper(canvas, spot, behind - (spot - behind) * 0.6, size * 1.5, 0.0, Color(FxGem.BLOOD[2], 0.85))
		CircleStamp.disc(canvas, spot, size, FxGem.BLOOD[3])
		CircleStamp.disc(canvas, spot, size * 0.74, FxGem.BLOOD[2])
		FxSunCourt.pixel(canvas, spot - Vector2(size, size) * 0.3, size * 0.5, FxGem.BLOOD[0])
	var drunk := FxKit.pulse(progress, 0.45, 0.8, 1.0)
	CircleStamp.disc(canvas, to, 13.0 * drunk, Color(FxGem.BLOOD[2], 0.3 * drunk))
	Fx.ring(canvas, to, 18.0 - 11.0 * FxKit.phase(progress, 0.45, 1.0), 3.0, Color(FxGem.BLOOD[1], 0.75 * drunk))


## One rope of the stream, `thick` times full width, gone once the last drop is in.
static func _thread(canvas: CanvasItem, from: Vector2, to: Vector2, twist: float, thick: float, progress: float) -> void:
	var head := FxKit.ease_in_out(FxKit.phase(progress, 0.02, 0.4))
	var tail := FxKit.ease_in_out(FxKit.phase(progress, 0.5, 0.95))
	if head - tail < 0.02:
		return
	var points := PackedVector2Array()
	for i in 19:
		points.append(_at(from, to, twist, lerpf(tail, head, i / 18.0)))
	Fx.polyline(canvas, points, 12.0 * thick, Color(FxGem.BLOOD[3], 0.55))
	Fx.polyline(canvas, points, 7.5 * thick, Color(FxGem.BLOOD[2], 0.9))
	Fx.polyline(canvas, points, 2.4 * thick, Color(FxGem.BLOOD[1], 0.95))


## A point `t` of the way along the sagging stream, `twist` px off its middle.
static func _at(from: Vector2, to: Vector2, twist: float, t: float) -> Vector2:
	var across := (to - from).normalized().orthogonal()
	return from.lerp(to, t) + (to - from).orthogonal() * BOW * sin(t * PI) + across * twist * sin(t * TAU * TWISTS)
