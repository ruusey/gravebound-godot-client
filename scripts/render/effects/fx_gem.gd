class_name FxGem
extends RefCounted

## What the weapon and armour gems' effects share (ICE_SHATTER, LUCKY_CRIT,
## CRUSHING_BLOW, STORM_ARC, BLOOD_SIPHON, THORN_LASH): each gem's palette, taken
## from its stone, and the pieces they fling. A palette runs light to dark.

const ICE := [Color("f4fdff"), Color("bfeaff"), Color("7cc6f5"), Color("3f86d6"), Color("23509c")]
const GOLD := [Color("fffbe0"), Color("ffe23d"), Color("ffb61e"), Color("c8780c")]
const VERMILION := [Color("fff0d8"), Color("ffa347"), Color("ff3b1e"), Color("9c1a10")]
const STORM := [Color("ffffff"), Color("ffe680"), Color("7f92ff"), Color("4254e8"), Color("232a90")]
const BLOOD := [Color("ffc9cf"), Color("ff4a63"), Color("d2003c"), Color("6d0424")]
const VINE := [Color("d2f5a0"), Color("6cc24a"), Color("1e7a3c"), Color("0f4424")]


## A broken-off splinter at `at`: `long` by `wide`, turned to `angle`, one face
## lit and the other in shade under a dark edge.
static func splinter(canvas: CanvasItem, at: Vector2, angle: float, long: float, wide: float,
		colours: Array, alpha: float) -> void:
	if alpha <= 0.001 or long < 1.0 or wide < 0.6:
		return
	var along := Vector2.from_angle(angle)
	var across := along.orthogonal()
	var tip := at + along * long * 0.55
	var tail := at - along * long * 0.45
	var near := at + across * wide * 0.5 - along * long * 0.12
	var far := at - across * wide * 0.5 - along * long * 0.05
	Fx.polygon(canvas, [tip, near, tail], Color(colours[1], alpha))
	Fx.polygon(canvas, [tip, tail, far], Color(colours[3], alpha))
	canvas.draw_line(tip, tail, Color(colours[0], alpha), maxf(0.8, wide * 0.16))


## Where a piece thrown from `from` along `heading` is at `t`: slowing outward and
## dropping `drop` by the end.
static func thrown(from: Vector2, heading: Vector2, reach: float, drop: float, t: float) -> Vector2:
	return from + heading * reach * FxKit.ease_out(t) + Vector2(0.0, drop * t * t)


## A jagged path from `from` to `to` in `steps`, kinked up to `kink` to either side.
static func jagged(from: Vector2, to: Vector2, steps: int, kink: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var across := (to - from).normalized().orthogonal()
	var points := PackedVector2Array([from])
	for i in range(1, steps):
		var t := float(i) / steps
		points.append(from.lerp(to, t) + across * rng.randf_range(-kink, kink) * (0.35 + 0.65 * sin(t * PI)))
	points.append(to)
	return points
