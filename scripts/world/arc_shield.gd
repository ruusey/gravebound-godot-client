class_name ArcShield
extends RefCounted

## An ARC_SHIELD toggle's arc: the server's ServerArcShieldHelper geometry, so
## the arc drawn is the arc that blocks. It sits toward the aim point, between
## MIN_DISTANCE and the ability's range, keeps the same length at any distance
## (range x arcDegrees), and drifts after the aim at the ability's followMs pace.
##
## Drawn as a curved pane of blue holy light: a cutout of a cylinder round the
## caster. It glows and flickers, flowing bands run along it, crackles strike
## across it, motes rise off it, and fading ghosts trail where it just was. The
## flat view sees it from above as a glowing band; in 2.5D it stands up as a
## real curved wall (ArcShieldBoards), so which way it faces reads at a glance.

const MIN_DISTANCE := 20.0
const BLUE := Color("3fb4ff")
const DEEP := Color("5b4dff")
const ICE := Color("e0f6ff")
## The standing pane's sheet of light.
const SHEET := Color("1aa6ff")
const SEGMENTS := 16
## How long a ghost of the arc lingers behind it as it moves.
const TRAIL_MS := 220.0
## How far the arc must move before it leaves another ghost.
const TRAIL_STEP := 2.0
const CRACKLE_MS := 70
const MOTES := 5
## How tall the standing pane is in 2.5D, in world px.
const PANE_HEIGHT := 40.0
const BANDS := 3
## Rings that pulse out from the middle of the standing pane, alternately dark and light.
const PULSES := 4
const PULSE_MS := 1400.0
const PULSE_DARK := Color("1638c8")
const PULSE_LIGHT := Color("8fdcff")


## Where the arc's middle sits, unhurried, for a caster at `caster` aiming at `aim`.
static func centre(caster: Vector2, aim: Vector2, reach: float) -> Vector2:
	var offset := aim - caster
	var length := offset.length()
	var direction := Vector2.UP if length < 0.001 else offset / length
	return caster + direction * clampf(length, MIN_DISTANCE, maxf(MIN_DISTANCE, reach))


## Half the arc's angle, in radians, at `radius` from the caster.
static func half_span(reach: float, arc_degrees: float, radius: float) -> float:
	var length := reach * deg_to_rad(arc_degrees)
	return minf(PI, length / (2.0 * maxf(MIN_DISTANCE, radius)))


## Eases `own`'s "angle" and "distance" toward the aim, as the server does each tick.
static func follow(own: Dictionary, caster: Vector2, aim: Vector2, shape: Dictionary, delta_ms: float) -> void:
	var target := centre(caster, aim, float(shape["range"])) - caster
	var follow_ms := float(shape.get("follow", 0.0))
	if not own.has("angle") or follow_ms <= 0.0:
		own["angle"] = target.angle()
		own["distance"] = target.length()
		return
	var step := 1.0 - exp(-delta_ms / follow_ms)
	own["angle"] = float(own["angle"]) + angle_difference(float(own["angle"]), target.angle()) * step
	own["distance"] = lerpf(float(own["distance"]), target.length(), step)


## Every raised shield to draw: {caster, middle, shape, trail}. The local player's
## follows its own eased aim; the others sit where the server last put them.
static func shown(realm: RealmState) -> Array:
	var out := []
	var own: Dictionary = realm.abilities.local_shield
	if own.has("angle") and not own["shape"].is_empty() and realm.local.is_present():
		var caster := realm.local.render_centre()
		var middle := caster + Vector2.from_angle(float(own["angle"])) * float(own["distance"])
		out.append({"caster": caster, "middle": middle, "shape": own["shape"], "holder": own})
	for id in realm.abilities.shields:
		var other: Dictionary = realm.abilities.shields[id]
		if id == realm.local.id or other.get("shape", {}).is_empty():
			continue
		var player: Dictionary = realm.entities.players.get(id, {})
		if player.is_empty():
			continue
		var caster := realm.entities.render_position(player) + Vector2.ONE * float(player.get("size", 0)) * 0.5
		out.append({"caster": caster, "middle": other["pos"], "shape": other["shape"], "holder": other})
	return out


## Adds a ghost of the arc to its holder's trail when it has moved, and drops old ones.
static func remember(holder: Dictionary, caster: Vector2, middle: Vector2, now: int) -> Array:
	var trail: Array = holder.get("trail", [])
	holder["trail"] = trail
	while not trail.is_empty() and now - int(trail[0][2]) > TRAIL_MS:
		trail.pop_front()
	if trail.is_empty() or (trail[-1][1] as Vector2).distance_to(middle) >= TRAIL_STEP:
		trail.append([caster, middle, now])
	return trail


