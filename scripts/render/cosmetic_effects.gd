class_name CosmeticEffects
extends RefCounted

## Cosmetic effects -- players call them Auras -- drawn around players. Each worn
## cosmetic-effects.json entry is a stack of layers: "glow" (a pulsing soft halo), "light"
## (SceneLighting places those), "particles", "arcs" (lightning off the body), "ring" (rings
## that keep swelling out of the body, or collapsing into it) and "orbit" (little planets
## circling the body). Purely visual, and not status effects: StatusTint and StatusChips
## draw those.
##
## Most particles live in world space, so a moving player leaves them behind; "buzz" ones
## (flies) keep to their owner, and glows and arcs follow the body. Everything is drawn
## behind the bodies: the flat view draws it all in one CosmeticEffectLayer under them; the
## 2.5D view lays what lies on the ground (footprints, flattened rings) on its floor and
## stands the rest up behind each wearer (AuraBoards).

const MAX_PARTICLES := 1600
## How many worn effects of one player are drawn; the server allows the same.
const MAX_WORN := 3
## A hitch doesn't release a burst of particles at once.
const MAX_BACKLOG := 4.0
const MAX_STEP := 0.05
## Where a layer's "anchor" sits, as a fraction of the body size below the centre.
const ANCHORS := {"feet": 0.42, "centre": 0.0, "head": -0.45}
const MOTIONS := {"rise": 0, "fall": 1, "drift": 2, "swirl": 3, "inward": 4, "ooze": 5, "still": 6, "buzz": 7}
const RISE := 0
const FALL := 1
const DRIFT := 2
const SWIRL := 3
const INWARD := 4
const OOZE := 5
const STILL := 6
const BUZZ := 7
const SHAPES := {"dot": 0, "heart": 1, "sparkle": 2, "fly": 3, "footprint": 4, "snowflake": 5}
const DOT := 0
const HEART := 1
const SPARKLE := 2
const FLY := 3
const FOOTPRINT := 4
const SNOWFLAKE := 5
const HEART_MASK := [".##.##.", "#######", "#######", ".#####.", "..###..", "...#..."]
const SPARKLE_MASK := ["...#...", "...#...", "..###..", "#######", "..###..", "...#...", "...#..."]
## Toes up: drawn turned to the way the wearer walks.
const FOOTPRINT_MASK := [".##.", "####", "####", "####", ".##.", "....", ".##.", ".##."]
const SNOWFLAKE_MASK := ["#..#..#", ".#.#.#.", "..###..", "#######", "..###..", ".#.#.#.", "#..#..#"]
## Points round a ring or an orbit's path.
const RING_POINTS := 40
const ARC_HALO_ALPHA := 0.35
## The id the Wardrobe preview's wearer goes by (real player ids are random longs, never this).
const PREVIEW_ID := 1

static var _heart: ImageTexture
static var _sparkle: ImageTexture
static var _footprint: ImageTexture
static var _snowflake: ImageTexture

var state: RealmState
var content: GameData
var time := 0.0

var count := 0
var px := PackedFloat32Array()
var py := PackedFloat32Array()
var vx := PackedFloat32Array()
var vy := PackedFloat32Array()
var life := PackedFloat32Array()
var max_life := PackedFloat32Array()
var size_start := PackedFloat32Array()
var size_end := PackedFloat32Array()
var phase := PackedFloat32Array()
## How far a particle is turned, in radians (a footprint faces the way its maker walked).
var turn := PackedFloat32Array()
var tint := PackedColorArray()
var shape := PackedByteArray()
var motion := PackedByteArray()
## The player a "buzz" particle keeps to (its px/py are offsets from that player's centre); 0 otherwise.
var owner := PackedInt64Array()
## The player whose Aura shed the particle, and where they stood then (a board draws how far
## they have walked from it on the floor, and the particle's own drift up the board).
var source := PackedInt64Array()
var ax := PackedFloat32Array()
var ay := PackedFloat32Array()

