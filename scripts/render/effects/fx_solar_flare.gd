class_name FxSolarFlare
extends RefCounted

## SOLAR_FLARE (119): the caster flaring like the sun. A corona of rays,
## alternately long gold and short ember, bursts out round a white-hot disc,
## holds while it slowly turns, and draws back in; two heat rings ripple out
## behind it. Sunlit gold, or a palette from the server's colour.

const RAYS := 12


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = clampf(fx["radius"], 16.0, 200.0)
	var colours := FxSunCourt.palette(fx)
	var reach := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.3)) * (1.0 - FxKit.ease_in(FxKit.phase(progress, 0.6, 1.0)))
	for wave_index in 2:
		var wave := Fx.wave(progress, 0.1 + wave_index * 0.18)
		if wave >= 0.0:
			Fx.ring(canvas, at, radius * (0.3 + 1.0 * wave), 5.0 * (1.0 - wave) + 1.0,
				Fx.fade(colours[4], 0.7 * (1.0 - wave)))
	if reach <= 0.0:
		return
	var heart := radius * 0.26
	var turn := elapsed_ms * 0.0012
	CircleStamp.disc(canvas, at, heart * (1.6 + 0.3 * reach), Fx.fade(colours[2], 0.3 * reach))
	for i in RAYS:
		var angle := turn + TAU * i / RAYS
		var long := i % 2 == 0
		var length := radius * (0.95 if long else 0.6) * reach
		var root := Fx.polar(at, angle, heart * 0.9)
		var tip := Fx.polar(at, angle, heart * 0.9 + length)
		var width := radius * (0.16 if long else 0.11)
		FxKit.taper(canvas, root, tip, width, 0.0, Fx.fade(colours[1] if long else colours[4], 0.9 * reach))
		FxKit.taper(canvas, root, Fx.polar(at, angle, heart * 0.9 + length * 0.6), width * 0.4, 0.0,
			Fx.fade(colours[0], reach))
	CircleStamp.disc(canvas, at, heart, Fx.fade(colours[1], reach))
	CircleStamp.disc(canvas, at, heart * 0.65, Fx.fade(colours[0], reach))
