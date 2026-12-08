class_name TrapRings
extends RefCounted

## How close an enemy has to come to set off a trap lying on the ground.
##
## A trap is an ordinary bullet that does not move: the server springs it on
## the first enemy whose body touches it, the two hit circles overlapping, as
## for any shot (RealmManagerServer, size * HIT_RADIUS_FACTOR). A group that
## says so in its fx -- {"type": "trigger", "color": ...} -- shows where an
## ordinary enemy springs it: the ring an enemy of the usual 32px size has
## to bring its centre inside (the two radii together), a faint disc and a
## ring of dashes breathing slowly under the trap. A larger enemy springs it
## a little further out. The trap's own circle alone sits inside its sprite,
## so it would show nothing. The flat view draws the ring under the bullets,
## the 2.5D view on its effect floor.

const DASHES := 12
const DASH_SHARE := 0.6
const FILL := 0.2
const EDGE := 0.95
const WIDTH := 2.5
## A dark stroke under each dash, so the ring reads on light and dark floors.
const UNDER := Color(0.0, 0.0, 0.0, 0.45)
const BREATH_MS := 1400.0
const DEFAULT := Color("ffd27a")
## Most enemies are drawn 32px (enemies.json): the size the ring is shown for.
const USUAL_ENEMY := 32.0
## Straight segments per dash, as draw_arc drew each.
const DASH_STEPS := 5
## The soft edge round each dash, in world pixels.
const FEATHER := 1.0
const MAX_MESHES := 64

## Ring meshes by (radius, width): see _dashes.
static var _meshes := {}


## Every trigger ring in `view`; how many were drawn. Walks only the traps in play
## (ProjectileSystem.live_traps), never the whole bullet list.
static func paint(canvas: CanvasItem, state: RealmState, content: GameData, view: Rect2, now_ms: int) -> int:
	if state == null or content == null:
		return 0
	var traps := state.projectiles.live_traps()
	if traps.is_empty():
		return 0
	var drawn := 0
	var visibility := BulletVisibility.of(state)
	var realm_now := state.abilities.now()
	for bullet: Projectile in traps.values():
		var trigger: Dictionary = content.projectiles_art.fx(bullet.group_id)["trigger"]
		if visibility.hides(bullet) or content.projectiles_art.landing(bullet, realm_now):
			continue
		var radius := reach(bullet)
		var centre := bullet.pos + Vector2.ONE * bullet.size * 0.5
		if not view.grow(radius).has_point(centre):
			continue
		ring(canvas, centre, radius, ProjectileArt.colour(trigger.get("color"), DEFAULT), now_ms)
		drawn += 1
	return drawn


## Whether any trap that shows its ring is on the ground, so the 2.5D view
## keeps its effect floor drawing while one lies there.
static func any(state: RealmState, content: GameData) -> bool:
	return state != null and content != null and not state.projectiles.live_traps().is_empty()


## How far from the trap's centre an ordinary enemy's centre springs it: the
## trap's hit circle and the enemy's touching.
static func reach(bullet: Projectile) -> float:
	return (bullet.size + USUAL_ENEMY) * ProjectileSystem.HIT_RADIUS_FACTOR


## The dashes are two cached meshes (dark under, colour over), turned into place: a ring
## of separate antialiased draw_arc calls was 24 draw calls and ~0.75ms, which a few traps
## out in a fight turned into dropped frames.
static func ring(canvas: CanvasItem, centre: Vector2, radius: float, colour: Color, now_ms: int) -> void:
	var breath := 0.75 + 0.25 * sin(now_ms / BREATH_MS * TAU)
	CircleStamp.disc(canvas, centre, radius, Color(colour, FILL * breath))
	var spin := Transform2D(now_ms / BREATH_MS * 0.4, centre)
	canvas.draw_mesh(_dashes(radius, WIDTH + 2.0), null, spin, Color(UNDER, UNDER.a * breath))
	canvas.draw_mesh(_dashes(radius, WIDTH), null, spin, Color(colour, EDGE * breath))


## Every dash of a ring `radius` round and `width` wide, white, as one mesh: each dash an
## arc of DASH_STEPS joined quads with a FEATHER-wide fade along both edges and both ends,
## the soft edge draw_arc's antialiasing gave it. Built once per size.
static func _dashes(radius: float, width: float) -> ArrayMesh:
	var key := Vector2(snappedf(radius, 0.25), width)
	var made: ArrayMesh = _meshes.get(key)
	if made != null:
		return made
	if _meshes.size() >= MAX_MESHES:
		_meshes.clear()
	var points := PackedVector2Array()
	var colours := PackedColorArray()
	var rings := [key.x - width * 0.5 - FEATHER, key.x - width * 0.5, key.x + width * 0.5, key.x + width * 0.5 + FEATHER]
	var solid := Color.WHITE
	var clear := Color(1.0, 1.0, 1.0, 0.0)
	var dash := TAU / DASHES * DASH_SHARE
	var fade := FEATHER / key.x
	for i in DASHES:
		var start := TAU * i / DASHES
		# Columns across the dash: a clear one past each end, the arc's points between.
		var angles := [start - fade]
		for step in DASH_STEPS + 1:
			angles.append(start + dash * step / DASH_STEPS)
		angles.append(start + dash + fade)
		for column in angles.size() - 1:
			var a := Vector2.from_angle(angles[column])
			var b := Vector2.from_angle(angles[column + 1])
			var a_end: bool = column == 0
			var b_end: bool = column + 1 == angles.size() - 1
			for band in 3:
				var inner: float = rings[band]
				var outer: float = rings[band + 1]
				var inner_on := band > 0
				var outer_on := band < 2
				var quad := [a * inner, a * outer, b * outer, b * inner]
				var shade := [
					solid if inner_on and not a_end else clear,
					solid if outer_on and not a_end else clear,
					solid if outer_on and not b_end else clear,
					solid if inner_on and not b_end else clear]
				for corner in [0, 1, 2, 0, 2, 3]:
					points.append(quad[corner])
					colours.append(shade[corner])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colours
	made = ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[key] = made
	return made
