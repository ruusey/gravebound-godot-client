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


## Every trigger ring in `view`; how many were drawn.
static func paint(canvas: CanvasItem, state: RealmState, content: GameData, view: Rect2, now_ms: int) -> int:
	if state == null or content == null:
		return 0
	var drawn := 0
	var visibility := BulletVisibility.of(state)
	var realm_now := state.abilities.now()
	for bullet: Projectile in state.projectiles.bullets.values():
		var trigger: Dictionary = content.projectiles_art.fx(bullet.group_id)["trigger"]
		if trigger.is_empty() or visibility.hides(bullet) or content.projectiles_art.landing(bullet, realm_now):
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
	if state == null or content == null:
		return false
	for bullet: Projectile in state.projectiles.bullets.values():
		if not content.projectiles_art.fx(bullet.group_id)["trigger"].is_empty():
			return true
	return false


## How far from the trap's centre an ordinary enemy's centre springs it: the
## trap's hit circle and the enemy's touching.
static func reach(bullet: Projectile) -> float:
	return (bullet.size + USUAL_ENEMY) * ProjectileSystem.HIT_RADIUS_FACTOR


static func ring(canvas: CanvasItem, centre: Vector2, radius: float, colour: Color, now_ms: int) -> void:
	var breath := 0.75 + 0.25 * sin(now_ms / BREATH_MS * TAU)
	CircleStamp.disc(canvas, centre, radius, Color(colour, FILL * breath))
	var turn := now_ms / BREATH_MS * 0.4
	for i in DASHES:
		var start := turn + TAU * i / DASHES
		var end := start + TAU / DASHES * DASH_SHARE
		canvas.draw_arc(centre, radius, start, end, 6, Color(UNDER, UNDER.a * breath), WIDTH + 2.0, true)
		canvas.draw_arc(centre, radius, start, end, 6, Color(colour, EDGE * breath), WIDTH, true)
