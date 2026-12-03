class_name ArcShield
extends RefCounted

## An ARC_SHIELD toggle's arc: the server's ServerArcShieldHelper geometry, so
## the arc drawn is the arc that blocks. It sits toward the aim point, between
## MIN_DISTANCE and the ability's range, keeps the same length at any distance
## (range x arcDegrees), and drifts after the aim at the ability's followMs pace.
##
## Drawn as holy magic: a pulsing gold band with a white-hot core, crackles
## running along it, motes lifting off it, and fading ghosts of where it just
## was. In 2.5D it stands up as a billboard curtain over a faint floor line.

const MIN_DISTANCE := 20.0
const GOLD := Color("ffd860")
const PALE := Color("fff6d0")
const SEGMENTS := 16
## How long a ghost of the arc lingers behind it as it moves.
const TRAIL_MS := 220.0
## How far the arc must move before it leaves another ghost.
const TRAIL_STEP := 2.0
const CRACKLE_MS := 70
const MOTES := 5
## The standing curtain's height in 2.5D, in world px.
const RAISED_HEIGHT := 40.0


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
	var pulse := 0.5 + 0.5 * sin(now * 0.008)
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
			Color(GOLD, 0.3 * age * age), thickness * (0.5 + 0.5 * age), true)
	var start := facing - half
	var end := facing + half
	canvas.draw_arc(caster, radius, start, end, SEGMENTS, Color(GOLD, 0.16 + 0.1 * pulse), thickness + 8.0 + 4.0 * pulse, true)
	canvas.draw_arc(caster, radius, start, end, SEGMENTS, Color(GOLD, 0.7), thickness, true)
	canvas.draw_arc(caster, radius, start, end, SEGMENTS, Color(PALE, 0.55 + 0.45 * pulse), maxf(1.5, thickness * 0.3), true)
	_crackle(canvas, caster, radius, start, end, thickness, now)
	for i in MOTES:
		var lift := fmod(now * 0.0012 + float(i) / MOTES, 1.0)
		var along := lerpf(start, end, fmod(float(i) * 0.618 + 0.13, 1.0))
		var at := caster + Vector2.from_angle(along) * (radius + thickness * 0.5 + lift * 12.0)
		canvas.draw_circle(at, 1.6 * (1.0 - lift) + 0.6, Color(PALE, 1.0 - lift))
	for tip in [start, end]:
		canvas.draw_circle(caster + Vector2.from_angle(tip) * radius, thickness * 0.35 + pulse, Color(PALE, 0.9))


## The 2.5D floor's faint line under the standing curtain.
static func footprint(canvas: CanvasItem, caster: Vector2, middle: Vector2, shape: Dictionary) -> void:
	var radius := caster.distance_to(middle)
	if radius < 1.0:
		return
	var facing := (middle - caster).angle()
	var half := half_span(float(shape["range"]), float(shape["arc"]), radius)
	canvas.draw_arc(caster, radius, facing - half, facing + half, SEGMENTS, Color(GOLD, 0.45),
		maxf(2.0, float(shape["thickness"]) * 0.4), true)


## How far the arc reaches left and right of its middle across the screen, for a
## camera whose right is `camera_right`: (left, right), at least half its thickness.
static func across(caster: Vector2, middle: Vector2, shape: Dictionary, camera_right: Vector2) -> Vector2:
	var radius := caster.distance_to(middle)
	var facing := (middle - caster).angle()
	var half := half_span(float(shape["range"]), float(shape["arc"]), radius)
	var least := float(shape["thickness"]) * 0.5
	var left := least
	var right := least
	for tip in [facing - half, facing + half]:
		var offset := (caster + Vector2.from_angle(tip) * radius - middle).dot(camera_right)
		left = maxf(left, -offset)
		right = maxf(right, offset)
	return Vector2(left, right)


## The standing curtain on a billboard canvas: the floor at y 0, up toward -y,
## spanning -`extent.x` to `extent.y` across. A see-through dome of gold light,
## brightest at the ground, with a glowing rim, light sweeping up through it,
## faint crackles and motes rising off it.
static func raised(canvas: CanvasItem, extent: Vector2, now: int) -> void:
	var pulse := 0.5 + 0.5 * sin(now * 0.008)
	var left := -extent.x
	var right := extent.y
	var rim := _dome(left, right, 1.0)
	var pane := PackedVector2Array([Vector2(left, 0.0)])
	pane.append_array(rim)
	pane.append(Vector2(right, 0.0))
	var colours := PackedColorArray([Color(GOLD, 0.34)])
	for point in rim:
		colours.append(Color(GOLD, lerpf(0.34, 0.06 + 0.06 * pulse, -point.y / RAISED_HEIGHT)))
	colours.append(Color(GOLD, 0.34))
	canvas.draw_polygon(pane, colours)
	for k in 2:
		var rise := fmod(now * 0.0009 + k * 0.5, 1.0)
		canvas.draw_polyline(_dome(left, right, rise), Color(PALE, 0.45 * (1.0 - rise)), 1.5, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(now / CRACKLE_MS)
	for bolt in 2:
		var points := PackedVector2Array()
		var x0 := rng.randf_range(left * 0.7, right * 0.7)
		for k in 5:
			points.append(Vector2(x0 + rng.randf_range(-5.0, 5.0), -RAISED_HEIGHT * 0.8 * float(k) / 4.0))
		canvas.draw_polyline(points, Color(Color.WHITE, 0.35), 1.0, true)
	canvas.draw_polyline(rim, Color(GOLD, 0.3 + 0.15 * pulse), 7.0 + 3.0 * pulse, true)
	canvas.draw_polyline(rim, Color(PALE, 0.75 + 0.25 * pulse), 2.0, true)
	canvas.draw_line(Vector2(left, 0.0), Vector2(right, 0.0), Color(GOLD, 0.6), 3.0, true)
	for i in MOTES:
		var lift := fmod(now * 0.0009 + float(i) / MOTES, 1.0)
		var x := lerpf(left, right, fmod(float(i) * 0.618 + 0.21, 1.0))
		canvas.draw_circle(Vector2(x, -RAISED_HEIGHT * lift * 1.15), 1.6, Color(PALE, 1.0 - lift))


## The dome's outline from `left` to `right`, `height` of the full RAISED_HEIGHT:
## tallest in the middle, about two thirds as tall at the sides.
static func _dome(left: float, right: float, height: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var steps := 14
	for i in steps + 1:
		var u := float(i) / steps
		var side := 2.0 * u - 1.0
		points.append(Vector2(lerpf(left, right, u), -RAISED_HEIGHT * height * sqrt(maxf(0.0, 1.0 - side * side * 0.55))))
	return points


## Two jagged sparks running along the band, re-struck every CRACKLE_MS.
static func _crackle(canvas: CanvasItem, caster: Vector2, radius: float, start: float, end: float,
		thickness: float, now: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(now / CRACKLE_MS) ^ int(caster.x * 7.0 + caster.y * 13.0)
	for bolt in 2:
		var points := PackedVector2Array()
		var from := rng.randf_range(0.0, 0.5)
		for k in 6:
			var along := lerpf(start, end, from + 0.5 * float(k) / 5.0)
			points.append(caster + Vector2.from_angle(along) * (radius + rng.randf_range(-1.0, 1.0) * thickness * 0.7))
		canvas.draw_polyline(points, Color(Color.WHITE, 0.75), 1.2, true)
