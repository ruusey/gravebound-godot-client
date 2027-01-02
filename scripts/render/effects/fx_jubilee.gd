class_name FxJubilee
extends RefCounted

## What the Midnight Jubilee's effects share: the carnival's paper colours and one
## scrap of paper turning over as it falls.

const PAPER := [Color("ff3d9a"), Color("1fd6c1"), Color("ffd23f"), Color("8a5cff"), Color("ff7a2f"), Color("fff6e0")]
const WARM := Color("ffe9a8")


## A scrap of paper `size` long at `at`, turning over: `turn` narrows and tilts it.
static func scrap(canvas: CanvasItem, at: Vector2, size: float, turn: float, colour: Color) -> void:
	var along := Vector2(cos(turn * 0.7), sin(turn * 0.7)) * size * 0.5
	var across := along.orthogonal() * 0.6 * absf(cos(turn))
	if across.length_squared() < 0.16:
		across = across.normalized() * 0.4 if across != Vector2.ZERO else Vector2(0.4, 0.0)
	Fx.polygon(canvas, [at - along - across, at + along - across, at + along + across, at - along + across],
		colour if cos(turn) > 0.0 else Color(colour.darkened(0.3), colour.a))


## The colours to draw in: the carnival's, or shades of the one the server sent.
static func papers(fx: Dictionary) -> Array:
	if not FxGeneric.custom(fx):
		return PAPER
	var base := FxGeneric.colour_of(fx)
	return [base, FxGeneric.lighter(base, 0.35), FxGeneric.lighter(base, 0.75), Color(base.darkened(0.3), base.a)]
