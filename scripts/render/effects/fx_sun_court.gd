class_name FxSunCourt
extends RefCounted

## What the Sun Court's effects share (SUN_TETHER, SUN_SIGIL, SUN_HEX,
## SOLAR_FLARE, ALTAR_SHATTER): a sunlit palette, the sand they throw up, and
## the sun seal they trace on the ground -- an outer ring with carved notches,
## a second ring inside it and a small sun with rays at its heart.

## [core, main, glow, deep, accent]: white-gold sunlight, for an effect sent no colour.
const SUN := [Color("fffbe8"), Color("ffd256"), Color("ffe9a0"), Color("b8741c"), Color("ff8a3c")]
## [light, mid, dark, shadow] sandstone and sand.
const SAND := [Color("f4e0a8"), Color("dcb66c"), Color("ae8444"), Color("6e5028")]
const NOTCHES := 12
const RAYS := 8


## The effect's palette: built from the server's colour, keeping the court's
## gold as the accent so a violet or cyan seal still reads as the sun's; else SUN.
static func palette(fx: Dictionary) -> Array:
	if not FxGeneric.custom(fx):
		return SUN
	var base := FxGeneric.colour_of(fx)
	return [FxGeneric.lighter(base, 0.85), base, FxGeneric.lighter(base, 0.5),
		Color(base.darkened(0.45), base.a), SUN[1]]


## A square pixel blob of `size` centred on `at`.
static func pixel(canvas: CanvasItem, at: Vector2, size: float, colour: Color) -> void:
	if colour.a > 0.001 and size > 0.0:
		canvas.draw_rect(Rect2(at - Vector2(size, size) * 0.5, Vector2(size, size)), colour)


## The sun seal of `radius` at `at`. `drawn` (0..1) is how far it has been
## traced: the outer ring sweeps round clockwise from the top, the notches
## cut in behind it, then the inner ring and the rays. `turn` spins the
## notches and rays; `alpha` fades the whole seal.
static func seal(canvas: CanvasItem, at: Vector2, radius: float, drawn: float, turn: float,
		colours: Array, alpha: float) -> void:
	if radius <= 2.0 or alpha <= 0.001 or drawn <= 0.0:
		return
	var sweep := clampf(drawn / 0.6, 0.0, 1.0)
	Fx.arc(canvas, at, -PI / 2.0, -PI / 2.0 + TAU * sweep, radius, maxi(4, int(48 * sweep)), 4.0,
		Fx.fade(colours[1], alpha))
	for i in NOTCHES:
		if float(i) / NOTCHES > sweep:
			break
		var angle := -PI / 2.0 + TAU * i / NOTCHES + turn
		if i % 2 == 0:
			Fx.line(canvas, Fx.polar(at, angle, radius * 0.82), Fx.polar(at, angle, radius * 0.96), 4.0,
				Fx.fade(colours[4], alpha))
		else:
			pixel(canvas, Fx.polar(at, angle, radius * 0.89), maxf(2.0, radius * 0.045), Fx.fade(colours[4], alpha))
	var inner := FxKit.phase(drawn, 0.35, 0.75)
	if inner > 0.0:
		Fx.ring(canvas, at, radius * 0.76, 2.0, Fx.fade(colours[3], alpha * inner), 40)
	var rays := FxKit.ease_out(FxKit.phase(drawn, 0.55, 1.0))
	if rays > 0.0:
		var heart := radius * 0.2
		CircleStamp.disc(canvas, at, heart, Fx.fade(colours[2], alpha * 0.45 * rays))
		Fx.ring(canvas, at, heart, 3.0, Fx.fade(colours[4], alpha * rays), 24)
		for i in RAYS:
			var angle := TAU * i / RAYS - turn * 0.5
			var reach := radius * (0.55 if i % 2 == 0 else 0.42) * rays
			FxKit.taper(canvas, Fx.polar(at, angle, heart * 1.3), Fx.polar(at, angle, heart * 1.3 + reach),
				maxf(2.0, radius * 0.08), 0.0, Fx.fade(colours[1], alpha * 0.85))
