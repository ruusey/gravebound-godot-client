class_name FxThrownArc
extends RefCounted

## The lob that POISON_SPLASH (5) and TRAP_THROW (6) draw when the server
## sends them as a throw: a line effect, radius 0, from the thrower to the
## landing point. The landing is a separate packet with a radius, so which
## form an effect takes is read off `fx`, as the web client reads it, not
## off its progress.
##
## The path is the web client's parabola: straight from end to end, lifted
## by 4h·f·(1-f) where the peak h is half the throw's length. The trail is
## twenty segments up to the head, thickening and brightening toward it.
## In the 2.5D view the lift is real height instead (FxStanding): the thing
## flies on a billboard over its shadow, and the trail, a line up the
## screen, is left to the flat view.

const STEPS := 20


## A throw is a line effect: no radius, and somewhere to land.
static func is_throw(fx: Dictionary) -> bool:
	return float(fx["radius"]) == 0.0 and fx["target"] != Vector2.ZERO


static func arc_height(from: Vector2, to: Vector2) -> float:
	return from.distance_to(to) * 0.5


## Where the thrown thing is `f` of the way along, 0..1.
static func point(from: Vector2, to: Vector2, f: float) -> Vector2:
	return from + (to - from) * f - Vector2(0.0, lift(from, to, f))


## How high over the floor the thrown thing is `f` of the way along: the
## flat view draws this as a rise up the screen, the 2.5D view as height.
static func lift(from: Vector2, to: Vector2, f: float) -> float:
	return 4.0 * arc_height(from, to) * f * (1.0 - f)


# ── The 2.5D view (FxStanding): the thrown thing on a billboard over its shadow ──

## The billboard's thing stands this far over the floor at either end of the
## throw, about a hand's height, so it leaves and lands at the thrower's side
## rather than at their feet.
const HAND := 14.0
## Room each side of the thrown thing on its billboard.
const THING := 24.0


## FxStanding's anchor for a throw that flies the whole effect: the floor
## under the thing.
static func anchor(fx: Dictionary, progress: float) -> Vector2:
	return under(fx, minf(progress, 1.0))


## The floor point under the thing `f` of the way along.
static func under(fx: Dictionary, f: float) -> Vector2:
	var from: Vector2 = fx["pos"]
	return from.lerp(FxKit.line_end(fx), f)


## The thing's place on its billboard `f` of the way along: over its anchor
## by the arc, at hand height at the ends.
static func aloft(fx: Dictionary, f: float) -> Vector2:
	var from: Vector2 = fx["pos"]
	var to := FxKit.line_end(fx)
	return under(fx, f) - Vector2(0.0, HAND + lift(from, to, f))


## FxStanding's size: wide enough for the thing, tall enough for the peak.
static func standing_size(fx: Dictionary) -> Vector2:
	var from: Vector2 = fx["pos"]
	return Vector2(THING, HAND + arc_height(from, FxKit.line_end(fx)) + THING)


## The thing's shadow on the floor `f` of the way along: darker and tighter
## the nearer the ground it is.
static func shadow(canvas: CanvasItem, fx: Dictionary, f: float, size: float) -> void:
	var from: Vector2 = fx["pos"]
	var to := FxKit.line_end(fx)
	var peak := maxf(arc_height(from, to), 1.0)
	var low := 1.0 - lift(from, to, f) / peak
	CircleStamp.disc(canvas, under(fx, f), size * (0.7 + 0.3 * low), Color(0.0, 0.0, 0.0, 0.18 + 0.22 * low))


## How far along the trail a segment ending at `f1` is, 0 at the thrower
## and 1 at the head: what its width and alpha grow with.
static func toward_head(f1: float, head: float) -> float:
	return f1 / maxf(head, 0.01)


## The trail up to `head`: each segment `width_px.x + width_px.y * t` web
## pixels wide at alpha `alphas.x + alphas.y * t`, t from toward_head.
static func trail(canvas: CanvasItem, from: Vector2, to: Vector2, head: float,
		width_px: Vector2, alphas: Vector2, colour: Color) -> void:
	for i in STEPS:
		var f0 := float(i) / STEPS
		var f1 := float(i + 1) / STEPS
		if f1 > head:
			break
		var t := toward_head(f1, head)
		Fx.line(canvas, point(from, to, f0), point(from, to, f1), width_px.x + width_px.y * t,
			Color(colour, alphas.x + alphas.y * t))