## Player id -> {"centre", "size", "ids", "heading", "acc": {layer key -> backlog},
## "arcs": {layer key -> bolts}, "foot": {layer key -> which side steps next}, "seen"}.
var players := {}
var rng := RandomNumberGenerator.new()
var _colours := {}


func _init() -> void:
	for array in [px, py, vx, vy, life, max_life, size_start, size_end, phase, turn, ax, ay]:
		array.resize(MAX_PARTICLES)
	tint.resize(MAX_PARTICLES)
	shape.resize(MAX_PARTICLES)
	motion.resize(MAX_PARTICLES)
	owner.resize(MAX_PARTICLES)
	source.resize(MAX_PARTICLES)


func clear() -> void:
	count = 0
	players.clear()


## One frame: moves the particles, then has every wearer in `view` emit.
func advance(delta: float, view: Rect2) -> void:
	time += delta
	_step(minf(delta, MAX_STEP))
	if state == null or content == null:
		return
	var show_others := state.settings.is_on("show_other_players") and state.settings.is_on("show_other_auras")
	var reach := view.grow(96.0)
	for id in state.entities.players:
		var player: Dictionary = state.entities.players[id]
		var ids: Array = player.get("cosmetic_effect_ids", [])
		if ids.is_empty():
			continue
		var is_local: bool = id == state.local.id
		if not is_local and not show_others:
			continue
		var size := float(player.get("size", GameConstants.PLAYER_SIZE))
		var centre: Vector2 = state.local.render_centre() if is_local \
			else state.entities.render_position(player) + Vector2(size, size) * 0.5
		if not reach.has_point(centre):
			continue
		_wear(id, ids, centre, size, _is_moving(player, is_local), delta)
	for id in players.keys():
		if players[id]["seen"] != time:
			players.erase(id)


## The Wardrobe's preview: one wearer, `ids`, standing at `centre` while the ground scrolls
## by `scroll` px a second, so trails stream away as if they walked.
func preview(delta: float, ids: Array, centre: Vector2, size: float, scroll: Vector2) -> void:
	time += delta
	var step := minf(delta, MAX_STEP)
	_step(step)
	for i in count:
		if owner[i] == 0:
			px[i] += scroll.x * step
			py[i] += scroll.y * step
	if content != null:
		# The wearer stands still while the ground scrolls, so they walk against the scroll.
		_wear(PREVIEW_ID, ids, centre, size, scroll != Vector2.ZERO, delta, -scroll.normalized())


## `heading` is the way the wearer walks; left out, it is worked out from how they moved.
func _wear(id: int, ids: Array, centre: Vector2, size: float, moving: bool, delta: float,
		heading := Vector2.ZERO) -> void:
	var record: Dictionary = players.get(id, {})
	if record.is_empty():
		record = {"acc": {}, "arcs": {}, "foot": {}, "heading": Vector2.DOWN, "centre": centre}
		players[id] = record
	if heading != Vector2.ZERO:
		record["heading"] = heading
	elif centre.distance_squared_to(record["centre"]) > 0.01:
		record["heading"] = (centre - Vector2(record["centre"])).normalized()
	record["centre"] = centre
	record["size"] = size
	record["seen"] = time
	record["ids"] = ids
	for i in mini(ids.size(), MAX_WORN):
		var effect_id := int(ids[i])
		var layers: Array = content.cosmetic_effect(effect_id).get("layers", [])
		for j in layers.size():
			var layer: Dictionary = layers[j]
			var key := effect_id * 64 + j
			match String(layer.get("type", "")):
				"particles":
					_emit(id, record, key, layer, centre, size, moving, delta)
				"arcs":
					_arc(record, key, layer, size)


func _is_moving(player: Dictionary, is_local: bool) -> bool:
	if is_local:
		return state.local.moving
	var snapshots: Array = player.get("snaps", [])
	return not snapshots.is_empty() and snapshots[-1]["vel"].length_squared() > 0.0001


