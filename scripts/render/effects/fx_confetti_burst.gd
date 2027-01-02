class_name FxConfettiBurst
extends RefCounted

## CONFETTI_BURST (127): a party popper going off. A flash and a ring snap out to
## `radius`, paper streamers uncurl from the middle, and a cloud of scraps is thrown up
## and flutters down. In the carnival's colours, or shades of the server's.

const SCRAPS := 54
const STREAMERS := 7


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, elapsed_ms: int) -> void:
	ground(canvas, fx, progress, colour, elapsed_ms)
	raised(canvas, fx, progress, colour, elapsed_ms)


static func standing_size(fx: Dictionary) -> Vector2:
	var radius := _reach(fx)
	return Vector2(radius * 1.3, radius * 1.5)


static func _reach(fx: Dictionary) -> float:
	return clampf(fx["radius"], 18.0, 240.0)


static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius := _reach(fx)
	var papers := FxJubilee.papers(fx)
	var out := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.3))
	var fade := 1.0 - FxKit.phase(progress, 0.15, 0.45)
	for i in 3:
		Fx.ring(canvas, at, radius * out * (1.0 - i * 0.14), 7.0 - i * 2.0, Fx.fade(papers[i], fade), 48)
	var flash := FxKit.pulse(progress, 0.0, 0.04, 0.22)
	CircleStamp.disc(canvas, at, radius * 0.5 * flash, Color(1.0, 0.97, 0.85, 0.7 * flash))
	# What has come down lies about until the end.
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx) + 7)
	var lying := FxKit.window(progress, 0.55, 0.9, 0.1)
	for i in SCRAPS / 2:
		var spot := Fx.polar(at, rng.randf() * TAU, radius * sqrt(rng.randf()))
		FxJubilee.scrap(canvas, spot, 4.5, rng.randf() * 1.2, Fx.fade(papers[i % papers.size()], lying * 0.9))


static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius := _reach(fx)
	var papers := FxJubilee.papers(fx)
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	_streamers(canvas, at, radius, progress, papers, rng)
	var rise := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.35))
	var fall := FxKit.phase(progress, 0.2, 1.0)
	var fade := 1.0 - FxKit.phase(progress, 0.75, 1.0)
	for i in SCRAPS:
		var angle := rng.randf_range(-PI * 0.97, -PI * 0.03)
		var reach := radius * rng.randf_range(0.35, 1.25)
		var sway := sin(elapsed_ms * 0.006 + i) * 5.0 * fall
		var spot := Fx.polar(at, angle, reach * rise) + Vector2(sway, absf(sin(angle)) * reach * fall * fall)
		FxJubilee.scrap(canvas, spot, rng.randf_range(4.0, 7.5), elapsed_ms * 0.012 * rng.randf_range(0.6, 1.4) + i,
			Fx.fade(papers[i % papers.size()], fade))


## Curled paper ribbons shot out of the popper, going limp as they fall.
static func _streamers(canvas: CanvasItem, at: Vector2, radius: float, progress: float, papers: Array,
		rng: RandomNumberGenerator) -> void:
	var t := FxKit.phase(progress, 0.0, 0.7)
	if t >= 1.0:
		return
	var out := FxKit.ease_out(t)
	for i in STREAMERS:
		var angle := -PI * (i + 0.5) / STREAMERS + rng.randf_range(-0.12, 0.12)
		var points := PackedVector2Array()
		for step in 13:
			var along := step / 12.0
			var wave := sin(along * 11.0 + t * 9.0 + i) * 5.0 * along
			var spot := Fx.polar(at, angle, radius * (0.25 + 0.95 * along) * out)
			points.append(spot + Vector2(cos(angle), sin(angle)).orthogonal() * wave + Vector2(0.0, radius * 0.5 * t * t * along))
		Fx.polyline(canvas, points, 5.0, Fx.fade(papers[(i + 1) % papers.size()], 1.0 - FxKit.phase(t, 0.55, 1.0)))
