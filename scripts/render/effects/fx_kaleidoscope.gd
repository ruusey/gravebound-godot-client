class_name FxKaleidoscope
extends RefCounted

## KALEIDOSCOPE (134): a great wheel of mirrored glass turning over the floor, `radius`
## across. Rings of facets turn against each other, opening out from the middle and
## folding away at the end.

const WEDGES := 12
const RINGS := [[0.16, 0.42], [0.42, 0.7], [0.7, 1.0]]


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = clampf(fx["radius"], 24.0, 420.0)
	var tones := FxPrism.tones(fx)
	var spin := elapsed_ms * 0.0006
	for index in RINGS.size():
		var open := FxKit.ease_out(FxKit.phase(progress, index * 0.07, 0.22 + index * 0.07))
		var gone := FxKit.phase(progress, 0.8 + (2 - index) * 0.04, 0.92 + (2 - index) * 0.04)
		var alpha := open * (1.0 - gone)
		if alpha <= 0.0:
			continue
		var inner: float = radius * RINGS[index][0]
		var outer: float = radius * lerpf(RINGS[index][0], RINGS[index][1], open)
		var turn := spin * (1.0 if index % 2 == 0 else -1.0) + index * 0.2
		for i in WEDGES:
			var angle := TAU * i / WEDGES + turn
			var half := PI / WEDGES
			var tone: Color = tones[(i / 2 + index) % tones.size()]
			var tip := Fx.polar(at, angle, outer)
			var left := Fx.polar(at, angle - half, inner + (outer - inner) * 0.35)
			var right := Fx.polar(at, angle + half, inner + (outer - inner) * 0.35)
			var root := Fx.polar(at, angle, inner)
			Fx.polygon(canvas, [root, left, tip], Fx.fade(tone, 0.34 * alpha))
			Fx.polygon(canvas, [root, tip, right], Fx.fade(FxGeneric.lighter(tone, 0.45), 0.24 * alpha))
			Fx.polyline(canvas, PackedVector2Array([left, tip, right]), 2.0, Fx.fade(FxGeneric.lighter(tone, 0.6), 0.8 * alpha))
	Fx.ring(canvas, at, radius * FxKit.ease_out(FxKit.phase(progress, 0.0, 0.3)), 4.0,
		Fx.fade(FxGeneric.lighter(tones[0], 0.5), 1.0 - FxKit.phase(progress, 0.85, 1.0)), 64)
