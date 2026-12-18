class_name FxSunHex
extends RefCounted

## SUN_HEX (118): a sun seal bursting over `radius`. A white flash at its
## heart, the seal (FxSunCourt.seal) drawing in on itself and going out,
## shards of light shooting from the centre past the rim, and a ring of sand
## and loose grains flung out across the ground, leaving a scorched ring and
## settling dust.
## Sunlit gold, or the server's colour (a silence, a paralysis, a stun).

const SHARDS := 8
const GRAINS := 40


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = clampf(fx["radius"], 16.0, 220.0)
	var colours := FxSunCourt.palette(fx)
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	var settle := 1.0 - FxKit.phase(progress, 0.35, 1.0)
	CircleStamp.disc(canvas, at, radius * (0.7 + 0.35 * FxKit.ease_out(FxKit.phase(progress, 0.0, 0.5))),
		Fx.fade(FxSunCourt.SAND[2], 0.22 * settle))
	Fx.ring(canvas, at, radius, 5.0, Fx.fade(colours[3], 0.8 * settle), 48)
	var closing := FxKit.phase(progress, 0.0, 0.4)
	FxSunCourt.seal(canvas, at, radius * (1.0 - 0.55 * FxKit.ease_in(closing)), 1.0, closing * 1.5, colours,
		1.0 - closing)
	var flash := FxKit.pulse(progress, 0.0, 0.06, 0.35)
	if flash > 0.0:
		CircleStamp.disc(canvas, at, radius * 0.75, Fx.fade(colours[2], 0.6 * flash))
		CircleStamp.disc(canvas, at, radius * 0.35, Fx.fade(colours[0], 0.9 * flash))
	_shards(canvas, at, radius, progress, colours, rng.randf() * TAU)
	_blast(canvas, at, radius, progress)
	_grains(canvas, at, radius, progress, rng)


## Spears of light from the centre, alternately long and short, thinning as they fly.
static func _shards(canvas: CanvasItem, at: Vector2, radius: float, progress: float, colours: Array,
		offset: float) -> void:
	var t := FxKit.phase(progress, 0.02, 0.45)
	if t <= 0.0 or t >= 1.0:
		return
	var reach := FxKit.ease_out(t)
	for i in SHARDS:
		var angle := offset + TAU * i / SHARDS
		var length := radius * (1.15 if i % 2 == 0 else 0.8)
		var tip := Fx.polar(at, angle, length * reach)
		var root := Fx.polar(at, angle, length * reach * 0.35)
		var width := radius * 0.12 * (1.0 - t)
		FxKit.taper(canvas, root, tip, width, 0.0, Fx.fade(colours[1], 1.0 - t))
		FxKit.taper(canvas, root, tip, width * 0.45, 0.0, Fx.fade(colours[0], 1.0 - t))


## A ring of sand driven out past the rim, thinning as it goes.
static func _blast(canvas: CanvasItem, at: Vector2, radius: float, progress: float) -> void:
	var t := FxKit.phase(progress, 0.04, 0.6)
	if t <= 0.0 or t >= 1.0:
		return
	var reach := radius * (0.35 + 0.9 * FxKit.ease_out(t))
	Fx.ring(canvas, at, reach, 18.0 * (1.0 - t) + 2.0, Fx.fade(FxSunCourt.SAND[1], 0.75 * (1.0 - t)), 48)
	Fx.ring(canvas, at, reach * 0.94, 6.0 * (1.0 - t) + 1.0, Fx.fade(FxSunCourt.SAND[0], 0.6 * (1.0 - t)), 48)


## Sand grains thrown out over the ground, dropping a little as they slow.
static func _grains(canvas: CanvasItem, at: Vector2, radius: float, progress: float,
		rng: RandomNumberGenerator) -> void:
	var t := FxKit.phase(progress, 0.03, 0.85)
	if t <= 0.0 or t >= 1.0:
		return
	var fade := 1.0 - FxKit.phase(t, 0.55, 1.0)
	for i in GRAINS:
		var angle := rng.randf() * TAU
		var reach := radius * rng.randf_range(0.7, 1.3)
		var size := rng.randf_range(3.0, 6.0)
		var spot := Fx.polar(at, angle, radius * 0.15 + reach * FxKit.ease_out(t)) + Vector2(0.0, radius * 0.12 * t * t)
		FxSunCourt.pixel(canvas, spot, size, Color(FxSunCourt.SAND[i % 3], fade))
