extends GutTest

## A trap lying on the ground: its trigger ring, how long it stays hidden
## under its own throw, and the throw's path in the 2.5D view.

const TRAP := 1
const PLAIN := 2

var art: ProjectileArt


func before_each():
	var library := ContentLibrary.new()
	library.projectile_groups = {
		TRAP: {"fx": [{"type": "landing", "delayMs": 300}, {"type": "trigger", "color": "0xffd27a"}]},
		PLAIN: {"fx": [{"type": "trail", "rate": 10}]},
	}
	art = ProjectileArt.new(library)


func _bullet(group: int, created_ms: int, size := 32) -> Projectile:
	return Projectile.from_wire({"id": 1, "projectileId": group, "size": size,
		"pos": {"x": 0.0, "y": 0.0}, "angle": 0.0, "magnitude": 0.0, "range": 100.0,
		"flags": [], "invert": false, "timeStep": 0, "amplitude": 0, "frequency": 0,
		"orbitCenterX": 0.0, "orbitCenterY": 0.0, "orbitRadius": 0.0, "orbitPhase": 0.0,
		"damage": 1, "lifetimeTicks": 384}, created_ms)


func test_the_ring_is_where_an_ordinary_enemy_springs_the_trap():
	# The server's overlap test: the trap's circle and a 32px enemy's touching.
	var expected := (32.0 + 32.0) * ProjectileSystem.HIT_RADIUS_FACTOR
	assert_almost_eq(TrapRings.reach(_bullet(TRAP, 0)), expected, 0.001)
	assert_gt(TrapRings.reach(_bullet(TRAP, 0)), 16.0, "outside the trap's own 32px sprite")


func test_only_a_group_that_asks_shows_a_ring():
	assert_false(art.fx(TRAP)["trigger"].is_empty())
	assert_true(art.fx(PLAIN)["trigger"].is_empty())


func test_a_thrown_trap_stays_hidden_until_its_throw_lands():
	var trap := _bullet(TRAP, 1000)
	assert_eq(art.landing_ms(TRAP), 300)
	assert_true(art.landing(trap, 1000), "just cast: still in the air")
	assert_true(art.landing(trap, 1299))
	assert_false(art.landing(trap, 1300), "landed")
	assert_false(art.landing(_bullet(PLAIN, 1000), 1000), "a group without a landing shows at once")


func test_a_throw_rides_over_the_floor_point_under_it():
	var fx := {"pos": Vector2(0, 0), "target": Vector2(200, 0), "radius": 0.0}
	assert_eq(FxThrownArc.anchor(fx, 0.5), Vector2(100, 0), "half way along the floor")
	assert_eq(FxThrownArc.anchor(fx, 2.0), Vector2(200, 0), "never past where it lands")
	# Over its floor point by the arc's height, plus a hand's height.
	var peak := FxThrownArc.aloft(fx, 0.5)
	assert_eq(peak.x, 100.0)
	assert_almost_eq(peak.y, -(FxThrownArc.HAND + FxThrownArc.arc_height(Vector2.ZERO, Vector2(200, 0))), 0.001)
	assert_almost_eq(FxThrownArc.aloft(fx, 1.0).y, -FxThrownArc.HAND, 0.001, "lands at hand height")
	var size := FxThrownArc.standing_size(fx)
	assert_gt(size.y, -peak.y, "the billboard is tall enough for the peak")


func test_the_bear_trap_lands_where_its_billboard_stops():
	var fx := {"pos": Vector2(0, 0), "target": Vector2(120, 60), "radius": 0.0}
	assert_eq(FxTrapperBearTrap.anchor(fx, 0.0), Vector2(0, 0))
	assert_eq(FxTrapperBearTrap.anchor(fx, FxTrapperBearTrap.FLIGHT), Vector2(120, 60))
	assert_eq(FxTrapperBearTrap.anchor(fx, 1.0), Vector2(120, 60), "stays where it landed")
