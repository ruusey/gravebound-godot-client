class_name FxAssassinThrownDagger
extends RefCounted

## ASSASSIN_THROWN_DAGGER (78): a wrist flick, drawn from the Assassin
## (`pos`) to where the knife lands (`target`). A dagger tumbles end over
## end along a shallow arc, a thin violet slipstream peeling off behind it
## with two whistle lines; it bites in at the end with a glint and a small
## violet puff, and the slipstream thins away.
##
## The arc is the flat view's way of showing the knife in the air. In the
## 2.5D view (FxStanding) it is real height instead: the knife tumbles on a
## billboard riding over its shadow, from hand height up over the shallow
## arc and down, and bites in with its glint and puff at hand height; the
## landed knife and its ring lie on the floor. The slipstream, a line up the
## screen, is left to the flat view, as FxThrownArc leaves its trail.

const VIOLET := Color("9a5cd8")
const SHADE := Color("3a1c58")
const STEEL := Color("dfe4ee")
const HILT := Color("6a4028")
const FLIGHT := 0.55
## Room round the knife, its bite's glint and its puff on the billboard.
const KNIFE := 20.0


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var from: Vector2 = fx["pos"]
	var to := FxKit.line_end(fx)
	var dir := _dir(fx)
	var lift := _lift(fx)
	var flight := _flight(progress)
	_slipstream(canvas, from, to, dir, lift, flight, progress)
	if progress < FLIGHT:
		_dagger(canvas, _arc_point(from, to, dir, lift, flight), _spin(progress), 1.0)
	else:
		_landed(canvas, to, dir, progress)
		_bite(canvas, fx, to, -dir, progress, true, true)


## The 2.5D view's halves of draw (FxStanding): the knife's shadow runs
## along the floor, then the landed knife and its ring lie there...
static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	if progress < FLIGHT:
		var f := _flight(progress)
		var low := 1.0 - 4.0 * f * (1.0 - f)
		CircleStamp.disc(canvas, FxThrownArc.under(fx, f), 4.0 + 1.5 * low, Color(0.0, 0.0, 0.0, 0.18 + 0.17 * low))
		return
	var to := FxKit.line_end(fx)
	_landed(canvas, to, _dir(fx), progress)
	_bite(canvas, fx, to, -_dir(fx), progress, true, false)


## ...while the knife tumbles through the air over it, then its glint and
## puff burst where it bites, at hand height, the puff thrown upward: the
## billboard turns with the camera, so it cannot be thrown back along the
## aim.
static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	if progress < FLIGHT:
		_dagger(canvas, _aloft(fx, _flight(progress)), _spin(progress), 1.0)
	else:
		_bite(canvas, fx, _aloft(fx, 1.0), Vector2.UP, progress, false, true)


## The billboard rides under the knife, and stays where it bit.
static func anchor(fx: Dictionary, progress: float) -> Vector2:
	return FxThrownArc.under(fx, _flight(progress))


## How far the knife and its bite reach: (half their width, their height
## off the floor at the arc's peak).
static func standing_size(fx: Dictionary) -> Vector2:
	return Vector2(KNIFE, FxThrownArc.HAND + _lift(fx) + KNIFE)


static func _dir(fx: Dictionary) -> Vector2:
	var from: Vector2 = fx["pos"]
	var span := FxKit.line_end(fx) - from
	return span.normalized() if span.length() > 1.0 else Vector2.RIGHT


## The arc's peak: a shallow one, an eighth of the throw.
static func _lift(fx: Dictionary) -> float:
	var from: Vector2 = fx["pos"]
	return from.distance_to(FxKit.line_end(fx)) * 0.12


## How far along the throw the knife is, 0..1, easing in as it slows.
static func _flight(progress: float) -> float:
	return FxKit.ease_out(FxKit.phase(progress, 0.0, FLIGHT))


static func _spin(progress: float) -> float:
	return progress * TAU * 3.0


