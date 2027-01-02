class_name FxPrismBeam
extends RefCounted

## PRISM_BEAM (131): a shaft of cut light from `pos` to `target`, `radius` half as wide
## (a thin one when it has none). A white core inside bands of colour that slide along it,
## with a star where it lands.

const BAND := 26.0


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var from: Vector2 = fx["pos"]
	var to := FxKit.line_end(fx)
	var length := from.distance_to(to)
	if length < 1.0:
		return
	var tones := FxPrism.tones(fx)
	var along := (to - from) / length
	var life := FxKit.phase(progress, 0.0, 0.05) * (1.0 - FxKit.phase(progress, 0.9, 1.0))
	var half: float = maxf(3.0, fx["radius"]) * (0.9 + 0.1 * sin(elapsed_ms * 0.02)) * life
	var side := along.orthogonal() * half
	Fx.line(canvas, from, to, half * 5.2, Fx.fade(tones[0], 0.16 * life))
	Fx.line(canvas, from, to, half * 3.4, Fx.fade(tones[0], 0.5 * life))
	var start := fposmod(elapsed_ms * 0.09, BAND)
	for i in int(length / BAND) + 1:
		var near := clampf(start + (i - 1) * BAND, 0.0, length)
		var far := clampf(near + BAND * 0.55, 0.0, length)
		if far - near < 1.0:
			continue
		Fx.polygon(canvas, [from + along * near - side * 0.72, from + along * far, from + along * near + side * 0.72],
			Fx.fade(tones[i % tones.size()], 0.85 * life))
	Fx.line(canvas, from, to, half * 1.1, Color(1.0, 1.0, 1.0, 0.95 * life))
	FxKit.glint(canvas, to, half * 5.0 + 6.0, elapsed_ms * 0.006, tones[0], life)
	FxKit.glint(canvas, from, half * 3.0 + 4.0, -elapsed_ms * 0.004, tones[0], life * 0.8)
