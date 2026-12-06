extends GutTest

## Class skins: an animations.json set of objectType "skin" stands in for its
## class's own frames when a character wears it, and only for that class.

var data: GameData


func before_each():
	data = GameData.new()
	await data.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))


func test_skins_load_apart_from_the_class_sets():
	assert_true(data.library.skins.has(1), "skin 1 is in the skin table")
	assert_eq(int(data.library.animations.get(0, {}).get("spriteSize", 0)), 8, "the Barbarian's own set is untouched")
	assert_true(data.library.sheet_keys().has("skin-test.png"), "its sheet is preloaded")
	assert_not_null(data.sprites.texture("skin-test.png"), "found in entity/class_skins")


func test_a_worn_skin_draws_its_own_16_px_frames():
	var own := data.classes_art.frame(0, "walk", "side", 0)
	var skinned := data.classes_art.frame(0, "walk", "side", 0, 0, 1)
	assert_not_null(skinned)
	assert_eq(skinned.region, Rect2(16, 0, 16, 16), "standard layout: side row, first walk column")
	assert_ne(skinned.region, own.region)
	assert_eq(data.classes_art.cell_size(0, 1), 16, "scaled by the skin's own cell")
	assert_eq(data.classes_art.cell_size(0), 8)


func test_the_side_strike_is_two_cells_wide():
	var strike := data.classes_art.frame(0, "attack", "side", 1, 0, 1)
	assert_eq(strike.region, Rect2(64, 0, 32, 16))


func test_a_skin_for_another_class_or_unknown_falls_back_to_the_class_art():
	assert_null(data.classes_art.frame(9, "idle", "front", 0, 0, 1), "skin 1 is the Barbarian's: class 9 keeps its own (empty) set")
	assert_eq(data.classes_art.frame(0, "idle", "front", 0, 0, 77).region,
		data.classes_art.frame(0, "idle", "front", 0).region, "an unknown skin")
	assert_eq(data.classes_art.cell_size(9, 1), 8)


func test_the_skin_rides_the_wire_for_everyone():
	var state := RealmState.new(data, func() -> int: return 0)
	var wire := WireHelper.player(2, "Mingau", Vector2.ZERO)
	wire["skinId"] = 1
	wire["badgeId"] = 20
	state.apply_packet("LoadPacket", {"players": [wire]})
	assert_eq(int(state.entities.players[2]["skin_id"]), 1)
	assert_eq(int(state.entities.players[2]["badge_id"]), 20)
