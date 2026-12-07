class_name FxBadgeUnlock
extends RefCounted

## BADGE_UNLOCK (115): a badge earned, around the player who earned it, seen
## by the whole realm -- the quest fountain's grander sibling. A white flash
## and two shock rings (gold, then violet), slow-turning god rays and a pillar
## of light over the player, a fountain of sparks, three fireworks bursting
## overhead one after another, confetti tumbling down through it all, and a
## crown of stars circling the head. Everything is seeded by index, so a
## scripted render draws the same frame twice.
##
## In the 2.5D view (FxStanding) the flash, the shock rings and the god rays
## lie on the floor round the player, and the pillar, the fountain, the
## fireworks, the confetti and the crown stand up over them.

const GOLD := Color("ffd040")
const WHITE_HOT := Color("fff6d0")
const VIOLET := Color("b070ff")
const CYAN := Color("70e0ff")
const OUTLINE := Color("2a1030")
const CONFETTI_COLOURS := [Color("ffd040"), Color("ff5a6e"), Color("70e0ff"), Color("8cf07a"), Color("b070ff"), Color("ffffff")]
const RAYS := 16
const FOUNTAIN_SPARKS := 72
const CONFETTI := 54
const CROWN_STARS := 6
const FLASH := 0.22
## Each firework: [seconds in, offset from the player, colour].
const FIREWORKS := [[0.45, Vector2(-42.0, -72.0), GOLD], [1.05, Vector2(46.0, -84.0), VIOLET],
	[1.65, Vector2(0.0, -116.0), CYAN]]
const FIREWORK_SPARKS := 26
const FIREWORK_LIFE := 1.1
const GRAVITY := 160.0


static func noise(i: int, salt: int) -> float:
	return FxQuestComplete.noise(i, salt + 40)


## 0 -> 1 over the first `rise` of the effect, 1 -> 0 over its last `fall`.
static func envelope(progress: float, rise: float, fall: float) -> float:
	return clampf(progress / rise, 0.0, 1.0) * clampf((1.0 - progress) / fall, 0.0, 1.0)


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = fx["radius"]
	var seconds := elapsed_ms / 1000.0
	_rays(canvas, at, radius, progress, seconds)
	_pillar(canvas, at, at + Vector2(0.0, 4.0), radius, progress, seconds)
	_shock(canvas, at, radius, seconds)
	_overhead(canvas, at, radius, progress, seconds)


## The 2.5D view's halves of draw (FxStanding): the god rays, the flash and
## the shock rings lie on the floor...
static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = fx["radius"]
	var seconds := elapsed_ms / 1000.0
	_rays(canvas, at, radius, progress, seconds)
	_shock(canvas, at, radius, seconds)


## ...and the rest stands: the pillar from the player's feet, and the
## fountain, fireworks, confetti and crown placed from their middle, so the
## crown still circles the head rather than the knees.
static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var foot: Vector2 = fx["pos"]
	var at := foot - Vector2(0.0, FxStanding.BODY_MID)
	var radius: float = fx["radius"]
	var seconds := elapsed_ms / 1000.0
	_pillar(canvas, at, foot, radius, progress, seconds)
	_overhead(canvas, at, radius, progress, seconds)


## How far the standing half reaches: (half its width, its height). The
## fountain's widest sparks land about 210px out; the last firework bursts
## about 180 over the middle, the pillar and the confetti reach 2.4 and 1.9
## radii.
static func standing_size(fx: Dictionary) -> Vector2:
	var radius: float = fx["radius"]
	return Vector2(maxf(215.0, radius * 1.5 + 16.0), FxStanding.BODY_MID + maxf(190.0, radius * 2.4 + 8.0))


## Everything thrown up over the player's middle `at`: the fountain, the
## fireworks, the confetti and the crown.
static func _overhead(canvas: CanvasItem, at: Vector2, radius: float, progress: float, seconds: float) -> void:
	_fountain(canvas, at, seconds)
	for i in FIREWORKS.size():
		_firework(canvas, at, i, seconds)
	_confetti(canvas, at, radius, seconds, progress)
	_crown(canvas, at, progress, seconds)


static func _shock(canvas: CanvasItem, at: Vector2, radius: float, seconds: float) -> void:
	if seconds < FLASH:
		var k := seconds / FLASH
		CircleStamp.disc(canvas, at, radius * 0.75 * (1.0 - k * 0.4), Color(WHITE_HOT, 0.7 * (1.0 - k)))
	for wave in 2:
		var t := (seconds - wave * 0.18) / 0.7
		if t <= 0.0 or t >= 1.0:
			continue
		var colour := GOLD if wave == 0 else VIOLET
		Fx.ring(canvas, at, radius * 1.6 * sqrt(t), 5.0 - wave * 1.5, Color(colour, 0.9 * (1.0 - t)))


## Long thin wedges of light turning slowly round the player.
static func _rays(canvas: CanvasItem, at: Vector2, radius: float, progress: float, seconds: float) -> void:
	var strength := envelope(progress, 0.08, 0.35)
	if strength <= 0.0:
		return
	var turn := seconds * 0.35
	for i in RAYS:
		var angle := turn + i * TAU / RAYS
		var length := radius * (1.1 + 0.45 * sin(seconds * 3.0 + i * 1.7)) * (1.0 if i % 2 == 0 else 0.7)
		var spread := 0.07
		var colour := Color(GOLD if i % 2 == 0 else WHITE_HOT, 0.22 * strength)
		Fx.polygon(canvas, [at, Fx.polar(at, angle - spread, length), Fx.polar(at, angle + spread, length)], colour)