func _emit(id: int, record: Dictionary, key: int, layer: Dictionary, centre: Vector2, size: float,
		moving: bool, delta: float) -> void:
	var rate := float(layer.get("rate", 0.0))
	if moving:
		rate += float(layer.get("movingRate", 0.0))
	var backlog: float = minf(float(record["acc"].get(key, 0.0)) + rate * delta, MAX_BACKLOG)
	var due := int(backlog)
	record["acc"][key] = backlog - due
	# A "stride" lays the particles left and right of the way the wearer walks, by turns: footsteps.
	var stride := float(layer.get("stride", 0.0))
	var heading: Vector2 = record["heading"]
	for k in due:
		var step := Vector2.ZERO
		if stride > 0.0:
			var left: bool = record["foot"].get(key, false)
			record["foot"][key] = not left
			step = heading.orthogonal() * stride * (0.5 if left else -0.5)
		_spawn(id, layer, centre + step, size, heading.angle() + PI * 0.5)


## `facing` is how far a shape that faces the way of travel (a footprint) is turned.
func _spawn(id: int, layer: Dictionary, centre: Vector2, size: float, facing := 0.0) -> void:
	if count >= MAX_PARTICLES:
		return
	var i := count
	count += 1
	var colours: Array = layer.get("colors", [])
	tint[i] = colour(colours[rng.randi() % colours.size()]) if not colours.is_empty() else Color.WHITE
	tint[i].a *= float(layer.get("alpha", 1.0))
	var seconds := maxf(0.05, float(layer.get("lifeMs", 1000)) / 1000.0)
	life[i] = seconds * rng.randf_range(0.8, 1.2)
	max_life[i] = life[i]
	size_start[i] = float(layer.get("size", 4.0))
	size_end[i] = float(layer.get("sizeEnd", size_start[i]))
	phase[i] = rng.randf() * TAU
	shape[i] = SHAPES.get(String(layer.get("shape", "dot")), DOT)
	motion[i] = MOTIONS.get(String(layer.get("motion", "drift")), DRIFT)
	owner[i] = 0
	source[i] = id
	ax[i] = centre.x
	ay[i] = centre.y
	turn[i] = facing if shape[i] == FOOTPRINT else 0.0
	var spread := float(layer.get("spread", 8.0))
	var speed := float(layer.get("speed", 10.0))
	var anchor := centre + Vector2(0.0, size * float(ANCHORS.get(String(layer.get("anchor", "centre")), 0.0)))
	var angle := rng.randf() * TAU
	var at := anchor + Vector2.from_angle(angle) * spread * sqrt(rng.randf())
	var velocity := Vector2.ZERO
	match motion[i]:
		RISE:
			velocity = Vector2(rng.randf_range(-0.25, 0.25) * speed, -speed * rng.randf_range(0.7, 1.2))
		FALL:
			velocity = Vector2(rng.randf_range(-0.3, 0.3) * speed, speed * rng.randf_range(0.7, 1.2))
		DRIFT:
			velocity = Vector2.from_angle(rng.randf() * TAU) * speed * rng.randf_range(0.3, 1.0)
		SWIRL:
			velocity = Vector2.from_angle(angle + PI * 0.5) * speed
		INWARD:
			at = anchor + Vector2.from_angle(angle) * spread
			velocity = (anchor - at) / life[i]
		OOZE:
			at = anchor + Vector2.from_angle(angle) * spread * rng.randf_range(0.6, 1.0)
			velocity = Vector2.from_angle(angle) * speed * 0.4 + Vector2(0.0, speed * 0.2)
		BUZZ:
			# Kept as an offset from the owner, so the swarm goes where they go.
			owner[i] = id
			at = at - centre
			velocity = Vector2.from_angle(rng.randf() * TAU) * speed
	px[i] = at.x
	py[i] = at.y
	vx[i] = velocity.x
	vy[i] = velocity.y


