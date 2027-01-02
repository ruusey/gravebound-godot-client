class_name FxAttunePulse
extends RefCounted

## ATTUNE_PULSE (133): a colour taking hold of someone. Six facets fold in from `radius`
## onto the spot and lock into a hexagon, which flashes and sinks away.

const SIDES := 6


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = clampf(fx["radius"], 14.0, 200.0)
	var tones := FxPrism.tones(fx)
	var close := FxKit.ease_in_out(FxKit.phase(progress, 0.0, 0.45))
	var fade := 1.0 - FxKit.phase(progress, 0.6, 1.0)
	var turn := (1.0 - close) * 1.6
	var lock := FxKit.pulse(progress, 0.4, 0.48, 0.95)
	for i in SIDES:
		var angle := TAU * i / SIDES + turn
		var middle := Fx.polar(at, angle, radius * (1.0 - 0.5 * close))
		var along := Vector2(cos(angle), sin(angle)).orthogonal() * radius * 0.29
		var inward := (at - middle).normalized() * radius * 0.2
		Fx.polygon(canvas, [middle + along, middle - along, middle - along * 0.6 + inward, middle + along * 0.6 + inward],
			Fx.fade(tones[i % 2], 0.75 * fade))
		Fx.line(canvas, middle + along, middle - along, 2.5, Color(1.0, 1.0, 1.0, 0.9 * fade))
	CircleStamp.disc(canvas, at, radius * 0.5, Fx.fade(tones[0], 0.4 * lock))
	Fx.ring(canvas, at, radius * (0.5 + 0.6 * FxKit.phase(progress, 0.45, 1.0)), 4.0, Fx.fade(tones[1], lock), 36)
