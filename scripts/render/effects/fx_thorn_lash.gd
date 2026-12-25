class_name FxThornLash
extends RefCounted

## THORN_LASH (126): the Thorns Gem answering a hit. Barbed briars whip round the wearer
## (pos) and one long vine cracks out toward whoever struck them (target); its thorns
## rake the end of its reach, then it all draws back in, shedding leaves.

const BRIARS := 5
const LEAVES := 9
const MAX_REACH := 190.0


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, elapsed_ms: int) -> void:
	ground(canvas, fx, progress, colour, elapsed_ms)
	raised(canvas, fx, progress, colour, elapsed_ms)


static func standing_size(_fx: Dictionary) -> Vector2:
	return Vector2(44.0, 44.0)


## The briars round the wearer.
static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var toward := (FxKit.line_end(fx) - at).angle()
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	for i in BRIARS:
		var angle := toward + TAU * (i + 0.5) / BRIARS
		_vine(canvas, at + Vector2.from_angle(angle) * 9.0, angle, 21.0 * rng.randf_range(0.85, 1.2) * _out(progress), 1.5, 5.0, 3)


## How far out the vines are: a quick lash, a slower drawing in.
static func _out(progress: float) -> float:
	return FxKit.ease_out(FxKit.phase(progress, 0.0, 0.25)) * (1.0 - FxKit.ease_in(FxKit.phase(progress, 0.5, 1.0)))


## The long vine, its strike and the leaves it sheds.
static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var span := FxKit.line_end(fx) - at
	var toward := span.normalized() if span.length() > 1.0 else Vector2.RIGHT
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	var out := _out(progress)
	var reach := minf(span.length(), MAX_REACH)
	_vine(canvas, at + toward * 9.0, toward.angle(), maxf(0.0, reach - 9.0) * out, 0.32, 6.5, clampi(int(reach / 13.0), 3, 12))
	var strike := FxKit.pulse(progress, 0.18, 0.28, 0.6)
	if strike > 0.0:
		var hit := at + toward * reach
		for i in 3:
			var slash := toward.rotated(PI * 0.5 + 0.35)
			var off := hit + toward * (i - 1) * 6.0
			FxKit.taper(canvas, off - slash * 13.0 * strike, off + slash * 13.0 * strike, 4.0 * strike, 0.0, Color(FxGem.VINE[3], strike))
			FxKit.taper(canvas, off - slash * 11.0 * strike, off + slash * 11.0 * strike, 2.0 * strike, 0.0, Color(FxGem.VINE[0], strike))
	var t := FxKit.phase(progress, 0.2, 1.0)
	for i in LEAVES:
		var from := at + toward * reach * rng.randf_range(0.1, 1.0)
		var angle := rng.randf_range(0.0, TAU)
		var spot := FxGem.thrown(from, Vector2(cos(angle), sin(angle) - 0.3), rng.randf_range(8.0, 22.0), 16.0, t)
		var turn := angle + t * rng.randf_range(-5.0, 5.0)
		if t > 0.0:
			FxGem.splinter(canvas, spot, turn, 6.0, 3.2, FxGem.VINE, 1.0 - FxKit.phase(t, 0.5, 1.0))


## A vine `length` long from `root`, curling by `curl` radians, set with `barbs` thorns.
static func _vine(canvas: CanvasItem, root: Vector2, angle: float, length: float, curl: float, width: float, barbs: int) -> void:
	if length < 3.0:
		return
	var steps := maxi(6, barbs * 2)
	var points := PackedVector2Array([root])
	var heading := angle - curl * 0.5
	for i in steps:
		heading += curl / steps
		# A long vine snakes as it goes.
		points.append(points[i] + Vector2.from_angle(heading + sin(i * 1.1) * 0.35) * length / steps)
	Fx.polyline(canvas, points, width + 3.0, FxGem.VINE[3])
	Fx.polyline(canvas, points, width, FxGem.VINE[2])
	Fx.polyline(canvas, points, width * 0.35, FxGem.VINE[1])
	for i in barbs:
		var index := 1 + i * (steps - 1) / barbs
		var along := (points[index + 1] - points[index]).normalized()
		var side := along.orthogonal() * (1.0 if i % 2 == 0 else -1.0)
		var tip := points[index] + (side + along * 0.5) * (width * 0.9 + 1.5)
		FxKit.taper(canvas, points[index], tip, width * 0.75, 0.0, FxGem.VINE[1])
		FxKit.taper(canvas, points[index].lerp(tip, 0.4), tip, width * 0.3, 0.0, FxGem.VINE[0])
