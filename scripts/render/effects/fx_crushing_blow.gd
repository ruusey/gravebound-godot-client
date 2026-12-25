class_name FxCrushingBlow
extends RefCounted

## CRUSHING_BLOW (123): the Crushing Gem landing its weight. The hit slams in from all
## round in vermilion wedges, the ground under the target splits in glowing cracks, a
## thick shockwave rolls out and chunks of rock jump and drop.

const WEDGES := 6
const CRACKS := 7
const ROCKS := 8
const ROCK := [Color("b09a8c"), Color("86705f"), Color("5a4a40"), Color("352a26")]


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, elapsed_ms: int) -> void:
	ground(canvas, fx, progress, colour, elapsed_ms)
	raised(canvas, fx, progress, colour, elapsed_ms)


static func standing_size(fx: Dictionary) -> Vector2:
	var radius: float = clampf(fx["radius"], 18.0, 160.0)
	return Vector2(radius * 1.8, radius * 1.8)


static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = clampf(fx["radius"], 18.0, 160.0)
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	var split := FxKit.ease_out(FxKit.phase(progress, 0.08, 0.35))
	var cool := 1.0 - FxKit.phase(progress, 0.4, 1.0)
	for i in CRACKS:
		var angle := TAU * i / CRACKS + rng.randf_range(-0.3, 0.3)
		var crack := FxGem.jagged(at, Fx.polar(at, angle, radius * rng.randf_range(0.8, 1.25) * split), 5, radius * 0.1 * split, rng)
		if split > 0.0:
			Fx.polyline(canvas, crack, 8.0, Color(FxGem.VERMILION[3], 0.75 * cool))
			Fx.polyline(canvas, crack, 4.0, Color(FxGem.VERMILION[2], cool))
			Fx.polyline(canvas, crack, 1.6, Color(FxGem.VERMILION[1], cool))
	var wave := FxKit.ease_out(FxKit.phase(progress, 0.1, 0.7))
	if wave > 0.0:
		Fx.ring(canvas, at, radius * (0.4 + 0.95 * wave), 16.0 * (1.0 - wave), Color(FxGem.VERMILION[2], 0.7 * (1.0 - wave)))
		Fx.ring(canvas, at, radius * (0.4 + 1.0 * wave), 5.0 * (1.0 - wave) + 1.0, Color(FxGem.VERMILION[0], 0.9 * (1.0 - wave)))


static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = clampf(fx["radius"], 18.0, 160.0)
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	# The wedges drive inward, then the core bursts where they meet.
	var drive := FxKit.phase(progress, 0.0, 0.16)
	var spent := 1.0 - FxKit.phase(progress, 0.16, 0.36)
	for i in WEDGES:
		var angle := TAU * i / WEDGES + PI / 6.0
		var head := Fx.polar(at, angle, radius * lerpf(0.75, 0.12, FxKit.ease_in_out(drive)))
		var tail := Fx.polar(at, angle, radius * lerpf(1.35, 0.95, drive))
		FxKit.taper(canvas, tail, head, radius * 0.05, radius * 0.3 * spent, Color(FxGem.VERMILION[2], 0.9 * spent))
		FxKit.taper(canvas, tail, head, 0.5, radius * 0.13 * spent, Color(FxGem.VERMILION[0], spent))
	var burst := FxKit.pulse(progress, 0.1, 0.2, 0.5)
	CircleStamp.disc(canvas, at, radius * 0.55 * burst, Color(FxGem.VERMILION[2], 0.55 * burst))
	CircleStamp.disc(canvas, at, radius * 0.32 * burst, Color(FxGem.VERMILION[1], 0.9 * burst))
	CircleStamp.disc(canvas, at, radius * 0.17 * burst, Color(FxGem.VERMILION[0], burst))
	var t := FxKit.phase(progress, 0.12, 1.0)
	for i in ROCKS:
		var angle := rng.randf_range(0.0, TAU)
		var from := at + Vector2(cos(angle), sin(angle) * 0.5 + 0.35) * radius * 0.5
		var spot := FxGem.thrown(from, Vector2(cos(angle), -0.9), radius * rng.randf_range(0.45, 0.95), radius * 1.3, t)
		var size := radius * rng.randf_range(0.12, 0.22)
		var spin := rng.randf_range(-6.0, 6.0)
		if t > 0.0:
			FxGem.splinter(canvas, spot, angle + spin * t, size * 1.4, size, ROCK, 1.0 - FxKit.phase(t, 0.7, 1.0))
