class_name FxTrapperBearTrap
extends RefCounted

## TRAPPER_BEAR_TRAP (112): the Trapper's bear trap lobbed from `pos` to
## `target`. In flight, an open steel trap -- two jaws with teeth round a
## brass plate -- tumbles along a high arc behind a thin steel trail. It
## lands with a thud: a dust ring spreads and grit kicks up round the trap's
## own sprite, which shows from that moment (the trap's projectile group
## holds it back for the flight, ProjectileArt.landing_ms). The jaws are not
## drawn again on landing: over the sprite they read as a second trap.
##
## In the 2.5D view (FxStanding) the trap tumbles on a billboard riding
## over its shadow, and the grit kicks up off the floor where it lands.

const STEEL := Color("c8ccd2")
const DARK := Color("4a525a")
const BRASS := Color("c88a3a")
const DUST := Color("b09a78")
const TEETH := 4
const FLIGHT := 0.6
const JAW := 13.0


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var from: Vector2 = fx["pos"]
	var to := FxKit.line_end(fx)
	if progress < FLIGHT:
		var head := progress / FLIGHT
		FxThrownArc.trail(canvas, from, to, head, Vector2(1.0, 2.0), Vector2(0.1, 0.4), STEEL)
		jaws(canvas, FxThrownArc.point(from, to, head), head * TAU * 2.0, 1.0)
		return
	_dust(canvas, to, _landed(progress))
	_grit(canvas, fx, to, _landed(progress))


## The 2.5D view's halves (FxStanding): the trap's shadow runs along the
## floor, then the dust ring spreads there...
static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	if progress < FLIGHT:
		FxThrownArc.shadow(canvas, fx, progress / FLIGHT, JAW * 0.8)
	else:
		_dust(canvas, FxKit.line_end(fx), _landed(progress))


## ...while the trap tumbles through the air over it, and the grit kicks up
## off the floor where it lands.
static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	if progress < FLIGHT:
		var head := progress / FLIGHT
		jaws(canvas, FxThrownArc.aloft(fx, head), head * TAU * 2.0, 1.0)
	else:
		_grit(canvas, fx, FxKit.line_end(fx), _landed(progress))


## The billboard rides under the trap, and stays where it landed.
static func anchor(fx: Dictionary, progress: float) -> Vector2:
	return FxThrownArc.under(fx, minf(progress / FLIGHT, 1.0))


static func standing_size(fx: Dictionary) -> Vector2:
	return FxThrownArc.standing_size(fx) + Vector2(JAW, JAW)


## How far through the landing, 0..1.
static func _landed(progress: float) -> float:
	return (progress - FLIGHT) / (1.0 - FLIGHT)


static func _dust(canvas: CanvasItem, at: Vector2, t: float) -> void:
	var fade := 1.0 - FxKit.phase(t, 0.3, 1.0)
	Fx.ring(canvas, at, JAW * (1.2 + 1.8 * FxKit.ease_out(t)), 5.0, Color(DUST, 0.85 * fade))


static func _grit(canvas: CanvasItem, fx: Dictionary, at: Vector2, t: float) -> void:
	var fade := 1.0 - FxKit.phase(t, 0.3, 1.0)
	FxKit.sparks(canvas, at, Vector2.UP, PI * 1.2, 6, JAW * 2.0, t, 6.0, 2.0, DUST, fade, FxKit.seed_of(fx))


## An open trap at `at`, turned by `angle`: two steel jaws facing each other
## with teeth pointing in, hinged left and right, round a brass plate.
static func jaws(canvas: CanvasItem, at: Vector2, angle: float, alpha: float) -> void:
	if alpha <= 0.001:
		return
	for side in 2:
		var middle := angle + (PI * 0.5 if side == 0 else -PI * 0.5)
		canvas.draw_arc(at, JAW, middle - PI * 0.35, middle + PI * 0.35, 10, Color(DARK, alpha), 4.0 * Fx.S)
		canvas.draw_arc(at, JAW, middle - PI * 0.35, middle + PI * 0.35, 10, Color(STEEL, alpha), 2.0 * Fx.S)
		for i in TEETH:
			var tooth := middle - PI * 0.27 + PI * 0.54 * float(i) / float(TEETH - 1)
			Fx.line(canvas, Fx.polar(at, tooth, JAW), Fx.polar(at, tooth, JAW * 0.6), 2.0, Color(STEEL, alpha))
	Fx.dot(canvas, at, 5.0, Color(BRASS, alpha))
