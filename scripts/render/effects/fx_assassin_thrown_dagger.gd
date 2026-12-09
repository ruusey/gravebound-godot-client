class_name FxAssassinThrownDagger
extends RefCounted

## ASSASSIN_THROWN_DAGGER (78): the wrist flick of the Assassin's throw, from
## `pos` along the aim toward `target`, which the server puts at the dagger's
## full reach. The dagger itself is the projectile (group 1372), flying dead
## straight with its own trail; this is only what the throw leaves at the
## Assassin: a steel glint where the knife leaves the hand, a violet
## slipstream snapping out straight along the aim and thinning, and a spray
## of violet motes flicked after it. Nothing arcs and no second knife flies:
## the throw used to tumble its own dagger on an arc out to the cursor, which
## doubled the real one and reached past it.
##
## In the 2.5D view (FxStanding) the glint stands at hand height, and the
## slipstream and the motes lie on the floor along the aim.

const VIOLET := Color("9a5cd8")
const SHADE := Color("3a1c58")
const STEEL := Color("dfe4ee")
## The hand, just ahead of the Assassin along the aim.
const HAND_OUT := 14.0
## A throw leaves the body about this high off the floor (FxThrownArc.HAND).
const HAND := 14.0
## How far the slipstream snaps out along the aim.
const STREAK := 72.0
const MOTES := 6


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, elapsed_ms: int) -> void:
	ground(canvas, fx, progress, colour, elapsed_ms)
	_glint(canvas, anchor(fx, progress), progress)


## The 2.5D view's halves (FxStanding): the slipstream and the motes lie on
## the floor along the aim...
static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var aim := _aim(fx)
	var hand := anchor(fx, progress)
	var head := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.35))
	var tail := FxKit.ease_in(FxKit.phase(progress, 0.15, 0.8))
	if head > tail:
		var a := hand + aim * STREAK * tail
		var b := hand + aim * STREAK * head
		FxKit.taper(canvas, b, a, 5.0, 0.0, Color(SHADE, 0.5))
		FxKit.taper(canvas, b, a, 2.5, 0.0, Color(VIOLET, 0.85))
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	var across := aim.orthogonal()
	var fly := FxKit.ease_out(FxKit.phase(progress, 0.05, 0.7))
	var fade := 1.0 - FxKit.phase(progress, 0.5, 1.0)
	for i in MOTES:
		var reach := rng.randf_range(16.0, 48.0)
		var side := rng.randf_range(-7.0, 7.0)
		Fx.dot(canvas, hand + aim * reach * fly + across * side * fly, 1.6, Color(VIOLET, 0.8 * fade))


## ...and the glint flashes where the knife leaves the hand.
static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	_glint(canvas, anchor(fx, progress) - Vector2(0.0, HAND), progress)


static func _glint(canvas: CanvasItem, at: Vector2, progress: float) -> void:
	var flash := 1.0 - FxKit.phase(progress, 0.0, 0.3)
	if flash > 0.0:
		FxKit.glint(canvas, at, 16.0 * flash, 0.4, STEEL, flash)
		Fx.dot(canvas, at, 5.0 * flash, Color(VIOLET, 0.6 * flash))


## The glint stands at the hand, just ahead of the Assassin along the aim.
static func anchor(fx: Dictionary, _progress: float) -> Vector2:
	var from: Vector2 = fx["pos"]
	return from + _aim(fx) * HAND_OUT


static func standing_size(_fx: Dictionary) -> Vector2:
	return Vector2(24.0, HAND + 24.0)


static func _aim(fx: Dictionary) -> Vector2:
	var from: Vector2 = fx["pos"]
	var to := FxKit.line_end(fx)
	return (to - from).normalized() if to != from else Vector2.RIGHT