## A column of light rising from the player, brightest at its core: from
## `foot` up to 2.4 radii over `at`, the player's middle.
static func _pillar(canvas: CanvasItem, at: Vector2, foot: Vector2, radius: float, progress: float,
		seconds: float) -> void:
	var strength := envelope(progress, 0.06, 0.45) * (0.85 + 0.15 * sin(seconds * 9.0))
	if strength <= 0.0:
		return
	var height := radius * 2.4
	for layer in 3:
		var half := 10.0 - layer * 3.5
		var alpha := (0.16 + layer * 0.12) * strength
		var colour := GOLD if layer < 2 else WHITE_HOT
		Fx.polygon(canvas, [foot + Vector2(-half, 0.0), foot + Vector2(half, 0.0), at + Vector2(half * 0.4, -height),
			at + Vector2(-half * 0.4, -height)], Color(colour, alpha))


static func _fountain(canvas: CanvasItem, at: Vector2, seconds: float) -> void:
	for i in FOUNTAIN_SPARKS:
		var spark := FxQuestComplete.fountain_spark(i)
		var launch: float = spark[0] * 1.6
		var age: float = seconds - launch
		var life: float = spark[3] * 1.2
		if age <= 0.0 or age >= life:
			continue
		var t := age / life
		var speed: float = spark[2] * 1.25
		var colour := Color(FxQuestComplete.spark_colour(t), 1.0 - t * t)
		if i % 4 == 0:
			colour = Color(VIOLET.lerp(WHITE_HOT, 0.3), colour.a)
		var head := FxQuestComplete.arc_point(at, spark[1], speed, age)
		var tail := FxQuestComplete.arc_point(at, spark[1], speed, maxf(0.0, age - 0.06))
		Fx.line(canvas, tail, head, 4.0, Color(OUTLINE, colour.a * 0.45))
		Fx.line(canvas, tail, head, 2.2, colour)
		Fx.dot(canvas, head, 2.8 if i % 3 else 3.4, colour)


## One firework: a white bloom, then sparks flung out in a sphere that sag and fade.
static func _firework(canvas: CanvasItem, at: Vector2, index: int, seconds: float) -> void:
	var spec: Array = FIREWORKS[index]
	var age: float = seconds - float(spec[0])
	if age <= 0.0 or age >= FIREWORK_LIFE:
		return
	var centre: Vector2 = at + spec[1]
	var colour: Color = spec[2]
	var t := age / FIREWORK_LIFE
	if age < 0.12:
		CircleStamp.disc(canvas, centre, 14.0 * (1.0 - age / 0.12), Color(WHITE_HOT, 0.85))
	for i in FIREWORK_SPARKS:
		var heading := i * TAU / FIREWORK_SPARKS + noise(i + index * 50, 1) * 0.2
		var speed := 70.0 + noise(i + index * 50, 2) * 40.0
		var reach := speed * (1.0 - pow(1.0 - minf(age / 0.6, 1.0), 2.0)) * 0.6
		var point := Fx.polar(centre, heading, reach) + Vector2(0.0, 0.5 * GRAVITY * age * age * 0.5)
		var trail := Fx.polar(centre, heading, reach * 0.75) + Vector2(0.0, 0.5 * GRAVITY * age * age * 0.4)
		var spark := Color(colour.lerp(WHITE_HOT, 0.4 * (1.0 - t)), 1.0 - t)
		Fx.line(canvas, trail, point, 2.0, Color(spark, spark.a * 0.6))
		Fx.dot(canvas, point, 2.2, spark)


## Paper squares thrown up then fluttering down, each turning as it falls.
static func _confetti(canvas: CanvasItem, at: Vector2, radius: float, seconds: float, progress: float) -> void:
	var fade := clampf((1.0 - progress) / 0.25, 0.0, 1.0)
	for i in CONFETTI:
		var start := 0.25 + noise(i, 3) * 0.9
		var age := seconds - start
		if age <= 0.0:
			continue
		var x := (noise(i, 4) - 0.5) * radius * 3.0 + sin(age * 3.0 + i) * 10.0
		var y := -radius * 1.9 + noise(i, 5) * 30.0 + age * (34.0 + noise(i, 6) * 26.0)
		if y > radius * 0.6:
			continue
		var centre := at + Vector2(x, y)
		var spin := age * (4.0 + noise(i, 7) * 5.0)
		var w := 3.2 * absf(cos(spin))
		var h := 2.2
		var colour: Color = CONFETTI_COLOURS[i % CONFETTI_COLOURS.size()]
		Fx.polygon(canvas, [centre + Vector2(-w, -h), centre + Vector2(w, -h), centre + Vector2(w, h),
			centre + Vector2(-w, h)], Color(colour, fade))


## Four-point stars circling over the head, twinkling.
static func _crown(canvas: CanvasItem, at: Vector2, progress: float, seconds: float) -> void:
	var strength := envelope(progress, 0.1, 0.3)
	if strength <= 0.0:
		return
	var centre := at + Vector2(0.0, -20.0)
	for i in CROWN_STARS:
		var angle := seconds * 1.8 + i * TAU / CROWN_STARS
		var point := centre + Vector2(cos(angle) * 18.0, sin(angle) * 6.0)
		var twinkle := 0.6 + 0.4 * sin(seconds * 10.0 + i * 2.0)
		var arm := 4.0 * twinkle
		var colour := Color(WHITE_HOT if i % 2 else GOLD, strength)
		Fx.dot(canvas, point, 2.6, Color(OUTLINE, strength * 0.5))
		Fx.line(canvas, point - Vector2(arm, 0.0), point + Vector2(arm, 0.0), 1.6, colour)
		Fx.line(canvas, point - Vector2(0.0, arm), point + Vector2(0.0, arm), 1.6, colour)
		Fx.dot(canvas, point, 1.4, colour)