func _step(delta: float) -> void:
	var i := 0
	while i < count:
		life[i] -= delta
		if life[i] <= 0.0 or (owner[i] != 0 and not players.has(owner[i])):
			_remove(i)
			continue
		match motion[i]:
			RISE, FALL:
				px[i] += sin(time * 2.5 + phase[i]) * 4.0 * delta
			SWIRL:
				var turned := Vector2(vx[i], vy[i]).rotated(2.4 * delta)
				vx[i] = turned.x
				vy[i] = turned.y - 6.0 * delta
			DRIFT:
				vx[i] *= 1.0 - 1.5 * delta
				vy[i] *= 1.0 - 1.5 * delta
			OOZE:
				vy[i] += 30.0 * delta
				vx[i] *= 1.0 - 2.0 * delta
			BUZZ:
				# Jinks at random, pulled back toward the body so it circles it.
				vx[i] += (rng.randf_range(-1.0, 1.0) * 900.0 - px[i] * 14.0) * delta
				vy[i] += (rng.randf_range(-1.0, 1.0) * 900.0 - py[i] * 14.0) * delta
				vx[i] *= 1.0 - 2.5 * delta
				vy[i] *= 1.0 - 2.5 * delta
		px[i] += vx[i] * delta
		py[i] += vy[i] * delta
		i += 1


func _remove(i: int) -> void:
	count -= 1
	if i == count:
		return
	px[i] = px[count]
	py[i] = py[count]
	vx[i] = vx[count]
	vy[i] = vy[count]
	life[i] = life[count]
	max_life[i] = max_life[count]
	size_start[i] = size_start[count]
	size_end[i] = size_end[count]
	phase[i] = phase[count]
	turn[i] = turn[count]
	tint[i] = tint[count]
	shape[i] = shape[count]
	motion[i] = motion[count]
	owner[i] = owner[count]
	source[i] = source[count]
	ax[i] = ax[count]
	ay[i] = ay[count]


## Lightning: every intervalMs, by `chance`, `count` jagged bolts out from the body, shown
## for the first part of the interval so they flicker.
func _arc(record: Dictionary, key: int, layer: Dictionary, size: float) -> void:
	var entry: Dictionary = record["arcs"].get(key, {})
	if entry.is_empty():
		entry = {"next": 0.0, "until": 0.0, "bolts": []}
		record["arcs"][key] = entry
	if time < float(entry["next"]):
		return
	var interval := maxf(0.03, float(layer.get("intervalMs", 150)) / 1000.0)
	entry["next"] = time + interval
	entry["until"] = time + interval * 0.6
	var bolts: Array = []
	if rng.randf() < float(layer.get("chance", 1.0)):
		for b in int(layer.get("count", 1)):
			bolts.append(_bolt(layer, size))
	entry["bolts"] = bolts


func _bolt(layer: Dictionary, size: float) -> PackedVector2Array:
	var angle := rng.randf() * TAU
	var start := Vector2.from_angle(angle) * size * 0.3
	var direction := Vector2.from_angle(angle + rng.randf_range(-0.5, 0.5))
	var across := direction.orthogonal()
	var length := float(layer.get("length", 24.0)) * rng.randf_range(0.6, 1.0)
	var segments := maxi(2, int(layer.get("segments", 5)))
	var jag := float(layer.get("jag", 5.0))
	var points := PackedVector2Array()
	for s in segments + 1:
		var along := start + direction * length * float(s) / segments
		var wobble := 0.0 if s == 0 or s == segments else rng.randf_range(-jag, jag)
		points.append(along + across * wobble)
	return points


## Which part of the Auras a pass draws: all of it (the flat view), what lies on the ground
## (the 2.5D floor), one wearer's standing rest (a 2.5D board behind them), or the near half
## of their orbits (a 2.5D board in front of them).
enum Part { ALL, GROUND, STANDING, FRONT }


## Every Aura in `view`, whole: the flat view draws this under the bodies.
func draw(canvas: CanvasItem, view: Rect2) -> int:
	var drawn := 0
	for id in players:
		if view.grow(64.0).has_point(players[id]["centre"]):
			drawn += _draw_layers(canvas, players[id], Part.ALL)
	return drawn + _draw_particles(canvas, view, Part.ALL)


