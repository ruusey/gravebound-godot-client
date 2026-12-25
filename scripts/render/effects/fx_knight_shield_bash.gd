class_name FxKnightShieldBash
extends RefCounted

## KNIGHT_SHIELD_BASH (99): the Knight's shield driven into a foe. A crested
## heater shield, turned side-on to the bash, is thrust out from the knight's
## own body, growing as it goes, and drives on through the strike with a white
## flash and a glint across its face. Three crescent shockwaves burst off its
## front and roll on away from the knight, widening, with dust and steel chips
## thrown ahead of them; then three dazed stars wheel over the struck spot.
## Everything moves away from the knight: nothing swells in or bounces back.

const STEEL := Color("c3ccd8")
const STEEL_DARK := Color("6c7888")
const GOLD := Color("f2c14e")
const INK := Color("181a22")
const IVORY := Color("fff6e0")
const DUST := Color("9a8e7c")
const SHIELD := [Vector2(-0.5, -0.55), Vector2(0.5, -0.55), Vector2(0.5, -0.05), Vector2(0.3, 0.35),
	Vector2(0.0, 0.6), Vector2(-0.3, 0.35), Vector2(-0.5, -0.05)]
const SHIELD_SHADE := [Vector2(0.0, -0.55), Vector2(0.5, -0.55), Vector2(0.5, -0.05), Vector2(0.3, 0.35),
	Vector2(0.0, 0.6)]
const IMPACT := 0.2
## How narrow a shield bashed straight left or right looks, seen nearly side-on.
const SIDE_ON := 0.55
## How far in front of the knight's middle the thrust starts.
const ARM := 10.0


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = maxf(fx["radius"], 24.0)
	var dir := Fx.facing(fx)
	_dust(canvas, at, radius, dir, progress, FxKit.seed_of(fx))
	_flash(canvas, at, radius, progress)
	_shock(canvas, at, radius, dir, progress)
	FxKit.sparks(canvas, at, dir, 1.5, 9, radius * 1.4, FxKit.phase(progress, IMPACT, 0.7), 16.0, 3.0,
		STEEL, 1.0, FxKit.seed_of(fx) + 1)
	_slam(canvas, at, radius, dir, _thrust_from(fx, dir, radius), progress)
	_dazed(canvas, at + Vector2(0.0, -radius * 0.85), radius * 0.45, progress, elapsed_ms)


## Where the thrust leaves the knight, or just short of the strike when we never saw them.
static func _thrust_from(fx: Dictionary, dir: Vector2, radius: float) -> Vector2:
	var at: Vector2 = fx["pos"]
	var gap := at.distance_to(fx["origin"]) if fx.has("origin") else radius * 0.6 + ARM
	return at - dir * maxf(0.0, gap - ARM)


## A heater shield `size` across, point down, turned by `tilt`: a dark rim,
## a steel face shaded down its right half, a gold border and a gold cross.
## `width` below 1 narrows it, as if turned side-on.
static func shield(canvas: CanvasItem, at: Vector2, size: float, tilt: float, alpha: float, width := 1.0) -> void:
	if alpha <= 0.001:
		return
	Fx.polygon(canvas, _shape(SHIELD, at, size * 1.16, tilt, width), Color(INK, alpha * 0.9))
	Fx.polygon(canvas, _shape(SHIELD, at, size, tilt, width), Color(STEEL, alpha))
	Fx.polygon(canvas, _shape(SHIELD_SHADE, at, size, tilt, width), Color(STEEL_DARK, alpha * 0.6))
	FxBladeShapes.outline(canvas, _shape(SHIELD, at, size * 0.84, tilt, width), maxf(2.0, size * 0.07), Color(GOLD, alpha))
	var up := Vector2.UP.rotated(tilt)
	var side := Vector2.RIGHT.rotated(tilt) * width
	Fx.line(canvas, at - up * size * 0.36, at + up * size * 0.4, maxf(2.0, size * 0.09), Color(GOLD, alpha))
	Fx.line(canvas, at + up * size * 0.16 - side * size * 0.26, at + up * size * 0.16 + side * size * 0.26,
		maxf(2.0, size * 0.09), Color(GOLD, alpha))


static func _shape(unit: Array, at: Vector2, size: float, tilt: float, width: float) -> Array:
	var points: Array = []
	for corner: Vector2 in unit:
		points.append(at + (Vector2(corner.x * width, corner.y) * size).rotated(tilt))
	return points


