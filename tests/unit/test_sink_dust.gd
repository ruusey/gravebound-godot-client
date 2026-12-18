extends GutTest

## Sand kicked up round a body while it sinks into a sinking tile, and only then.

var state: RealmState
var content: GameData

## Fixture tile 3 (Swamp) slows; each test makes it sink or not.
const SWAMP := 3


func before_each():
	content = GameData.new()
	await content.load_from(FileContentSource.new(
		ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	state = RealmState.new(content)
	var tiles: Array = []
	for x in range(-2, 3):
		for y in range(-2, 3):
			tiles.append({"tileId": SWAMP, "layer": 0, "xIndex": y, "yIndex": x})
	state.apply_packet("LoadMapPacket", {"realmId": 1, "mapId": 2, "tiles": tiles})
	state.local.id = 1
	state.local.position = Vector2.ZERO
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(1, "me", Vector2.ZERO)]})
	content.library.tiles[SWAMP]["data"]["exposureCurve"] = "MEDIUM"


func _sink_to(ticks: int) -> void:
	state.movement._exposure = ExposureMeter.new(SWAMP, ticks)


func test_sinking_throws_sand():
	content.library.tiles[SWAMP]["data"]["sinks"] = 1
	_sink_to(20)
	state.sink_dust.advance(0.016, state)
	assert_eq(state.sink_dust.grains.count, 0, "the first frame only notes the depth")
	_sink_to(52)
	state.sink_dust.advance(0.5, state)
	assert_gt(state.sink_dust.grains.count, 0, "going down throws grains")


func test_the_sand_settles_once_all_the_way_down():
	content.library.tiles[SWAMP]["data"]["sinks"] = 1
	var ramp := ExposureCurve.ramp_ticks("MEDIUM")
	_sink_to(ramp)
	state.sink_dust.advance(0.016, state)
	state.sink_dust.advance(0.5, state)
	assert_eq(state.sink_dust.grains.count, 0)


func test_climbing_out_throws_none():
	content.library.tiles[SWAMP]["data"]["sinks"] = 1
	_sink_to(80)
	state.sink_dust.advance(0.016, state)
	_sink_to(40)
	state.sink_dust.advance(0.5, state)
	assert_eq(state.sink_dust.grains.count, 0)


func test_a_slowing_tile_that_does_not_sink_throws_none():
	_sink_to(20)
	state.sink_dust.advance(0.016, state)
	_sink_to(52)
	state.sink_dust.advance(0.5, state)
	assert_eq(state.sink_dust.grains.count, 0)


func test_another_player_sinking_throws_sand_too():
	content.library.tiles[SWAMP]["data"]["sinks"] = 1
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(2, "you", Vector2(32, 0))]})
	state.entities.players[2]["exposure"] = ExposureMeter.new(SWAMP, 20)
	_sink_to(ExposureCurve.ramp_ticks("MEDIUM"))
	state.sink_dust.advance(0.016, state)
	state.entities.players[2]["exposure"] = ExposureMeter.new(SWAMP, 52)
	state.sink_dust.advance(0.5, state)
	assert_gt(state.sink_dust.grains.count, 0)
