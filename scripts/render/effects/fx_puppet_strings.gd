class_name FxPuppetStrings
extends RefCounted

## PUPPET_STRINGS (130): glowing strings drawn taut from the hand (`pos`) to what it
## works (`target`), each swaying out of step, with beads of light running down them. They
## snap one after another at the end.

const STRINGS := 4


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var from: Vector2 = fx["pos"]
	var to := FxKit.line_end(fx)
	var tone := FxGeneric.colour_of(fx) if FxGeneric.custom(fx) else Color("ff6fb8")
	var side := (to - from).normalized().orthogonal()
	var drawn := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.12))
	for i in STRINGS:
		var snap := FxKit.phase(progress, 0.86 + i * 0.03, 0.91 + i * 0.03)
		if snap >= 1.0:
			continue
		var offset := (i - (STRINGS - 1) * 0.5) * 5.0
		var points := PackedVector2Array()
		for step in 11:
			var along := step / 10.0 * drawn
			var sway := sin(along * PI) * sin(elapsed_ms * 0.005 + i * 1.7) * 7.0
			points.append(from.lerp(to, along) + side * (offset * (0.35 + along) + sway))
		var alpha := 1.0 - snap
		Fx.polyline(canvas, points, 4.5, Color(tone, 0.28 * alpha))
		Fx.polyline(canvas, points, 1.7, Color(FxGeneric.lighter(tone, 0.65), alpha))
		var bead := fposmod(elapsed_ms * 0.0011 + i * 0.27, 1.0)
		if bead < drawn:
			var at := points[clampi(int(bead * 10.0), 0, 10)]
			FxKit.glint(canvas, at, 6.0, elapsed_ms * 0.004, tone, alpha)
