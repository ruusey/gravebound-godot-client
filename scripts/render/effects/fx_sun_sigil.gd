class_name FxSunSigil
extends RefCounted

## SUN_SIGIL (117): the Sun Court's ground telegraph, the warning before a
## SUN_HEX lands. The whole circle shows at once as a faint, flashing disc
## with its rim, so the danger reads from the first frame; over it a sun seal
## (FxSunCourt.seal) is traced on the sand, and a second disc fills in from
## the centre so the edge closes as the strike lands. In the last beat the
## seal flares. Sunlit gold, or the server's colour with gold notches.

const SEGMENTS := 48


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = fx["radius"]
	if radius <= 0.0:
		return
	var colours := FxSunCourt.palette(fx)
	var pulse := FxBeamWarning.pulse(elapsed_ms)
	var flare := FxKit.phase(progress, 0.85, 1.0)
	CircleStamp.disc(canvas, at, radius, Fx.fade(colours[1], 0.1 + 0.1 * pulse + 0.15 * flare))
	Fx.ring(canvas, at, radius, 2.0, Fx.fade(colours[2], 0.5 + 0.4 * pulse), SEGMENTS)
	var inner := radius * clampf(progress, 0.0, 1.0)
	if inner > 2.0:
		CircleStamp.disc(canvas, at, inner, Fx.fade(colours[1], 0.18))
	var drawn := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.6))
	FxSunCourt.seal(canvas, at, radius, drawn, elapsed_ms * 0.0008, colours, 0.85 + 0.15 * flare)
	if flare > 0.0:
		Fx.ring(canvas, at, radius * (1.0 - 0.08 * flare), 6.0, Fx.fade(colours[0], flare * pulse), SEGMENTS)
