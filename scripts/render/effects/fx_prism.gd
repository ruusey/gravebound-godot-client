class_name FxPrism
extends RefCounted

## What the Prismatic Reliquary's effects share: the spectrum its crystals break light
## into, and one cut facet.

const SPECTRUM := [Color("ff5fa8"), Color("ff9f45"), Color("ffe45c"), Color("5cf2a0"), Color("3fd0ff"), Color("9a6bff")]


## The colours to draw in: the whole spectrum, or shades of the one the server sent.
static func tones(fx: Dictionary) -> Array:
	if not FxGeneric.custom(fx):
		return SPECTRUM
	var base := FxGeneric.colour_of(fx)
	return [base, FxGeneric.lighter(base, 0.3), FxGeneric.lighter(base, 0.6), Color(base.darkened(0.25), base.a)]


## A shard of crystal pointing along `angle`: two faces, one lit and one in shade.
static func shard(canvas: CanvasItem, at: Vector2, angle: float, length: float, width: float, tone: Color) -> void:
	var along := Vector2(cos(angle), sin(angle))
	var across := along.orthogonal() * width * 0.5
	var tip := at + along * length * 0.6
	var tail := at - along * length * 0.4
	Fx.polygon(canvas, [tip, at + across, tail], Color(FxGeneric.lighter(tone, 0.55), tone.a))
	Fx.polygon(canvas, [tip, tail, at - across], Color(tone.darkened(0.12), tone.a))