## The shield thrust from the knight's body to the strike, growing on the way,
## then pressing on a little past it as it fades; a glint flares on the hit.
static func _slam(canvas: CanvasItem, at: Vector2, radius: float, dir: Vector2, from: Vector2, progress: float) -> void:
	var out := FxKit.ease_in(FxKit.phase(progress, 0.0, IMPACT))
	var press := FxKit.ease_out(FxKit.phase(progress, IMPACT, 0.6))
	var centre := from.lerp(at, out) + dir * radius * 0.22 * press
	var size := radius * 0.62 * lerpf(0.5, 1.0, out)
	var alpha := 1.0 - FxKit.phase(progress, 0.38, 0.62)
	var tilt := dir.x * 0.16
	shield(canvas, centre, size, tilt, alpha, lerpf(1.0, SIDE_ON, absf(dir.x)))
	var hit := FxKit.pulse(progress, IMPACT - 0.02, IMPACT + 0.03, 0.4)
	FxKit.glint(canvas, centre + Vector2(-size * 0.1, -size * 0.25).rotated(tilt), size * 0.9 * hit, 0.3, IVORY, hit)


## The hit: a white core and a wider gold bloom, gone by 42%.
static func _flash(canvas: CanvasItem, at: Vector2, radius: float, progress: float) -> void:
	var hit := FxKit.pulse(progress, IMPACT - 0.02, IMPACT + 0.02, 0.42)
	if hit <= 0.0:
		return
	CircleStamp.disc(canvas, at, radius * 0.75 * hit, Color(GOLD, hit * 0.35))
	CircleStamp.disc(canvas, at, radius * 0.4 * hit, Color(Color.WHITE, hit * 0.8))


## Three crescents bursting off the shield's front one after another, each
## bulging the way the bash went and widening as it rolls on from the knight.
static func _shock(canvas: CanvasItem, at: Vector2, radius: float, dir: Vector2, progress: float) -> void:
	for i in 3:
		var t := FxKit.phase(progress, IMPACT + i * 0.09, 0.72 + i * 0.09)
		if t <= 0.0 or t >= 1.0:
			continue
		var front := at + dir * radius * (0.3 + 1.0 * FxKit.ease_out(t))
		var half := radius * (0.28 + 0.4 * t)
		var fade := (1.0 - t) * (1.0 - i * 0.15)
		Fx.polygon(canvas, _crescent(front, dir, half, radius * 0.24), Color(STEEL, fade * 0.6))
		Fx.polygon(canvas, _crescent(front, dir, half * 0.92, radius * 0.09), Color(Color.WHITE, fade * 0.95))


## A crescent whose nose is at `nose`, bulging along `dir`: `half` to each tip
## across it, `thick` through the middle and nothing at the tips.
static func _crescent(nose: Vector2, dir: Vector2, half: float, thick: float) -> Array:
	var across := Vector2(-dir.y, dir.x)
	var outer: Array = []
	var inner: Array = []
	for k in 11:
		var side := k / 5.0 - 1.0
		var back := half * 0.7 * side * side
		outer.append(nose + across * half * side - dir * back)
		if k > 0 and k < 10:
			inner.push_front(nose + across * half * side - dir * (back + thick * (1.0 - side * side)))
	return outer + inner


## Dust kicked forward on the impact, puffs swelling as they skid out.
static func _dust(canvas: CanvasItem, at: Vector2, radius: float, dir: Vector2, progress: float, seed: int) -> void:
	var t := FxKit.phase(progress, IMPACT, 0.9)
	if t <= 0.0 or t >= 1.0:
		return
	var rng := FxKit.rng_seeded(seed)
	for i in 7:
		var heading := dir.rotated(rng.randf_range(-0.9, 0.9))
		var reach := radius * rng.randf_range(0.6, 1.3) * FxKit.ease_out(t)
		var size := radius * (0.12 + 0.18 * t) * rng.randf_range(0.7, 1.2)
		CircleStamp.disc(canvas, at + heading * reach, size, Color(DUST, (1.0 - t) * 0.4))


## Three gold stars wheeling in a flat ellipse over the struck spot.
static func _dazed(canvas: CanvasItem, at: Vector2, width: float, progress: float, elapsed_ms: int) -> void:
	var alpha := FxKit.phase(progress, 0.25, 0.4) * (1.0 - FxKit.phase(progress, 0.8, 1.0))
	if alpha <= 0.0:
		return
	for i in 3:
		var angle := elapsed_ms * 0.009 + TAU * i / 3.0
		var spot := at + Vector2(cos(angle) * width, sin(angle) * width * 0.35)
		var size := maxf(5.0, width * 0.4) * (0.8 + 0.2 * sin(angle))
		Fx.polygon(canvas, _star5(spot, size * 1.3, angle), Color(INK, alpha * 0.6))
		Fx.polygon(canvas, _star5(spot, size, angle), Color(GOLD, alpha))
		CircleStamp.disc(canvas, spot, size * 0.25, Color(Color.WHITE, alpha))


static func _star5(at: Vector2, size: float, turn: float) -> Array:
	var points: Array = []
	for k in 10:
		points.append(Fx.polar(at, turn + k * PI / 5.0 - PI * 0.5, size * (1.0 if k % 2 == 0 else 0.45)))
	return points