## The knife on its billboard `f` of the way along: over its anchor by the
## arc, at hand height at the ends.
static func _aloft(fx: Dictionary, f: float) -> Vector2:
	return FxThrownArc.under(fx, f) - Vector2(0.0, FxThrownArc.HAND + _lift(fx) * 4.0 * f * (1.0 - f))


## The knife landed, pointing back the way it came, fading out.
static func _landed(canvas: CanvasItem, to: Vector2, dir: Vector2, progress: float) -> void:
	_dagger(canvas, to - dir * 3.0, dir.angle() + PI, 1.0 - FxKit.phase(progress, 0.75, 1.0))


## A point on the shallow throwing arc, `f` 0..1 along it.
static func _arc_point(from: Vector2, to: Vector2, dir: Vector2, lift: float, f: float) -> Vector2:
	var bow := -dir.orthogonal() if dir.x >= 0.0 else dir.orthogonal()
	return from.lerp(to, f) + bow * lift * 4.0 * f * (1.0 - f)


## The knife: a steel blade one way, a short hilt and guard the other.
static func _dagger(canvas: CanvasItem, at: Vector2, angle: float, alpha: float) -> void:
	if alpha <= 0.0:
		return
	var along := Vector2(cos(angle), sin(angle))
	var across := along.orthogonal()
	var tip := at + along * 12.0
	var guard := at - along * 2.0
	Fx.polygon(canvas, [tip, guard + across * 3.0, guard - across * 3.0], Color(STEEL, alpha))
	Fx.line(canvas, guard + across * 3.5, guard - across * 3.5, 3.0, Color(VIOLET, alpha))
	Fx.line(canvas, guard, guard - along * 6.0, 5.0, Color(HILT, alpha))
	Fx.line(canvas, at, tip, 1.0, Color(Color.WHITE, alpha * 0.9))


## The violet wake along the travelled arc, with two whistle lines either
## side of its newest stretch; thinning after the knife lands.
static func _slipstream(canvas: CanvasItem, from: Vector2, to: Vector2, dir: Vector2, lift: float,
		flight: float, progress: float) -> void:
	var tail := FxKit.ease_in(FxKit.phase(progress, 0.2, 0.85))
	if flight <= tail:
		return
	var points := PackedVector2Array()
	var steps := 14
	for i in steps + 1:
		points.append(_arc_point(from, to, dir, lift, lerpf(tail, flight, float(i) / steps)))
	var fade := 1.0 - FxKit.phase(progress, 0.6, 1.0)
	Fx.polyline(canvas, points, 6.0, Color(SHADE, 0.45 * fade))
	Fx.polyline(canvas, points, 2.5, Color(VIOLET, 0.8 * fade))
	if progress < FLIGHT:
		var head := _arc_point(from, to, dir, lift, flight)
		var back := _arc_point(from, to, dir, lift, maxf(tail, flight - 0.25))
		var side := (head - back).normalized().orthogonal() * 5.0
		for s: float in [-1.0, 1.0]:
			Fx.line(canvas, back + side * s, head - (head - back) * 0.3 + side * s, 1.5, Color(STEEL, 0.6))


## The knife biting home: a glint, a small ring and a violet puff thrown
## toward `spray`; `ring` draws the ring, `burst` the glint and the puff.
static func _bite(canvas: CanvasItem, fx: Dictionary, at: Vector2, spray: Vector2, progress: float,
		ring: bool, burst: bool) -> void:
	var t := FxKit.phase(progress, FLIGHT, 0.95)
	var flash := 1.0 - FxKit.phase(progress, FLIGHT, FLIGHT + 0.2)
	if burst:
		FxKit.glint(canvas, at, 14.0 * flash, 0.4, STEEL, flash)
	if ring:
		Fx.ring(canvas, at, 4.0 + 10.0 * FxKit.ease_out(t), 2.0, Color(VIOLET, (1.0 - t) * 0.8))
	if burst:
		FxKit.sparks(canvas, at, spray, 2.4, 6, 14.0, t, 4.0, 2.0, VIOLET, 0.9, FxKit.seed_of(fx))
