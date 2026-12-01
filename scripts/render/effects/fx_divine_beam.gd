class_name FxDivineBeam
extends RefCounted

## DIVINE_BEAM (56): the heavy buffer's pillar of light. A golden column
## rising from the ground, taller than it is wide, in three layers -- a
## pale glow, a gold core and a white spine -- over a ground halo of a
## gold ring, a white one and a pale fill, with eight sparkles rising.
## The column fades slower than the halo.


## The column's height: 2.2 of the radius.
const GOLD := Color("ffd44c")
const PALE := Color("fff0a0")


static func beam_height(radius: float) -> float:
	return radius * 2.2


## The column's half-width: 0.35 of the radius, never under the web's
## 12 screen px (6 world).
static func beam_width(radius: float) -> float:
	return maxf(12.0 * Fx.S, radius * 0.35)


## Sparkle `i` of eight (x, y) and how far its rise has got (z, 0..1).
static func sparkle(at: Vector2, radius: float, i: int, progress: float) -> Vector3:
	var seed := i * 0.713
	var t := fmod(progress + seed, 1.0)
	var point := Fx.polar(at, seed * TAU, radius * (0.25 + 0.6 * fmod(seed * 11.0, 1.0)))
	return Vector3(point.x, point.y - t * radius * 0.7, t)


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	_column(canvas, fx, progress)
	_halo(canvas, fx, progress)
	_sparkles(canvas, fx, progress)


## The 2.5D view's halves of draw (FxStanding): the halo lies on the ground...
static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	_halo(canvas, fx, progress)


## ...and the column and its sparkles stand.
static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	_column(canvas, fx, progress)
	_sparkles(canvas, fx, progress)


## How far the standing half reaches: (half its width, its height).
static func standing_size(fx: Dictionary) -> Vector2:
	var radius: float = fx["radius"]
	return Vector2(maxf(beam_width(radius), radius * 0.85) + 8.0, beam_height(radius) + 8.0)


static func _column(canvas: CanvasItem, fx: Dictionary, progress: float) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = fx["radius"]
	var column := (1.0 - progress) * (1.0 - progress * 0.4)
	var height := beam_height(radius)
	var width := beam_width(radius)
	canvas.draw_rect(Rect2(at.x - width, at.y - height, width * 2.0, height), Color(PALE, column * 0.35))
	canvas.draw_rect(Rect2(at.x - width * 0.5, at.y - height, width, height), Color(GOLD, column * 0.65))
	canvas.draw_rect(Rect2(at.x - 3.0 * Fx.S, at.y - height, 6.0 * Fx.S, height), Color(Color.WHITE, column))


static func _halo(canvas: CanvasItem, fx: Dictionary, progress: float) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = fx["radius"]
	var alpha := 1.0 - progress
	Fx.ring(canvas, at, radius, 5.0, Color(GOLD, alpha * 0.9))
	Fx.ring(canvas, at, radius * 0.85, 3.0, Color(Color.WHITE, alpha))
	if radius > 0.0:
		CircleStamp.disc(canvas, at, radius * 0.7, Color(PALE, alpha * 0.45))


static func _sparkles(canvas: CanvasItem, fx: Dictionary, progress: float) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = fx["radius"]
	var alpha := 1.0 - progress
	for i in 8:
		var s := sparkle(at, radius, i, progress)
		var point := Vector2(s.x, s.y)
		Fx.dot(canvas, point, 3.0, Color(Color.WHITE, alpha * (1.0 - s.z)))
		Fx.dot(canvas, point, 5.0, Color(GOLD, alpha * (1.0 - s.z) * 0.8))
