class_name FxSpectralChain
extends RefCounted

## SPECTRAL_CHAIN (130): a chain of cold light drawn taut from `pos` to `target`. Its
## links turn edge-on by turns, a pulse of light runs along it, and at the end it parts
## and falls away. Ghost-pale, or the server's colour.

const LINK := 15.0
const MOST_LINKS := 48


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var from: Vector2 = fx["pos"]
	var to := FxKit.line_end(fx)
	var length := from.distance_to(to)
	if length < 2.0:
		return
	var tone := FxGeneric.colour_of(fx) if FxGeneric.custom(fx) else Color("9fe8c4")
	var bright := FxGeneric.lighter(tone, 0.7)
	var along := (to - from) / length
	var side := along.orthogonal()
	var links := clampi(int(length / LINK), 1, MOST_LINKS)
	var pitch := length / links
	var thrown := FxKit.phase(progress, 0.0, 0.08) * links
	var parting := FxKit.phase(progress, 0.88, 1.0)
	var alpha := 1.0 - parting
	Fx.line(canvas, from, from + along * pitch * minf(thrown, links), 9.0, Fx.fade(tone, 0.16 * alpha))
	var pulse := fposmod(elapsed_ms * 0.0013, 1.0) * links
	for i in links:
		if i > thrown:
			break
		var share := (i + 0.5) / links
		var sway := sin(share * PI) * sin(elapsed_ms * 0.006 + share * 7.0) * 2.5
		var at := from + along * pitch * (i + 0.5) + side * sway + Vector2(0.0, parting * parting * 22.0 * sin(share * PI))
		var near := clampf(1.0 - absf(i - pulse) / 2.5, 0.0, 1.0)
		var shine := Fx.fade(tone.lerp(Color.WHITE, near * 0.8), alpha)
		var half := along * pitch * 0.62
		if i % 2 == 1:
			Fx.line(canvas, at - half, at + half, 3.4, shine)
			continue
		var wide := side * 4.2
		Fx.polyline(canvas, PackedVector2Array([at - half, at - half * 0.5 + wide, at + half * 0.5 + wide, at + half,
			at + half * 0.5 - wide, at - half * 0.5 - wide, at - half]), 2.0, shine)
		Fx.line(canvas, at - half * 0.4 + wide, at + half * 0.4 + wide, 1.2, Fx.fade(bright, alpha))