## How bright the shield is right now, about 0.6 to 1: a steady hum with a
## quicker shimmer and the odd dip, different for each shield.
static func flicker(now: int, seed: int = 0) -> float:
	var hum := 0.82 + 0.1 * sin(now * 0.013 + seed) + 0.08 * sin(now * 0.047 + seed * 2.0)
	var dip := 0.75 if (hash(int(now / 90) + seed) % 9) == 0 else 1.0
	return clampf(hum * dip, 0.0, 1.0)


## The flat view's arc round `caster` through `middle`.
static func draw(canvas: CanvasItem, caster: Vector2, middle: Vector2, shape: Dictionary, now: int,
		trail: Array = []) -> void:
	var radius := caster.distance_to(middle)
	if radius < 1.0:
		return
	var facing := (middle - caster).angle()
	var reach := float(shape["range"])
	var arc := float(shape["arc"])
	var half := half_span(reach, arc, radius)
	var thickness := float(shape["thickness"])
	var glow := flicker(now, int(caster.x))
	for ghost in trail:
		var age := 1.0 - float(now - int(ghost[2])) / TRAIL_MS
		var from: Vector2 = ghost[0]
		var to: Vector2 = ghost[1]
		var ghost_radius := from.distance_to(to)
		if age <= 0.0 or ghost_radius < 1.0 or to.distance_to(middle) < TRAIL_STEP:
			continue
		var ghost_facing := (to - from).angle()
		var ghost_half := half_span(reach, arc, ghost_radius)
		canvas.draw_arc(from, ghost_radius, ghost_facing - ghost_half, ghost_facing + ghost_half, SEGMENTS,
			Color(BLUE, 0.3 * age * age), thickness * (0.5 + 0.5 * age), true)
	var start := facing - half
	var end := facing + half
	canvas.draw_arc(caster, radius, start, end, SEGMENTS, Color(BLUE, 0.22 * glow), thickness + 10.0 * glow, true)
	canvas.draw_arc(caster, radius, start, end, SEGMENTS, Color(BLUE, 0.6 * glow), thickness, true)
	canvas.draw_arc(caster, radius - thickness * 0.25, start, end, SEGMENTS, Color(DEEP, 0.55 * glow),
		maxf(1.0, thickness * 0.15), true)
	canvas.draw_arc(caster, radius + thickness * 0.2, start, end, SEGMENTS, Color(ICE, 0.85 * glow),
		maxf(1.5, thickness * 0.25), true)
	_crackle(canvas, caster, radius, start, end, thickness, now)
	for i in MOTES:
		var lift := fmod(now * 0.0012 + float(i) / MOTES, 1.0)
		var along := lerpf(start, end, fmod(float(i) * 0.618 + 0.13, 1.0))
		var at := caster + Vector2.from_angle(along) * (radius + thickness * 0.5 + lift * 12.0)
		canvas.draw_circle(at, 1.6 * (1.0 - lift) + 0.6, Color(ICE, 1.0 - lift))
	for tip in [start, end]:
		canvas.draw_circle(caster + Vector2.from_angle(tip) * radius, thickness * 0.3 + glow, Color(ICE, 0.9 * glow))


## The 2.5D floor under the standing pane: its foot as a faint glowing line, and
## the ghosts trailing behind it.
static func footprint(canvas: CanvasItem, caster: Vector2, middle: Vector2, shape: Dictionary) -> void:
	var radius := caster.distance_to(middle)
	if radius < 1.0:
		return
	var facing := (middle - caster).angle()
	var half := half_span(float(shape["range"]), float(shape["arc"]), radius)
	var thickness := float(shape["thickness"])
	canvas.draw_arc(caster, radius, facing - half, facing + half, SEGMENTS, Color(BLUE, 0.25), thickness + 6.0, true)
	canvas.draw_arc(caster, radius, facing - half, facing + half, SEGMENTS, Color(ICE, 0.6), 2.0, true)


## Points along the arc from one tip to the other, each [world point, u 0..1].
static func along(caster: Vector2, middle: Vector2, shape: Dictionary, steps: int = SEGMENTS) -> Array:
	var radius := caster.distance_to(middle)
	var facing := (middle - caster).angle()
	var half := half_span(float(shape["range"]), float(shape["arc"]), radius)
	var out := []
	for i in steps + 1:
		var u := float(i) / steps
		out.append([caster + Vector2.from_angle(lerpf(facing - half, facing + half, u)) * radius, u])
	return out