## What lies on the ground -- footprints and flattened rings -- for the 2.5D floor.
func draw_ground(canvas: CanvasItem, view: Rect2) -> int:
	var drawn := 0
	for id in players:
		if view.grow(64.0).has_point(players[id]["centre"]):
			drawn += _draw_layers(canvas, players[id], Part.GROUND)
	return drawn + _draw_particles(canvas, view, Part.GROUND)


## The rest of wearer `id`'s Aura, as the flat view draws it round them, for a board that
## stands behind them. A particle they left behind is drawn where the floor it was shed on
## shows on screen (`floor_turn` turns a floor offset into a screen one), plus its own drift.
func draw_standing(canvas: CanvasItem, id: int, view: Rect2, floor_turn: Transform2D) -> int:
	var record: Dictionary = players.get(id, {})
	if record.is_empty():
		return 0
	return _draw_layers(canvas, record, Part.STANDING) \
		+ _draw_particles(canvas, view, Part.STANDING, id, floor_turn)


## The near half of wearer `id`'s orbits, path and planets, for a 2.5D board in front of
## them: there the planets pass in front of the body, a true orbit (the flat view keeps them
## behind it, as every Aura).
func draw_front(canvas: CanvasItem, id: int) -> int:
	var record: Dictionary = players.get(id, {})
	return 0 if record.is_empty() else _draw_layers(canvas, record, Part.FRONT)


## Whether wearer `id` wears an Aura with an orbit, which needs a board in front of them too.
func wears_orbit(id: int) -> bool:
	var ids: Array = players.get(id, {}).get("ids", [])
	for i in mini(ids.size(), MAX_WORN):
		for layer: Dictionary in content.cosmetic_effect(int(ids[i])).get("layers", []):
			if String(layer.get("type", "")) == "orbit":
				return true
	return false


## Rings flattened onto the ground lie on it; the rest stands round the body.
static func on_ground(layer: Dictionary) -> bool:
	return String(layer.get("type", "")) == "ring" and float(layer.get("squash", 1.0)) < 1.0


func _draw_layers(canvas: CanvasItem, record: Dictionary, part: Part) -> int:
	var drawn := 0
	var centre: Vector2 = record["centre"]
	var size := float(record["size"])
	var ids: Array = record["ids"]
	for i in mini(ids.size(), MAX_WORN):
		var effect_id := int(ids[i])
		var layers: Array = content.cosmetic_effect(effect_id).get("layers", [])
		for j in layers.size():
			var layer: Dictionary = layers[j]
			if part != Part.ALL and on_ground(layer) != (part == Part.GROUND):
				continue
			if part == Part.FRONT and String(layer.get("type", "")) != "orbit":
				continue
			match String(layer.get("type", "")):
				"glow":
					_draw_glow(canvas, layer, centre, size)
					drawn += 1
				"arcs":
					drawn += _draw_arcs(canvas, layer, record["arcs"].get(effect_id * 64 + j, {}), centre)
				"ring":
					drawn += _draw_rings(canvas, layer, centre, size)
				"orbit":
					drawn += _draw_orbit(canvas, layer, centre, part)
	return drawn


