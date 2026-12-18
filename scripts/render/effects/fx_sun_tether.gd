class_name FxSunTether
extends RefCounted

## SUN_TETHER (116): sunlight flowing from `pos` to `target`, a Sun Acolyte
## mending its altar. A faint warm thread joins the two, two strands braid
## round it (pinched to the line at both ends), motes of light run along the
## braid toward the target, and a small glow blooms where they arrive. Eases
## in, then out. Sunlit gold, or a palette from the server's colour.

const POINTS := 24
const MOTES := 10
## How long one mote takes to run the length of the tether, in milliseconds.
const RUN_MS := 420.0


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var from: Vector2 = fx["pos"]
	var to := FxKit.line_end(fx)
	var span := to - from
	if span.length() < 4.0:
		return
	var colours := FxSunCourt.palette(fx)
	var alpha := FxKit.phase(progress, 0.0, 0.15) * (1.0 - FxKit.phase(progress, 0.65, 1.0))
	if alpha <= 0.0:
		return
	var across := span.normalized().orthogonal()
	var amp := clampf(span.length() * 0.05, 3.0, 9.0)
	var flow := elapsed_ms / RUN_MS
	FxKit.glow_line(canvas, from, to, 3.0, colours[1], alpha * 0.5)
	for strand in 2:
		var points := PackedVector2Array()
		points.resize(POINTS + 1)
		for k in POINTS + 1:
			var u := float(k) / POINTS
			points[k] = _braid(from, span, across, amp, u, flow, strand)
		Fx.polyline(canvas, points, 5.0, Fx.fade(colours[2] if strand == 0 else colours[4], alpha * 0.75))
	for i in MOTES:
		var u := fmod(float(i) / MOTES + flow, 1.0)
		var spot := _braid(from, span, across, amp, u, flow, i % 2)
		FxSunCourt.pixel(canvas, spot, 4.0 + 2.0 * float(i % 3 == 0), Fx.fade(colours[0] if i % 2 == 0 else colours[1],
			alpha * sin(u * PI)))
	var bloom := 0.5 + 0.5 * sin(elapsed_ms * 0.02)
	CircleStamp.disc(canvas, to, 8.0 + 4.0 * bloom, Fx.fade(colours[2], alpha * 0.45))
	FxKit.glint(canvas, to, 10.0 + 4.0 * bloom, elapsed_ms * 0.004, colours[1], alpha)
	FxKit.glint(canvas, from, 6.0, -elapsed_ms * 0.004, colours[1], alpha * 0.7)


## A point `u` of the way along strand 0 or 1, swinging round the line,
## pinched to it at both ends.
static func _braid(from: Vector2, span: Vector2, across: Vector2, amp: float, u: float, flow: float,
		strand: int) -> Vector2:
	var swing := sin(u * TAU * 2.0 - flow * TAU + strand * PI) * amp * sin(u * PI)
	return from + span * u + across * swing