## How long the arc is along its curve, in world px: the same at any distance.
static func length(shape: Dictionary) -> float:
	return float(shape["range"]) * deg_to_rad(float(shape["arc"]))


## The standing pane unrolled flat, filling (0, 0) to `size` with the floor along
## the bottom edge: a see-through blue sheet, brightest near the floor, with a
## bright rim, flowing bands across it, dark and light rings pulsing out from its
## middle, crackles and rising motes, all flickering.
static func pane(canvas: CanvasItem, size: Vector2, now: int, seed: int = 0) -> void:
	var glow := flicker(now, seed)
	var top := Color(SHEET, 0.62 * glow)
	var bottom := Color(SHEET.lightened(0.2), 0.85 * glow)
	canvas.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y)]),
		PackedColorArray([top, top, bottom, bottom]))
	var steps := 12
	for band in BANDS:
		var points := PackedVector2Array()
		var drift := fmod(now * 0.0004 + band * 0.31, 1.0)
		var row := size.y * (0.22 + 0.26 * band + 0.06 * sin(now * 0.002 + band))
		for i in steps + 1:
			var u := float(i) / steps
			points.append(Vector2(u * size.x, row + sin((u + drift) * TAU) * size.y * 0.06))
		canvas.draw_polyline(points, Color(DEEP, 0.75 * glow), 2.0, true)
		canvas.draw_polyline(points, Color(BLUE, 0.35 * glow), 5.0, true)
	_pulses(canvas, size, now, glow)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(now / CRACKLE_MS) + seed
	for bolt in 2:
		var points := PackedVector2Array()
		var y0 := rng.randf_range(0.2, 0.8) * size.y
		for k in 7:
			points.append(Vector2(size.x * k / 6.0, clampf(y0 + rng.randf_range(-0.12, 0.12) * size.y, 0.0, size.y)))
		canvas.draw_polyline(points, Color(ICE, 0.55 * glow), 1.2, true)
	for i in MOTES:
		var lift := fmod(now * 0.0009 + float(i) / MOTES, 1.0)
		var x := size.x * fmod(float(i) * 0.618 + 0.21, 1.0)
		canvas.draw_circle(Vector2(x, size.y * (1.0 - lift)), 1.6, Color(ICE, 1.0 - lift))
	var rim := Color(ICE, 0.9 * glow)
	canvas.draw_rect(Rect2(Vector2.ZERO, size), Color(BLUE, 0.5 * glow), false, 5.0)
	canvas.draw_rect(Rect2(Vector2.ZERO, size), rim, false, 1.5)
	canvas.draw_line(Vector2(0.0, size.y - 1.0), Vector2(size.x, size.y - 1.0), Color(ICE, glow), 3.0)


## Rings born at the middle of the pane that widen out past its corners, dark
## and light blue in turn, fading as they go; the pane's edge cuts them off.
static func _pulses(canvas: CanvasItem, size: Vector2, now: int, glow: float) -> void:
	var middle := size * 0.5
	var reach := middle.length()
	for ring in PULSES:
		var t := fmod(now / PULSE_MS + float(ring) / PULSES, 1.0)
		var radius := reach * t
		if radius < 0.5:
			continue
		var colour := PULSE_DARK if ring % 2 == 0 else PULSE_LIGHT
		var fade := (1.0 - t) * minf(1.0, t * 6.0)
		canvas.draw_arc(middle, radius, 0.0, TAU, 32, Color(colour, 0.75 * fade * glow), 2.5 + 1.5 * (1.0 - t), true)


## Two jagged sparks running along the band, re-struck every CRACKLE_MS.
static func _crackle(canvas: CanvasItem, caster: Vector2, radius: float, start: float, end: float,
		thickness: float, now: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(now / CRACKLE_MS) ^ int(caster.x * 7.0 + caster.y * 13.0)
	for bolt in 2:
		var points := PackedVector2Array()
		var from := rng.randf_range(0.0, 0.5)
		for k in 6:
			var angle := lerpf(start, end, from + 0.5 * float(k) / 5.0)
			points.append(caster + Vector2.from_angle(angle) * (radius + rng.randf_range(-1.0, 1.0) * thickness * 0.7))
		canvas.draw_polyline(points, Color(ICE, 0.8), 1.2, true)
