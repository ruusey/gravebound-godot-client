extends GutTest

## The boss's health bar along the top of the screen.

var state: RealmState
var bar: BossBar


func before_each():
	state = RealmState.new(null, func() -> int: return 0)
	state.local.id = 1
	state.local.position = Vector2(100, 100)
	bar = BossBar.new()
	bar.setup(state, null)
	add_child_autofree(bar)


func _boss(id: int, position: Vector2, health := 100) -> Dictionary:
	var wire := WireHelper.enemy(id, 1, position, 0, health)
	wire["boss"] = true
	return wire


func test_hidden_with_no_boss_in_sight():
	state.apply_packet("LoadPacket", {"enemies": [WireHelper.enemy(10, 1, Vector2(120, 100))]})
	bar._process(0.0)
	assert_false(bar.visible, "an ordinary enemy gets no bar up top")


func test_follows_the_nearest_boss_and_stays_on_it():
	state.apply_packet("LoadPacket", {"enemies": [_boss(20, Vector2(600, 100)), _boss(21, Vector2(200, 100))]})
	bar._process(0.0)
	assert_true(bar.visible)
	assert_eq(int(bar.tracked()["id"]), 21, "the nearer one")
	state.local.position = Vector2(600, 100)
	assert_eq(int(bar.tracked()["id"]), 21, "still on it after walking over to the other")
	state.entities.enemies[21]["health"] = 0
	assert_eq(int(bar.tracked()["id"]), 20, "its death hands the bar to the other")


func test_shows_exact_health():
	var boss := _boss(20, Vector2(200, 100), 12345)
	boss["maxHealth"] = 144000
	state.apply_packet("LoadPacket", {"enemies": [boss]})
	bar._process(0.0)
	assert_eq(bar._number.text, "12,345 / 144,000")


func test_a_hit_leaves_a_trail_that_holds_then_drains():
	state.apply_packet("LoadPacket", {"enemies": [_boss(20, Vector2(200, 100))]})
	bar._process(0.0)
	assert_eq(bar._trail, 1.0)
	state.entities.enemies[20]["health"] = 60
	bar._process(0.1)
	assert_almost_eq(bar._filled, 0.6, 0.001)
	assert_eq(bar._trail, 1.0, "the lost health shows behind the bar")
	bar._process(BossBar.TRAIL_HOLD)
	assert_eq(bar._trail, 1.0, "held")
	bar._process(0.1)
	assert_lt(bar._trail, 1.0, "then drains")
	bar._process(5.0)
	assert_almost_eq(bar._trail, 0.6, 0.001, "down to the bar, no further")
	state.entities.enemies[20]["health"] = 90
	bar._process(0.0)
	assert_almost_eq(bar._trail, 0.9, 0.001, "healing carries it up at once")
