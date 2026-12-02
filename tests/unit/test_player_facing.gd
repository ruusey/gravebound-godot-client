extends GutTest

## Which way the local player is drawn as it walks. The sprite sheet has one
## side clip and mirrors it, so "left" is side + flip, not a clip of its own.

var state: RealmState
var data: GameData
var now := 1000


func before_each():
	now = 1000
	data = GameData.new()
	await data.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	state = RealmState.new(data, func() -> int: return now)
	state.local.id = 1
	state.local.class_id = 0
	state.local.position = Vector2(100, 100)
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(1, "me", Vector2(100, 100))]})


func _walk(direction: Vector2) -> void:
	# Enough delta to cross at least one fixed tick.
	state.advance(GameConstants.TICK_DELTA * 2.0, direction, 0.0)


func test_walking_left_faces_side():
	_walk(Vector2(-1, 0))
	assert_eq(state.local.facing, "side")


func test_walking_right_faces_side():
	_walk(Vector2(1, 0))
	assert_eq(state.local.facing, "side")


func test_walking_down_faces_front():
	_walk(Vector2(0, 1))
	assert_eq(state.local.facing, "front")


func test_walking_up_faces_back():
	_walk(Vector2(0, -1))
	assert_eq(state.local.facing, "back")


func test_a_diagonal_prefers_the_dominant_axis():
	_walk(Vector2(-1, 0.4).normalized())
	assert_eq(state.local.facing, "side", "mostly horizontal reads as side")
	_walk(Vector2(0.4, 1).normalized())
	assert_eq(state.local.facing, "front", "mostly vertical reads as front")


func test_standing_still_keeps_the_last_facing():
	_walk(Vector2(-1, 0))
	_walk(Vector2.ZERO)
	assert_eq(state.local.facing, "side", "facing is not reset by stopping")
	assert_false(state.local.moving)


func _drawn(screen: Transform2D) -> Dictionary:
	var queue := EntityQueue.new()
	queue.screen = screen
	for item in queue.build(state, data, Rect2(0, 0, 400, 400)):
		if item.get("local", false):
			return item
	return {}


func test_with_the_view_turned_round_walking_up_shows_the_front_clip():
	_walk(Vector2(0, -1))
	var turned := Transform2D(PI, Vector2.ZERO)
	assert_eq(Facing.clip_on_screen(state.local.facing_toward, turned, state.local.facing), "front",
		"world-up runs down the screen")
	assert_eq(Facing.clip_on_screen(state.local.facing_toward, Transform2D.IDENTITY, state.local.facing), "back")


func test_with_the_view_turned_round_walking_left_is_drawn_unmirrored():
	_walk(Vector2(-1, 0))
	assert_true(_drawn(Transform2D.IDENTITY)["flip"], "screen-left in the flat view")
	assert_false(_drawn(Transform2D(PI, Vector2.ZERO))["flip"], "screen-right with the view turned round")


func test_a_quarter_turn_makes_a_sideways_walk_a_front_or_back_clip():
	_walk(Vector2(1, 0))
	# World +x runs down the screen after this quarter turn.
	var quarter := Transform2D(Vector2(0, 1), Vector2(-1, 0), Vector2.ZERO)
	assert_eq(Facing.clip_on_screen(state.local.facing_toward, quarter, state.local.facing), "front")
