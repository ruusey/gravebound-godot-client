extends GutTest

## A loot container's art and where it is drawn: loot-containers.json by
## tier, the web client's fallbacks, a chest filling its tile and a bag in
## the middle of it at half a tile.

var content: GameData
var state: RealmState


func before_each():
	content = GameData.new()
	await content.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	state = RealmState.new(content, func() -> int: return 0)


func _drop(id: int, tier: int, chest: bool, at: Vector2) -> void:
	state.apply_packet("LoadPacket", {"containers": [{"lootContainerId": id, "tier": tier, "isChest": chest,
		"items": [], "pos": {"x": at.x, "y": at.y}}]})


func test_the_table_is_loaded_by_tier_and_its_sheets_preloaded():
	assert_eq(content.library.loot_containers[0]["name"], "Brown Bag")
	assert_eq(content.library.loot_containers[-1]["name"], "Chest")
	var alone := ContentLibrary.new()
	alone.loot_containers = {0: {"spriteKey": "loot-only.png"}}
	assert_eq(alone.sheet_keys(), ["loot-only.png", ContentLibrary.CRACK_SHEET, ContentLibrary.SUPPORTER_SHEET],
		"a sheet only a bag uses is still preloaded")
	assert_not_null(LootArt.texture(content, 0, false), "a bag the table names")
	assert_not_null(LootArt.texture(content, -1, true), "the chest")


func test_a_tier_the_table_lacks_falls_back_as_the_web_does():
	var bag := LootArt.definition(content.library, 3, false)
	assert_eq([bag["spriteKey"], bag["row"], bag["col"]], ["gravebound-misc.png", 0, 3], "row 0, a column a tier")
	var odd := LootArt.definition(content.library, 7, false)
	assert_eq(odd["col"], 0, "past the fifth column, the first")
	var chest := LootArt.definition(content.library, 9, true)
	assert_eq([chest["spriteKey"], chest["col"], chest["row"]], ["interior10x.png", 2, 1])
	var empty := ContentLibrary.new()
	assert_eq(LootArt.definition(empty, -1, false)["spriteKey"], "interior10x.png", "tier -1 is a chest")


func test_a_chest_fills_its_tile_and_a_bag_sits_in_the_middle():
	assert_eq(LootArt.rect(content, Vector2(64, 96), -1, true), Rect2(64, 96, 32, 32))
	assert_eq(LootArt.rect(content, Vector2(64, 96), 0, false), Rect2(72, 104, 16, 16), "a quarter in from each side")
	assert_eq(LootArt.rect(content, Vector2(64, 96), 3, false), Rect2(72, 104, 16, 16), "the fallback bag too")


func test_a_draw_size_sets_the_exact_pixels_centred_on_the_tile():
	content.library.loot_containers[5] = {"spriteKey": "gravebound-misc.png", "row": 4, "col": 6,
		"fullSize": false, "drawSize": 48}
	assert_eq(LootArt.rect(content, Vector2(64, 96), 5, false), Rect2(56, 88, 48, 48),
		"a grave larger than its tile, spilling 8 px each side")
	content.library.loot_containers[5]["drawSize"] = 0
	assert_eq(LootArt.rect(content, Vector2(64, 96), 5, false), Rect2(72, 104, 16, 16), "0 keeps the default")


func test_the_ground_pass_draws_a_bag_with_its_art_in_its_rect():
	state.local.id = 1
	_drop(5, 0, false, Vector2(64, 96))
	_drop(6, -1, true, Vector2(128, 96))
	var queue := EntityQueue.new().build(state, content, Rect2(-1000, -1000, 2000, 2000))
	var bags := queue.filter(func(e: Dictionary) -> bool: return e["kind"] == "containers")
	assert_eq(bags.size(), 2)
	var bag: Dictionary = bags.filter(func(e: Dictionary) -> bool: return e["pos"].x < 100)[0]
	assert_not_null(bag["texture"], "art, not the placeholder square")
	assert_eq(bag["pos"], Vector2(72, 104))
	assert_eq(bag["size"], 16.0)
	assert_eq(bag["draw"], Vector2(16, 16))
	assert_eq(EntityRenderer.frame_rect(bag["pos"], bag["size"], bag["draw"], false), Rect2(72, 104, 16, 16),
		"drawn exactly in its rect")
	var chest: Dictionary = bags.filter(func(e: Dictionary) -> bool: return e["pos"].x > 100)[0]
	assert_eq(chest["draw"], Vector2(32, 32))


func test_every_bag_but_the_brown_one_glows_in_its_own_colour():
	assert_eq(LootArt.glow(0, false).a, 0.0, "the public brown bag")
	var colours := {}
	for tier in [1, 2, 3, 6]:
		var glow := LootArt.glow(tier, false)
		assert_gt(glow.a, 0.0, str(tier))
		colours[glow.to_html()] = true
	assert_eq(colours.size(), 4, "each its own colour")
	assert_eq(LootArt.glow(2, false).b, maxf(LootArt.glow(2, false).r, LootArt.glow(2, false).b), "blue is blue")


func test_the_black_bag_glows_white():
	var glow := LootArt.glow(LootArt.BLACK_TIER, false)
	assert_eq(Color(glow, 1.0), Color.WHITE)


func test_chests_and_graves_do_not_glow():
	assert_eq(LootArt.glow(LootArt.CHEST_TIER, true).a, 0.0)
	assert_eq(LootArt.glow(1, true).a, 0.0, "a chest whatever its tier")
	assert_eq(LootArt.glow(5, false).a, 0.0, "a grave")


func test_the_queue_carries_the_bags_glow():
	_drop(7, 3, false, Vector2(100, 100))
	var items := EntityQueue.new().build(state, content, Rect2(0, 0, 400, 400))
	var bag: Dictionary = items.filter(func(item: Dictionary) -> bool: return item["kind"] == "containers")[0]
	assert_eq(bag["glow"], LootArt.glow(3, false))
