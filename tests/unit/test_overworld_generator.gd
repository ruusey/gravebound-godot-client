extends GutTest

## The login backdrop's procedural overworld: a NOISE_2D terrain turned into
## zoned land, water and decorations the way the server's generator lays a realm.

const GRASS := TestOverworldTerrain.GRASS
const SWAMP := TestOverworldTerrain.SWAMP
const TALL_WALL := TestOverworldTerrain.TALL_WALL
const WATER := TestOverworldTerrain.WATER
const SIZE := 64

var data: GameData


func before_each():
	data = GameData.new()
	await data.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))


func _generate(seed_value: int = 7) -> Dictionary:
	return await OverworldGenerator.new(TestOverworldTerrain.terrain(), data, SIZE, seed_value).generate()


func test_only_noise_terrains_are_overworlds():
	assert_true(OverworldGenerator.is_overworld(TestOverworldTerrain.terrain()))
	var dungeon := TestOverworldTerrain.terrain()
	dungeon.erase("biomeMode")
	assert_false(OverworldGenerator.is_overworld(dungeon), "a radial or dungeon terrain is not")


func test_it_fills_the_whole_map_with_land_and_water():
	var layout := await _generate()
	assert_eq(layout["width"], SIZE)
	assert_eq(layout["tile_size"], 32)
	var base: Dictionary = layout["layers"][OverworldGenerator.BASE_LAYER]
	assert_eq(base.size(), SIZE * SIZE, "every cell has ground or water")
	var counts := {}
	for tile_id in base.values():
		counts[tile_id] = counts.get(tile_id, 0) + 1
	assert_gt(counts.get(WATER, 0), 0, "a sea around the island")
	assert_gt(counts.get(GRASS, 0), 0, "a shore band")
	assert_gt(counts.get(SWAMP, 0), 0, "a highland band")


func test_the_coast_is_water_and_the_centre_is_land():
	var base: Dictionary = (await _generate())["layers"][OverworldGenerator.BASE_LAYER]
	assert_eq(base[Vector2i(0, 0)], WATER, "the island falls off into the sea")
	var land := 0
	for row in range(SIZE / 2 - 4, SIZE / 2 + 4):
		for col in range(SIZE / 2 - 4, SIZE / 2 + 4):
			if base[Vector2i(col, row)] != WATER:
				land += 1
	assert_gt(land, 32, "mostly land at the peak")


func test_tall_ground_stands_on_the_collision_layer_over_flat_floor():
	var layers: Dictionary = (await _generate())["layers"]
	var collision: Dictionary = layers[OverworldGenerator.COLLISION_LAYER]
	var base: Dictionary = layers[OverworldGenerator.BASE_LAYER]
	var tall := 0
	for cell in collision:
		if collision[cell] == TALL_WALL:
			tall += 1
			assert_eq(base[cell], SWAMP, "the group's first flat tile under it")
	assert_gt(tall, 0)
	assert_false(TALL_WALL in base.values(), "never on the ground layer")


func test_water_comes_in_whole_two_by_two_blocks():
	var base: Dictionary = (await _generate())["layers"][OverworldGenerator.BASE_LAYER]
	for cell: Vector2i in base:
		if base[cell] != WATER:
			continue
		var in_block := false
		for oy in range(-1, 1):
			for ox in range(-1, 1):
				var corner := cell + Vector2i(ox, oy)
				if base.get(corner) == WATER and base.get(corner + Vector2i(1, 0)) == WATER \
						and base.get(corner + Vector2i(0, 1)) == WATER and base.get(corner + Vector2i(1, 1)) == WATER:
					in_block = true
		if not in_block:
			fail_test("water at %s is a strand, not part of a 2x2 block" % cell)
			return
	pass_test("all water joins cleanly")


func test_zones_follow_the_weighted_bands():
	var generator := OverworldGenerator.new(TestOverworldTerrain.terrain(), data, SIZE, 1)
	assert_eq(generator.zone_for(0.99, 0.5, 0.25), 0, "the peak is the first band")
	assert_eq(generator.zone_for(0.26, 0.5, 0.25), 1, "just above the sea is the last land band")
	assert_eq(generator.zone_for(0.1, 0.5, 0.25), 2, "below sea level is the last zone")


func test_an_overlay_zone_wins_inside_its_window():
	var overlaid := TestOverworldTerrain.terrain()
	overlaid["zones"].insert(0, {"zoneId": "woods", "elevMin": 0.2, "elevMax": 0.8,
		"moistureMin": 0.6, "moistureMax": 1.0, "tileGroupOrdinal": 1, "enemyGroupOrdinal": 1})
	var generator := OverworldGenerator.new(overlaid, data, SIZE, 1)
	assert_eq(generator.zone_for(0.6, 0.7, 0.25), 0, "moist mid ground is the overlay")
	assert_ne(generator.zone_for(0.6, 0.3, 0.25), 0, "dry ground keeps its base band")


func test_enemies_spawn_on_open_land_from_their_zone():
	var layout := await _generate()
	var spawns: Array = layout["spawns"]
	assert_gt(spawns.size(), 0)
	var base: Dictionary = layout["layers"][OverworldGenerator.BASE_LAYER]
	var collision: Dictionary = layout["layers"][OverworldGenerator.COLLISION_LAYER]
	for spawn in spawns:
		assert_ne(base[spawn["cell"]], WATER, "never in the sea")
		assert_false(collision.has(spawn["cell"]), "never on a decoration")
		if base[spawn["cell"]] == GRASS:
			assert_eq(spawn["enemy_id"], 1, "the shore's group")


func test_the_same_seed_generates_the_same_realm():
	var a := await _generate(42)
	var b := await _generate(42)
	assert_eq(a["layers"], b["layers"])
	assert_eq(a["spawns"].size(), b["spawns"].size())
	var c := await _generate(43)
	assert_ne(c["layers"], a["layers"], "another seed, another realm")