func _draw_glow(canvas: CanvasItem, layer: Dictionary, centre: Vector2, size: float) -> void:
	var radius := float(layer.get("radius", size))
	var pulse := maxf(0.1, float(layer.get("pulseSeconds", 1.6)))
	var depth := clampf(float(layer.get("pulseDepth", 0.3)), 0.0, 1.0)
	var wave := 0.5 + 0.5 * sin(time * TAU / pulse)
	var tinted := colour(layer.get("color", "#ffffff"))
	tinted.a = minf(1.0, tinted.a * float(layer.get("alpha", 0.5)) * (1.0 - depth + depth * wave))
	radius *= 1.0 + depth * 0.15 * wave
	canvas.draw_texture_rect(ParticleRenderer.soft_dot(),
		Rect2(centre - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, tinted)


func _draw_arcs(canvas: CanvasItem, layer: Dictionary, entry: Dictionary, centre: Vector2) -> int:
	if entry.is_empty() or time > float(entry["until"]):
		return 0
	var core := colour(layer.get("color", "#ffffff"))
	var halo := colour(layer.get("glowColor", layer.get("color", "#ffffff")))
	halo.a *= ARC_HALO_ALPHA
	var width := float(layer.get("width", 1.5))
	for bolt: PackedVector2Array in entry["bolts"]:
		var placed := PackedVector2Array()
		for point in bolt:
			placed.append(centre + point)
		canvas.draw_polyline(placed, halo, width * 3.0)
		canvas.draw_polyline(placed, core, width)
	return entry["bolts"].size()


## `count` rings, spaced evenly in time, each swelling from `startRadius` to `radius` over
## `periodMs` ("out"), or shrinking from `radius` to `startRadius` ("in"), fading in and out.
## A `squash` under 1 flattens them onto the ground.
func _draw_rings(canvas: CanvasItem, layer: Dictionary, centre: Vector2, size: float) -> int:
	var period := maxf(0.1, float(layer.get("periodMs", 1500)) / 1000.0)
	var inner := float(layer.get("startRadius", 0.0))
	var outer := float(layer.get("radius", size))
	var rings := maxi(1, int(layer.get("count", 1)))
	var inward := String(layer.get("direction", "out")) == "in"
	var squash := float(layer.get("squash", 1.0))
	var width := float(layer.get("width", 1.5))
	var at := centre + Vector2(0.0, size * float(ANCHORS.get(String(layer.get("anchor", "centre")), 0.0)))
	var base := colour(layer.get("color", "#ffffff"))
	base.a *= float(layer.get("alpha", 0.8))
	for k in rings:
		var t := fposmod(time / period + float(k) / rings, 1.0)
		var radius := lerpf(inner, outer, 1.0 - t if inward else t)
		var tinted := base
		tinted.a *= sin(t * PI)
		canvas.draw_polyline(ellipse(at, radius, radius * squash, 0.0, TAU), tinted, width)
	return rings


## Planets on a tilted orbit round the body, the far ones first so the near ones pass over
## them. Each is lit on the side facing the wearer. A STANDING pass draws only the far half
## of the orbit (path and planets), a FRONT pass only the near half; ALL draws both.
func _draw_orbit(canvas: CanvasItem, layer: Dictionary, centre: Vector2, part := Part.ALL) -> int:
	var tilt := float(layer.get("tilt", 0.45))
	# The far half runs over the top of the ellipse (PI to TAU), the near half under it.
	var from := PI if part == Part.STANDING else 0.0
	var to := PI if part == Part.FRONT else TAU
	if layer.has("pathColor"):
		var path := colour(layer["pathColor"])
		for body: Dictionary in layer.get("bodies", []):
			var reach := float(body.get("radius", 24.0))
			canvas.draw_polyline(ellipse(centre, reach, reach * tilt, from, to), path, 1.0)
	var placed: Array = []
	for body: Dictionary in layer.get("bodies", []):
		var angle := TAU * (time * 1000.0 / maxf(100.0, float(body.get("periodMs", 4000)))
			+ float(body.get("phase", 0.0)))
		var reach := float(body.get("radius", 24.0))
		var offset := Vector2(cos(angle) * reach, sin(angle) * reach * tilt)
		if (part == Part.STANDING and offset.y > 0.0) or (part == Part.FRONT and offset.y <= 0.0):
			continue
		placed.append([offset, body])
	placed.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	for planet: Array in placed:
		_draw_planet(canvas, planet[1], centre + planet[0], (planet[0] as Vector2).normalized())
	return placed.size()


func _draw_planet(canvas: CanvasItem, body: Dictionary, at: Vector2, outward: Vector2) -> void:
	var radius := float(body.get("size", 6.0)) * 0.5
	if body.has("glow"):
		var halo := colour(body["glow"])
		canvas.draw_texture_rect(ParticleRenderer.soft_dot(),
			Rect2(at - Vector2.ONE * radius * 2.4, Vector2.ONE * radius * 4.8), false, halo)
	var ring := String(body.get("ring", ""))
	var ring_tilt := 0.32
	if not ring.is_empty():
		# The ring's far half goes behind the planet, its near half in front.
		canvas.draw_polyline(ellipse(at, radius * 1.9, radius * 1.9 * ring_tilt, PI, TAU), colour(ring), 1.0)
	canvas.draw_circle(at, radius, colour(body.get("shade", body.get("color", "#888888"))))
	canvas.draw_circle(at - outward * radius * 0.3, radius * 0.72, colour(body.get("color", "#cccccc")))
	canvas.draw_rect(Rect2((at - outward * radius * 0.5 - Vector2(radius, radius) * 0.25).floor(), Vector2.ONE),
		Color(1, 1, 1, 0.75))
	if not ring.is_empty():
		canvas.draw_polyline(ellipse(at, radius * 1.9, radius * 1.9 * ring_tilt, 0.0, PI), colour(ring), 1.0)
	if body.has("moon"):
		var moon: Dictionary = body["moon"]
		var turned := TAU * time * 1000.0 / maxf(100.0, float(moon.get("periodMs", 1500)))
		var reach := float(moon.get("radius", radius + 4.0))
		canvas.draw_circle(at + Vector2(cos(turned) * reach, sin(turned) * reach * 0.5),
			float(moon.get("size", 2.0)) * 0.5, colour(moon.get("color", "#dddddd")))


## The points of an ellipse round `at` from angle `from` to `to`, for an outline.
static func ellipse(at: Vector2, across: float, down: float, from: float, to: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var steps := maxi(4, int(RING_POINTS * (to - from) / TAU))
	for k in steps + 1:
		var angle := lerpf(from, to, float(k) / steps)
		points.append(at + Vector2(cos(angle) * across, sin(angle) * down))
	return points


## `wearer` and `floor_turn` are for a STANDING pass: see draw_standing.
func _draw_particles(canvas: CanvasItem, view: Rect2, part: Part, wearer := 0,
		floor_turn := Transform2D.IDENTITY) -> int:
	var drawn := 0
	var dot := ParticleRenderer.soft_dot()
	var heart := heart_texture()
	var sparkle := sparkle_texture()
	var footprint := footprint_texture()
	var snowflake := snowflake_texture()
	var padded := view.grow(32.0)
	for i in count:
		if part != Part.ALL and (shape[i] == FOOTPRINT) != (part == Part.GROUND):
			continue
		if part == Part.STANDING and source[i] != wearer:
			continue
		var at := Vector2(px[i], py[i])
		if owner[i] != 0:
			var record: Dictionary = players.get(owner[i], {})
			if record.is_empty():
				continue
			at += record["centre"]
		elif part == Part.STANDING:
			var centre: Vector2 = players[wearer]["centre"]
			var shed := Vector2(ax[i], ay[i])
			at = centre + (at - shed) + floor_turn.basis_xform(shed - centre)
		if not padded.has_point(at):
			continue
		var remaining := life[i] / max_life[i]
		var size := lerpf(size_end[i], size_start[i], remaining)
		var tinted: Color = tint[i]
		tinted.a *= minf(1.0, (1.0 - remaining) * 6.0) * minf(1.0, remaining * 2.5)
		match shape[i]:
			HEART:
				canvas.draw_texture_rect(heart, Rect2(at - Vector2(size, size * 6.0 / 7.0) * 0.5,
					Vector2(size, size * 6.0 / 7.0)), false, tinted)
			SPARKLE:
				tinted.a *= 0.55 + 0.45 * sin(time * 14.0 + phase[i])
				canvas.draw_texture_rect(sparkle, Rect2(at - Vector2(size, size) * 0.5, Vector2(size, size)),
					false, tinted)
			FOOTPRINT:
				_draw_turned(canvas, footprint, at, Vector2(size * 0.5, size), turn[i], tinted)
			SNOWFLAKE:
				canvas.draw_texture_rect(snowflake, Rect2(at - Vector2(size, size) * 0.5, Vector2(size, size)),
					false, tinted)
			FLY:
				canvas.draw_rect(Rect2(at - Vector2(size, size) * 0.5, Vector2(size, size)), tinted)
				# Wings: a pale blink above the body.
				if sin(time * 60.0 + phase[i]) > 0.0:
					canvas.draw_rect(Rect2(at + Vector2(-size, -size * 1.2), Vector2(size * 2.0, size * 0.6)),
						Color(0.85, 0.9, 0.95, tinted.a * 0.45))
			_:
				canvas.draw_texture_rect(dot, Rect2(at - Vector2(size, size) * 0.5, Vector2(size, size)),
					false, tinted)
		drawn += 1
	return drawn


## A texture drawn `extent` big round `at`, turned by `angle`, without touching the canvas
## transform (the Wardrobe preview zooms with it).
static func _draw_turned(canvas: CanvasItem, texture: Texture2D, at: Vector2, extent: Vector2, angle: float,
		tinted: Color) -> void:
	var across := Vector2.from_angle(angle) * extent.x * 0.5
	var down := Vector2.from_angle(angle + PI * 0.5) * extent.y * 0.5
	canvas.draw_polygon(PackedVector2Array([at - across - down, at + across - down, at + across + down,
		at - across + down]), PackedColorArray([tinted]),
		PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), texture)


func colour(value: Variant) -> Color:
	var text := String(value)
	if not _colours.has(text):
		_colours[text] = Color.html(text) if Color.html_is_valid(text) else Color.WHITE
	return _colours[text]


static func heart_texture() -> ImageTexture:
	if _heart == null:
		_heart = _mask_texture(HEART_MASK)
	return _heart


static func sparkle_texture() -> ImageTexture:
	if _sparkle == null:
		_sparkle = _mask_texture(SPARKLE_MASK)
	return _sparkle


static func footprint_texture() -> ImageTexture:
	if _footprint == null:
		_footprint = _mask_texture(FOOTPRINT_MASK)
	return _footprint


static func snowflake_texture() -> ImageTexture:
	if _snowflake == null:
		_snowflake = _mask_texture(SNOWFLAKE_MASK)
	return _snowflake


static func _mask_texture(rows: Array) -> ImageTexture:
	var image := Image.create(String(rows[0]).length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		var row := String(rows[y])
		for x in row.length():
			image.set_pixel(x, y, Color.WHITE if row[x] == "#" else Color(1, 1, 1, 0))
	return ImageTexture.create_from_image(image)


## A list icon for an effect: its shape's texture and the colour it shows most.
static func icon_for(effect: Dictionary) -> Array:
	var texture: Texture2D = ParticleRenderer.soft_dot()
	var tinted := Color.WHITE
	for layer: Dictionary in effect.get("layers", []):
		var kind := String(layer.get("type", ""))
		if kind == "particles":
			var colours: Array = layer.get("colors", [])
			if not colours.is_empty():
				tinted = Color.html(String(colours[0]))
			match String(layer.get("shape", "dot")):
				"heart":
					return [heart_texture(), tinted]
				"sparkle":
					return [sparkle_texture(), tinted]
				"footprint":
					return [footprint_texture(), tinted]
				"snowflake":
					return [snowflake_texture(), tinted]
		elif kind == "orbit":
			var bodies: Array = layer.get("bodies", [])
			if not bodies.is_empty():
				return [texture, Color.html(String(bodies[0].get("color", "#ffffff")))]
		elif kind == "glow" or kind == "arcs" or kind == "ring":
			tinted = Color.html(String(layer.get("color", "#ffffff")))
			if kind == "glow":
				return [texture, tinted]
	return [texture, tinted]


## The wire's cosmeticEffectIds (a list of shorts, or nothing) as plain ints.
static func ids_from_wire(value: Variant) -> Array:
	var ids: Array = []
	if value is Array:
		for id in value:
			ids.append(int(id))
	return ids
