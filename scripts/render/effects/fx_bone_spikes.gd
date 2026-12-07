class_name FxBoneSpikes
extends RefCounted

## BONE_SPIKES (24): bone spikes bursting up through the ground. The earth
## darkens, then a few spikes punch up in the middle and a ring of taller
## ones erupts round the edge in a sweep, each a curved ivory fang with a
## dark edge and a shadowed side, overshooting its height as it breaks the
## surface and flinging clods of dirt off its base. They hold, then sink
## back into the ground over the last fifth.
##
## In the 2.5D view (FxStanding) the darkened earth and the hole under each
## spike lie on the floor, and the spikes and their clods stand up out of the
## ground across a billboard: each at its sideways place in the ring, the
## farther ones drawn first and a little smaller so the near ones stand over
## them.

const IVORY := Color("efe6c8")
const EDGE := Color("2a2216")
const DIRT := Color("3a2a18")
## A spike's own rise, as a fraction of the effect.
const RISE := 0.14
const SINK_FROM := 0.8


## Spikes round the edge: one per 8 units of radius, 6 to 10.
static func outer_count(radius: float) -> int:
	return clampi(int(radius / 8.0), 6, 10)


## Spikes inside the ring: half as many as round it, 3 or 4.
static func inner_count(radius: float) -> int:
	return clampi(outer_count(radius) / 2, 3, 4)


## Where spike `i` stands from the centre: the first outer_count round the
## edge at 85% of the radius, the rest a ring at 40% between them.
static func spike_offset(radius: float, i: int) -> Vector2:
	var outer := outer_count(radius)
	var wobble := 1.0 + 0.08 * sin(i * 2.9)
	if i < outer:
		return Fx.polar(Vector2.ZERO, i * TAU / outer - PI * 0.5, radius * 0.85 * wobble)
	var k := i - outer
	return Fx.polar(Vector2.ZERO, (k + 0.5) * TAU / inner_count(radius), radius * 0.40 * wobble)


## When spike `i` starts up: the inner ones together at once, the ring
## sweeping round from 6% to 24%.
static func delay(radius: float, i: int) -> float:
	var outer := outer_count(radius)
	return 0.06 + 0.18 * float(i) / outer if i < outer else 0.0


## How far up a spike is, 0..1.2: shooting up past full height over its
## RISE and settling back, then sinking from SINK_FROM.
static func rise(progress: float, start: float) -> float:
	var t := (progress - start) / RISE
	if t <= 0.0:
		return 0.0
	var up := sin(minf(t, 1.0) * PI * 0.5) + 0.2 * sin(minf(t, 1.5) / 1.5 * PI)
	return up * clampf((1.0 - progress) / (1.0 - SINK_FROM), 0.0, 1.0)


## Spike `i`'s full height in world units: about half the radius, 14 to
## 48 units, varied by a fifth either way.
static func spike_height(radius: float, i: int) -> float:
	return clampf(radius * 0.55, 14.0, 48.0) * (0.8 + 0.4 * fposmod(i * 0.683 * 7.0, 1.0))


## Every spike, back to front, so the nearer ones stand over the farther.
static func depth_order(radius: float) -> Array:
	var order := range(outer_count(radius) + inner_count(radius))
	order.sort_custom(func(a: int, b: int) -> bool: return spike_offset(radius, a).y < spike_offset(radius, b).y)
	return order


## A curved fang standing on `base`: `width` either side at the foot,
## `height` tall, its tip bent `lean` of its height sideways.
static func fang(base: Vector2, width: float, height: float, lean: float) -> Array:
	var bend := lean * height
	return [base + Vector2(-width, 0.0), base + Vector2(-width * 0.55 + bend * 0.35, -height * 0.5),
		base + Vector2(bend, -height), base + Vector2(width * 0.45 + bend * 0.3, -height * 0.55),
		base + Vector2(width, 0.0)]


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = maxf(fx["radius"], 16.0)
	var earth := _earth_alpha(progress)
	_earth(canvas, at, radius, earth)
	for i in depth_order(radius):
		var base := at + spike_offset(radius, i)
		_hole(canvas, base, radius, i, earth)
		_erupt(canvas, base, radius, i, progress, earth, 1.0)


