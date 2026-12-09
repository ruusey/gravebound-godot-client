class_name FxTrapperShootdown
extends RefCounted

## TRAPPER_SHOOTDOWN (89): the marksman's shot, from the Trapper (`pos`)
## along the aim toward `target`, which the server puts at the shot's full
## reach. A red laser sight snaps out along the whole line the round will
## travel and burns off as it flies; at the muzzle a white-hot punch of
## light and a spray of amber chips mark the shot leaving. The round itself
## is the projectile (group 1020), which leaves the instant the ability
## does: the sight used to stop at the cursor under a locking reticle and
## fire its own tracer there half a second late, a second shot that missed
## the real one's timing and stopped short of its reach.

const LASER := Color("ff3a30")
const TRACER := Color("fff4d0")
const AMBER := Color("ffb040")
## The muzzle, just ahead of the Trapper along the aim.
const MUZZLE := 18.0
## How long the sight stays lit, as a share of the effect.
const BURN := 0.6


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var from: Vector2 = fx["pos"]
	var to := FxKit.line_end(fx, 96.0)
	var span := to - from
	var dir := span.normalized() if span.length() > 1.0 else Vector2.RIGHT
	var size: float = clampf(fx["radius"], 16.0, 48.0)
	_laser(canvas, from, to, progress, elapsed_ms)
	_muzzle(canvas, fx, from + dir * MUZZLE, dir, size, progress)


## The laser sight: a thin red line snapped out along the shot's path with
## a dot at its end, flickering, burning off as the round flies.
static func _laser(canvas: CanvasItem, from: Vector2, to: Vector2, progress: float, elapsed_ms: int) -> void:
	var out := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.08))
	var fade := 1.0 - FxKit.phase(progress, BURN * 0.5, BURN)
	if out <= 0.0 or fade <= 0.0:
		return
	var flicker := 0.75 + 0.25 * sin(elapsed_ms * 0.09)
	var end := from.lerp(to, out)
	Fx.line(canvas, from, end, 4.0, Color(LASER, 0.25 * fade * flicker))
	Fx.line(canvas, from, end, 1.5, Color(LASER, 0.9 * fade * flicker))
	Fx.dot(canvas, end, 5.0, Color(LASER, fade))
	Fx.dot(canvas, end, 2.5, Color(Color.WHITE, fade))


## The shot leaving: a punch of white light at the muzzle, a ring and hot
## amber chips thrown down the line.
static func _muzzle(canvas: CanvasItem, fx: Dictionary, at: Vector2, dir: Vector2, size: float,
		progress: float) -> void:
	var punch := 1.0 - FxKit.phase(progress, 0.0, 0.25)
	if punch > 0.0:
		FxKit.glint(canvas, at, size * 1.2 * punch, PI * 0.25, TRACER, punch)
	var ring_t := FxKit.phase(progress, 0.02, 0.5)
	if ring_t < 1.0:
		Fx.ring(canvas, at, size * (0.2 + 0.6 * FxKit.ease_out(ring_t)), 2.5, Color(AMBER, (1.0 - ring_t) * 0.85))
	FxKit.sparks(canvas, at, dir, 0.7, 8, size * 1.4, FxKit.phase(progress, 0.0, 0.5), 8.0, 2.5,
		AMBER, 1.0, FxKit.seed_of(fx))
