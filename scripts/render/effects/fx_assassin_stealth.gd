class_name FxAssassinStealth
extends RefCounted

## ASSASSIN_STEALTH (80): the Assassin steps into shadow. A pool of shade opens
## at the feet and a whirl of it, threaded with violet, climbs round the body
## and winds in until it has closed over the head; two eyes glint once in the
## dark; then the shroud comes apart into motes that drift up and are gone.
##
## In the 2.5D view (FxStanding) the pool lies on the floor and the shroud, the
## eyes and the motes stand round the body.

const SHADE := Color("1a0f2c")
const DUSK := Color("3d2362")
const VIOLET := Color("9a5cd8")
const PALE := Color("e6d8ff")
const PUFFS := 20
const THREADS := 2
const MOTES := 16
## When the shroud has closed, and when it starts to come apart.
const CLOSED := 0.4
const PARTING := 0.62


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	# The flat view's `pos` is the body's middle; the shroud rises from the feet.
	_pool(canvas, fx["pos"] + Vector2(0.0, _radius(fx) * 0.5), _radius(fx), progress)
	_standing(canvas, fx["pos"] + Vector2(0.0, _radius(fx) * 0.5), fx, progress, elapsed_ms)


static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	_pool(canvas, fx["pos"], _radius(fx), progress)


static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	_standing(canvas, fx["pos"], fx, progress, elapsed_ms)


## How far the shroud and its motes reach: (half the width, the height off the floor).
static func standing_size(fx: Dictionary) -> Vector2:
	var radius := _radius(fx)
	return Vector2(radius * 1.1 + 6.0, radius * 1.9 + 6.0)


static func _radius(fx: Dictionary) -> float:
	return maxf(fx["radius"], 20.0)


static func _standing(canvas: CanvasItem, feet: Vector2, fx: Dictionary, progress: float, elapsed_ms: int) -> void:
	var radius := _radius(fx)
	_shroud(canvas, feet, radius, progress, elapsed_ms)
	_eyes(canvas, feet, radius, progress)
	_motes(canvas, feet, radius, progress, FxKit.seed_of(fx))


## The pool of shade: it opens fast, holds, and shrinks away under the feet.
static func _pool(canvas: CanvasItem, feet: Vector2, radius: float, progress: float) -> void:
	var open := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.25)) * (1.0 - FxKit.ease_in(FxKit.phase(progress, 0.65, 1.0)))
	if open <= 0.02:
		return
	var points: Array = []
	var rim := PackedVector2Array()
	for i in 24:
		var angle := TAU * i / 24.0
		var p := feet + Vector2(cos(angle) * 0.95, sin(angle) * 0.38) * radius * open
		points.append(p)
		rim.append(p)
	rim.append(rim[0])
	Fx.polygon(canvas, points, Color(SHADE, 0.75))
	Fx.polyline(canvas, rim, 2.5, Color(VIOLET, 0.8 * open))


## The whirl: puffs of shade circling up the body, winding in as it closes,
## the far side drawn behind the near one with the violet threads between.
static func _shroud(canvas: CanvasItem, feet: Vector2, radius: float, progress: float, elapsed_ms: int) -> void:
	var fade := 1.0 - FxKit.phase(progress, PARTING, 0.9)
	if fade <= 0.0:
		return
	var rise := FxKit.ease_out(FxKit.phase(progress, 0.02, CLOSED))
	var loosen := FxKit.ease_in(FxKit.phase(progress, PARTING, 0.9))
	var reach := radius * (lerpf(1.0, 0.34, FxKit.ease_in_out(FxKit.phase(progress, 0.05, CLOSED))) + 0.3 * loosen)
	var spin := elapsed_ms * 0.007
	for near: bool in [false, true]:
		for i in PUFFS:
			var up := float(i) / float(PUFFS - 1)
			var angle := spin + TAU * i * 0.382
			if (sin(angle) > 0.0) != near:
				continue
			var at := feet + Vector2(cos(angle) * reach * (1.0 - 0.35 * up),
				sin(angle) * reach * 0.3 - radius * (0.1 + 1.15 * up) * rise)
			var size := radius * lerpf(0.34, 0.2, up) * (0.45 + 0.55 * rise)
			Fx.dot(canvas, at, size * 2.0, Color(DUSK, 0.45 * fade))
			Fx.dot(canvas, at, size * 1.55, Color(SHADE, 0.9 * fade))
		_threads(canvas, feet, radius, reach, rise, spin, fade, near)


## The violet threads winding up through the shade, only their near or far stretches.
static func _threads(canvas: CanvasItem, feet: Vector2, radius: float, reach: float, rise: float, spin: float,
		fade: float, near: bool) -> void:
	for thread in THREADS:
		var run := PackedVector2Array()
		for s in 33:
			var up := s / 32.0
			var angle := spin * 1.3 + up * TAU * 1.5 + thread * PI
			if (sin(angle) > 0.0) == near:
				run.append(feet + Vector2(cos(angle) * reach * 1.25 * (1.0 - 0.35 * up),
					sin(angle) * reach * 0.38 - radius * 1.25 * up * rise))
				if s < 32:
					continue
			if run.size() > 1:
				Fx.polyline(canvas, run, 2.0, Color(VIOLET, (0.85 if near else 0.35) * fade))
			run = PackedVector2Array()


## Two eyes that glint once from inside the closed shroud.
static func _eyes(canvas: CanvasItem, feet: Vector2, radius: float, progress: float) -> void:
	var shine := FxKit.pulse(progress, CLOSED - 0.06, CLOSED + 0.08, 0.72)
	if shine <= 0.0:
		return
	var head := feet - Vector2(0.0, radius * 0.8)
	for side: float in [-1.0, 1.0]:
		var eye := head + Vector2(side * radius * 0.15, 0.0)
		# The inner end sits lower: a narrowed stare.
		var slant := Vector2(side, -0.5) * radius * 0.08
		Fx.line(canvas, eye - slant, eye + slant, 6.0, Color(VIOLET, 0.7 * shine))
		Fx.line(canvas, eye - slant, eye + slant, 3.0, Color(PALE, shine))


## The shroud's remains, drifting up and out as it parts.
static func _motes(canvas: CanvasItem, feet: Vector2, radius: float, progress: float, seed: int) -> void:
	var t := FxKit.phase(progress, PARTING - 0.08, 1.0)
	if t <= 0.0:
		return
	var rng := FxKit.rng_seeded(seed)
	for i in MOTES:
		var from := Vector2(rng.randf_range(-0.6, 0.6), -rng.randf_range(0.2, 1.5)) * radius
		var drift := Vector2(from.x * 0.6, -radius * rng.randf_range(0.2, 0.55)) * FxKit.ease_out(t)
		var size := rng.randf_range(2.5, 5.5) * (1.0 - t)
		var at := feet + from + drift
		Fx.dot(canvas, at, size + 1.5, Color(VIOLET, 0.6 * (1.0 - t)))
		Fx.dot(canvas, at, size, Color(SHADE, 0.9 * (1.0 - t)))
