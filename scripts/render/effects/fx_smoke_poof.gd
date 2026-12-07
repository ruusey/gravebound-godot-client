class_name FxSmokePoof
extends RefCounted

## SMOKE_POOF (9): a rogue's cloak vanishing. Twelve billowing puffs
## turning slowly, four dagger slivers fanning out at the start, a
## three-layer pop, ember flecks drifting up, and grey wisps rising.
##
## In the 2.5D view (FxStanding) the cloud stands round the body, billowing
## up from the floor and a little higher as it spreads, with a soft grey
## shadow and the pop's ring left lying on the floor under it.


## The standing cloud's size, as a share of the flat one's.
const STANDING_SHARE := 0.65


static func puff_radius(radius: float, progress: float) -> float:
	return radius * (0.6 + progress * 1.4)


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, elapsed_ms: int) -> void:
	_cloud(canvas, fx["pos"], puff_radius(fx["radius"], progress), progress, colour, elapsed_ms, true)


## The 2.5D view's halves of draw (FxStanding): the smoke's shadow and the
## pop's ring lie on the floor...
static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var puff := puff_radius(fx["radius"], progress)
	CircleStamp.disc(canvas, at, puff * 0.8, Color("404040", (1.0 - progress) * 0.3))
	_ring(canvas, at, puff, progress, colour)


## ...and the cloud stands round the body, billowing up off the floor
## rather than spreading over it. Drawn at the flat view's size it would hang
## far below the floor and be cut flat at the ground line, so standing it is
## a third smaller and its middle rises from the body's middle as it swells,
## its foot staying about on the ground.
static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, elapsed_ms: int) -> void:
	var puff := puff_radius(fx["radius"], progress)
	var at: Vector2 = fx["pos"] - Vector2(0.0, FxStanding.BODY_MID + puff * 0.4)
	_cloud(canvas, at, puff * STANDING_SHARE, progress, colour, elapsed_ms, false)


## How far the standing half reaches: (half its width, its height), the
## cloud at its widest.
static func standing_size(fx: Dictionary) -> Vector2:
	var widest := puff_radius(fx["radius"], 1.0)
	return Vector2(widest * STANDING_SHARE * 1.2 + 4.0, FxStanding.BODY_MID + widest * (0.4 + STANDING_SHARE * 1.2) + 8.0)


## The pop's ring, thrown out over the first 30%.
static func _ring(canvas: CanvasItem, at: Vector2, puff: float, progress: float, colour: Color) -> void:
	if progress < 0.30:
		var flash := 1.0 - progress / 0.30
		Fx.ring(canvas, at, puff * 0.7 * (1.0 + progress * 1.2), 4.0, Color(colour, flash * 0.75))


## The cloud round `at`, `puff` across: the puffs, the daggers, the pop, the
## embers and the wisps. `with_ring` draws the pop's ring in its place among
## them, for the flat view; standing, the ring lies on the floor instead.
static func _cloud(canvas: CanvasItem, at: Vector2, puff: float, progress: float, colour: Color,
		elapsed_ms: int, with_ring: bool) -> void:
	var alpha := 1.0 - progress
	for i in 12:
		var centre := Fx.polar(at, i * TAU / 12.0 + elapsed_ms * 0.002, puff * (0.30 + 0.20 * (i % 2)))
		var size := puff * (0.55 + 0.12 * sin(elapsed_ms * 0.01 + i))
		CircleStamp.disc(canvas, centre, size, Color(colour, alpha * 0.18))
		CircleStamp.disc(canvas, centre, size * 0.78, Color("808080", alpha * 0.32))
		CircleStamp.disc(canvas, centre, size * 0.45, Color("404040", alpha * 0.4))
	if progress < 0.35:
		var dagger_alpha := (1.0 - progress / 0.35) * alpha
		for i in 4:
			var angle := i * TAU / 4.0 + PI / 4.0
			var tip := Fx.polar(at, angle, puff * (0.55 + progress * 0.6))
			var along := Vector2(cos(angle), sin(angle))
			var across := Vector2(sin(angle), -cos(angle))
			Fx.polygon(canvas, [tip + along * 8.0 * Fx.S, tip + across * 2.5 * Fx.S, tip - along * 4.0 * Fx.S,
				tip - across * 2.5 * Fx.S], Color("b0b0c0", dagger_alpha * 0.85))
			Fx.polygon(canvas, [tip + along * 7.0 * Fx.S, tip + across * 1.0 * Fx.S, tip - along * 2.0 * Fx.S,
				tip - across * 1.0 * Fx.S], Color(Color.WHITE, dagger_alpha * 0.9))
	if with_ring:
		_ring(canvas, at, puff, progress, colour)
	if progress < 0.30:
		var flash := 1.0 - progress / 0.30
		CircleStamp.disc(canvas, at, puff * 0.55 * (1.0 + progress), Color(colour, flash * 0.55))
		CircleStamp.disc(canvas, at, puff * 0.35 * (1.0 + progress), Color(Color.WHITE, flash * 0.85))
	for i in 10:
		var seed := i * 0.439
		var phase := fmod(progress * 1.6 + seed, 1.0)
		var angle := fmod(seed * TAU + elapsed_ms * 0.001, TAU)
		var ember := Fx.polar(at, angle, puff * 0.4 + phase * puff * 0.7) - Vector2(0.0, phase * 28.0 * Fx.S)
		var ember_alpha := alpha * (1.0 - phase) * 0.95
		if ember_alpha <= 0.05:
			continue
		Fx.dot(canvas, ember, 3.0, Color("ff8030", ember_alpha * 0.6))
		Fx.dot(canvas, ember, 1.5, Color("ffff80", ember_alpha * 0.95))
	for i in 12:
		var seed := i * 0.83
		var drift := fmod(seed * 1.7, TAU)
		var lift := 18.0 * progress * (1 + (i & 1)) * Fx.S
		var wisp := at + Vector2(cos(drift) * puff * 0.4 + (i - 6) * 3.0 * Fx.S, sin(drift) * puff * 0.2 - lift)
		Fx.dot(canvas, wisp, 4.0 - progress * 2.0, Color("a0a0a0", alpha * 0.55))
