class_name FxHolyShieldBlock
extends RefCounted

## HOLY_SHIELD_BLOCK (113): a shot stopped by a holy arc shield, at the shot
## (`pos`), with the arc's middle as `target`. A white-gold burst and a
## turning four-point glint, a hexagon of light rippling out, and sparks
## thrown back the way the shot came.

const GOLD := Color("ffd860")
const PALE := Color("fff6d0")
const SIDES := 6


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var tint := colour if int(fx.get("color", 0)) != 0 else GOLD
	var back: Vector2 = at - FxKit.line_end(fx, -16.0)
	var dir := back.normalized() if back.length() > 0.5 else Vector2.UP
	var size: float = clampf(fx["radius"], 8.0, 32.0)
	var flash := 1.0 - FxKit.ease_out(progress)
	Fx.dot(canvas, at, size * 1.6 * flash, Color(PALE, 0.8 * flash))
	FxKit.glint(canvas, at, size * (0.9 + 1.1 * flash), progress * 3.0, PALE, flash)
	var ripple := size * (0.4 + 1.4 * FxKit.ease_out(progress))
	var hexagon := PackedVector2Array()
	for i in SIDES + 1:
		hexagon.append(Fx.polar(at, float(i) / SIDES * TAU + progress, ripple))
	canvas.draw_polyline(hexagon, Color(tint, 1.0 - progress), 2.0 * Fx.S + 1.0, true)
	FxKit.sparks(canvas, at, dir, 1.8, 7, size * 2.0, progress, 4.0, 1.5, tint, 1.0, FxKit.seed_of(fx))