## The 2.5D view's halves of draw (FxStanding): the darkened earth and the
## holes the spikes break out of lie on the floor...
static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = maxf(fx["radius"], 16.0)
	var earth := _earth_alpha(progress)
	_earth(canvas, at, radius, earth)
	for i in depth_order(radius):
		_hole(canvas, at + spike_offset(radius, i), radius, i, earth)


## ...and the spikes stand on the billboard's ground line, each at its
## sideways place in the ring. A billboard is one flat plane, so the ring's
## depth is told by drawing back to front and shrinking the far side a little.
static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = maxf(fx["radius"], 16.0)
	var earth := _earth_alpha(progress)
	for i in depth_order(radius):
		var offset := spike_offset(radius, i)
		var near := clampf(offset.y / (radius * 0.85), -1.0, 1.0)
		_erupt(canvas, at + Vector2(offset.x, 0.0), radius, i, progress, earth, 0.9 + 0.1 * near)


## How far the standing half reaches: (half its width, its height), the
## widest spike's foot and lean and the tallest one's overshoot.
static func standing_size(fx: Dictionary) -> Vector2:
	var radius: float = maxf(fx["radius"], 16.0)
	var tallest := clampf(radius * 0.55, 14.0, 48.0) * 1.2 * 1.2
	return Vector2(radius * 0.92 + tallest * 0.55 + 8.0, tallest + 8.0)


## How dark the earth is: in over the first 8%, out over the last fifth.
static func _earth_alpha(progress: float) -> float:
	return clampf(progress / 0.08, 0.0, 1.0) * clampf((1.0 - progress) / 0.2, 0.0, 1.0)


static func _earth(canvas: CanvasItem, at: Vector2, radius: float, a: float) -> void:
	CircleStamp.disc(canvas, at, radius * 1.05, Color(Color.BLACK, a * 0.28))
	CircleStamp.disc(canvas, at, radius * 0.6, Color(DIRT, a * 0.25))


## The dirt hole spike `i` breaks out of.
static func _hole(canvas: CanvasItem, base: Vector2, radius: float, i: int, a: float) -> void:
	CircleStamp.disc(canvas, base, spike_height(radius, i) * 0.22 * 1.5, Color(DIRT, a * 0.85))


## Spike `i` rising on `base`, `scale` times its size, and the dirt flung
## off it as it breaks through.
static func _erupt(canvas: CanvasItem, base: Vector2, radius: float, i: int, progress: float, a: float,
		scale: float) -> void:
	var start := delay(radius, i)
	var up := rise(progress, start)
	var height := spike_height(radius, i) * scale
	var width := height * 0.22
	# A spike barely out of the ground is a sliver the triangulator rejects.
	if height * up > 3.0:
		_spike(canvas, base, width, height * up, sin(i * 1.9) * 0.3, a)
	_clods(canvas, base, width, (progress - start) / (RISE * 2.0), a)


static func _spike(canvas: CanvasItem, base: Vector2, width: float, height: float, lean: float,
		a: float) -> void:
	Fx.polygon(canvas, fang(base + Vector2(0.6, 0.4), width + 1.4, height + 1.8, lean), Color(EDGE, a))
	Fx.polygon(canvas, fang(base, width, height, lean), Color(IVORY, a))
	var tip := base + Vector2(lean * height, -height)
	Fx.line(canvas, base + Vector2(width * 0.35, -1.0), tip.lerp(base, 0.12), 3.0, Color("b8a880", a))


## Dirt flung off a spike's base as it breaks through, for twice its rise.
static func _clods(canvas: CanvasItem, base: Vector2, width: float, t: float, a: float) -> void:
	if t <= 0.0 or t >= 1.0:
		return
	for k in 3:
		var angle := -PI * (0.15 + 0.35 * k)
		var spot := Fx.polar(base, angle, width * (1.0 + 3.0 * t)) + Vector2(0.0, 6.0 * t * t)
		Fx.dot(canvas, spot, 3.0, Color(DIRT, a * (1.0 - t)))
