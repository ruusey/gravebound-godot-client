class_name FxSmiteFlash
extends RefCounted

## SMITE_FLASH (29): a small holy strike. A gold cross of light with a
## white core -- the upright longer than the bar, which sits just above
## centre -- a white-and-gold burst at its heart, and four dark cracks
## running out across the ground on the diagonals. It only fades.


## The cross from its centre: x the half-bar, y the half-upright, z how
## far above centre the bar sits.
const GOLD := Color("ffd060")


static func arms(radius: float) -> Vector3:
	return Vector3(radius * 0.45, radius * 0.6, radius * 0.1)


## Crack `i` of four, on the diagonals, from 0.6 to 1.1 of the radius.
static func crack(at: Vector2, radius: float, i: int) -> PackedVector2Array:
	var angle := i * TAU / 4.0 + PI / 4.0
	return PackedVector2Array([Fx.polar(at, angle, radius * 0.6), Fx.polar(at, angle, radius * 1.1)])


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = fx["radius"]
	var alpha := 1.0 - progress
	_cross(canvas, at, radius, alpha)
	if radius > 0.0:
		CircleStamp.disc(canvas, at, radius * 0.35, Color(Color.WHITE, alpha * 0.75))
		CircleStamp.disc(canvas, at, radius * 0.55, Color(GOLD, alpha * 0.55))
	_cracks(canvas, at, radius, alpha)


## The 2.5D view's halves of draw (FxStanding): the cracks run across the
## ground...
static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	_cracks(canvas, fx["pos"], fx["radius"], 1.0 - progress)


## ...and the cross stands on its foot, its burst at the crossing.
static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var radius: float = fx["radius"]
	var alpha := 1.0 - progress
	var heart: Vector2 = fx["pos"] - Vector2(0.0, arms(radius).y)
	_cross(canvas, heart, radius, alpha)
	if radius > 0.0:
		CircleStamp.disc(canvas, heart, radius * 0.35, Color(Color.WHITE, alpha * 0.75))
		CircleStamp.disc(canvas, heart, radius * 0.55, Color(GOLD, alpha * 0.55))


## How far the standing half reaches: (half its width, its height).
static func standing_size(fx: Dictionary) -> Vector2:
	var span := arms(float(fx["radius"]))
	return Vector2(maxf(span.x, float(fx["radius"]) * 0.55) + 8.0, span.y * 2.0 + 8.0)


static func _cross(canvas: CanvasItem, at: Vector2, radius: float, alpha: float) -> void:
	var span := arms(radius)
	for layer in [[8.0, Color(GOLD, alpha)], [3.0, Color(Color.WHITE, alpha)]]:
		Fx.line(canvas, at - Vector2(0.0, span.y), at + Vector2(0.0, span.y), layer[0], layer[1])
		Fx.line(canvas, at + Vector2(-span.x, -span.z), at + Vector2(span.x, -span.z), layer[0], layer[1])


static func _cracks(canvas: CanvasItem, at: Vector2, radius: float, alpha: float) -> void:
	for i in 4:
		var ends := crack(at, radius, i)
		Fx.line(canvas, ends[0], ends[1], 3.0, Color("806020", alpha * 0.85))
