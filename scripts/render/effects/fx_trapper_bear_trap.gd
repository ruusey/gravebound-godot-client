class_name FxTrapperBearTrap
extends RefCounted

## TRAPPER_BEAR_TRAP (112): the Trapper's bear trap lobbed from `pos` to
## `target`. In flight, an open steel trap -- two jaws with teeth round a
## brass plate -- tumbles along a high arc behind a thin steel trail. It
## lands with a thud: a dust ring spreads, grit kicks up, and the jaws flash
## as they spring open, handing over to the trap's own sprite lying there.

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
	var t := (progress - FLIGHT) / (1.0 - FLIGHT)
	var fade := 1.0 - FxKit.phase(t, 0.3, 1.0)
	Fx.ring(canvas, to, JAW * (1.2 + 1.8 * FxKit.ease_out(t)), 5.0, Color(DUST, 0.85 * fade))
	FxKit.sparks(canvas, to, Vector2.UP, PI * 1.2, 6, JAW * 2.0, t, 6.0, 2.0, DUST, fade, FxKit.seed_of(fx))
	var flash := FxKit.pulse(t, 0.0, 0.15, 0.5)
	jaws(canvas, to, 0.0, flash)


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
