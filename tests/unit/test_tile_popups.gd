extends GutTest

## A tile's popup shuts once the player is more than a tile and a half from
## the centre of the tile that opened it.

const TILE := float(GameConstants.TILE_SIZE)

var popups: TilePopups
var shown := false


func before_each():
	popups = TilePopups.new()
	shown = false
	popups.add(func() -> bool: return shown, func() -> void: shown = false)


func test_within_reach_of_the_tile_centre_the_popup_stays():
	popups.anchor_tile(4, 4)
	shown = true
	var centre := Vector2(4.5 * TILE, 4.5 * TILE)
	assert_false(popups.watch(centre + Vector2(1.5 * TILE, 0.0)))
	assert_true(shown)


func test_past_reach_the_popup_shuts_and_the_anchor_goes():
	popups.anchor_tile(4, 4)
	shown = true
	assert_true(popups.watch(Vector2(4.5 * TILE + 1.5 * TILE + 1.0, 4.5 * TILE)))
	assert_false(shown)
	assert_eq(popups.anchor, Vector2.INF)


func test_walking_off_with_nothing_open_only_drops_the_anchor():
	popups.anchor_tile(0, 0)
	assert_false(popups.watch(Vector2(10.0 * TILE, 0.0)))
	assert_eq(popups.anchor, Vector2.INF)


func test_a_popup_opened_without_a_tile_anchors_where_the_player_stands():
	shown = true
	assert_false(popups.watch(Vector2(100.0, 100.0)))
	assert_eq(popups.anchor, Vector2(100.0, 100.0))
	assert_true(popups.watch(Vector2(100.0 + 2.0 * TILE, 100.0)))
	assert_false(shown)


func test_every_open_popup_shuts_together():
	var second := [true]
	popups.add(func() -> bool: return second[0], func() -> void: second[0] = false)
	popups.anchor_tile(0, 0)
	shown = true
	popups.watch(Vector2(5.0 * TILE, 0.0))
	assert_false(shown)
	assert_false(second[0])


func test_the_realm_shuts_its_tile_panels_when_the_player_walks_off():
	var state := RealmState.new(null, func() -> int: return 0)
	state.local.id = 9
	state.apply_packet("OpenFameStorePacket", {"playerId": 9, "accountFame": 10, "storeId": "fame"})
	state.apply_packet("OpenForgePacket", {"playerId": 9})
	state.tile_popups.anchor_tile(0, 0)
	state.local.position = Vector2(4.0 * TILE, 0.0)
	state.tile_popups.watch(state.local.centre())
	assert_false(state.fame.is_open)
	assert_false(state.forge.is_open)


func test_leaving_the_realm_drops_the_anchor():
	var state := RealmState.new(null, func() -> int: return 0)
	state.tile_popups.anchor_tile(2, 2)
	state.close_interactions()
	assert_eq(state.tile_popups.anchor, Vector2.INF)
