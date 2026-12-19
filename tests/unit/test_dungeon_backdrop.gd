extends GutTest

## The scrolling-dungeon backdrop behind the sign-in panel: it assembles a
## dungeon into its own realm state, fills it with drifting enemies, and pans.

const FLOOR := 1
const WALL := 6

var data: GameData


func before_each():
	data = GameData.new()
	await data.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	# The shared fixture has no dungeon data; inject a two-room dungeon whose tiles
	# and enemies the fixture does carry (tiles 1/6, enemies 1/2).
	data.library.dungeons = {0: {
		"dungeonId": 0, "name": "Fixture", "mapWidth": 24, "mapHeight": 24,
		"tileSize": 32, "minRooms": 1, "maxRooms": 1, "roomIds": [0, 1]}}
	data.library.dungeon_rooms = {0: _room(0, "ENTRANCE", "E", [1], []),
		1: _room(1, "NORMAL", "W", [], [{"enemyId": 2, "col": 2, "row": 2}])}


func _room(id: int, role: String, side: String, minions: Array, statics: Array) -> Dictionary:
	var base: Array = []
	var walls: Array = []
	for r in 5:
		var base_row: Array = []
		var wall_row: Array = []
		for c in 5:
			base_row.append(FLOOR)
			wall_row.append(WALL if r == 0 or c == 0 or r == 4 or c == 4 else 0)
		base.append(base_row)
		walls.append(wall_row)
	return {
		"roomId": id, "role": role, "width": 5, "height": 5,
		"data": {"0": base, "1": walls},
		"connections": [{"id": 0, "side": side, "offset": 2, "length": 1}],
		"minionEnemyIds": minions, "minMinions": minions.size(), "maxMinions": minions.size(),
		"staticSpawns": statics,
	}


func _backdrop() -> DungeonBackdrop:
	var made := DungeonBackdrop.new()
	made.game_data = data
	made.seed_value = 99
	made.slice_frames = false
	add_child_autofree(made)
	made.size = Vector2(256, 256)
	return made


func test_it_can_build_only_with_dungeon_data():
	assert_true(DungeonBackdrop.can_build(data))
	data.library.dungeons = {}
	assert_false(DungeonBackdrop.can_build(data), "no dungeons, no backdrop")


func test_building_fills_the_realm_with_the_dungeon():
	var backdrop := _backdrop()
	backdrop.build()
	assert_true(backdrop.built)
	var tiles: TileMapState = backdrop._state.tiles
	assert_eq(tiles.width, 24)
	assert_eq(tiles.dungeon_id, 0, "flagged a dungeon, so the ambient darkens")
	assert_gt(tiles.layers[0].size(), 0, "a floor was stamped")
	assert_gt(tiles.changed_cells.size(), 0, "seeded so the ground paints")


func test_it_spawns_the_rooms_enemies():
	var backdrop := _backdrop()
	backdrop.build()
	var enemies: Dictionary = backdrop._state.entities.enemies
	assert_gt(enemies.size(), 0, "the minion fill and the static boss")
	var ids: Array = []
	for enemy in enemies.values():
		ids.append(enemy["enemy_id"])
	assert_true(2 in ids, "the fixed spawn (enemy 2) is placed")


func test_a_rider_rides_the_camera_so_the_lighting_has_a_viewer():
	var backdrop := _backdrop()
	backdrop.build()
	assert_true(backdrop._state.local.is_present(), "a present viewer gates the lights")
	assert_almost_eq(backdrop._state.local.centre().x, backdrop._camera.position.x, 0.01)


func test_stepping_pans_the_view():
	var backdrop := _backdrop()
	backdrop.build()
	var start := backdrop._camera.position
	for frame in 30:
		backdrop.step(1.0 / 60.0)
	assert_ne(backdrop._camera.position, start, "the view has panned")


func test_the_enemies_drift_about_their_homes():
	# Driven directly: a long pan rerolls the dungeon, and its new enemies
	# would leave nothing to compare.
	var backdrop := _backdrop()
	backdrop.build()
	var enemies: Dictionary = backdrop._state.entities.enemies
	assert_gt(enemies.size(), 0)
	var before: Dictionary = {}
	for id in enemies:
		before[id] = enemies[id]["pos"]
	for frame in 300:
		backdrop._drift_enemies(1.0 / 60.0)
	var moved := false
	for id in before:
		if enemies[id]["pos"] != before[id]:
			moved = true
		# It turns home once past the radius, so it can overshoot by one step.
		assert_lte(enemies[id]["pos"].distance_to(enemies[id]["home"]),
			DungeonBackdrop.WANDER_RADIUS + DungeonBackdrop.DRIFT_MAX * GameConstants.TICK_RATE / 60.0 + 0.01,
			"none strays past its wander radius")
	assert_true(moved, "at least one enemy drifted")


func test_the_enemies_never_stand_in_a_wall():
	var backdrop := _backdrop()
	backdrop.build()
	var enemies: Dictionary = backdrop._state.entities.enemies
	var tiles := backdrop._state.tiles
	for id in enemies:
		assert_false(tiles.blocks(enemies[id]["pos"], int(enemies[id]["size"])), "spawned clear of walls")
	for frame in 600:
		backdrop._drift_enemies(1.0 / 60.0)
		for id in enemies:
			if tiles.blocks(enemies[id]["pos"], int(enemies[id]["size"])):
				fail_test("enemy %d walked into a wall on frame %d" % [id, frame])
				return
	pass_test("600 frames of drift stayed on open floor")


func test_the_view_edge_dissolves():
	var backdrop := _backdrop()
	assert_eq(backdrop._world.reveal.edge_band, DungeonBackdrop.EDGE_BAND_TILES)
	assert_eq(backdrop._lighting.reveal, backdrop._world.reveal, "edge lights dim with their tiles")


func test_the_same_seed_builds_the_same_dungeon():
	var a := _backdrop()
	var b := _backdrop()
	a.build()
	b.build()
	assert_eq(a._state.tiles.layers[0], b._state.tiles.layers[0])
	assert_eq(a._state.entities.enemies.size(), b._state.entities.enemies.size())


func test_it_can_build_from_overworld_terrains_alone():
	data.library.dungeons = {}
	data.library.terrains = {23: TestOverworldTerrain.terrain()}
	assert_true(DungeonBackdrop.can_build(data))
	var backdrop := _backdrop()
	backdrop.build()
	assert_true(backdrop.built)
	assert_eq(backdrop._state.tiles.dungeon_id, -1, "an overworld keeps the daylit ambient")
	assert_eq(backdrop._state.tiles.width, DungeonBackdrop.OVERWORLD_TILES)


func test_a_pinned_scene_builds_that_scene():
	data.library.terrains = {23: TestOverworldTerrain.terrain()}
	var backdrop := _backdrop()
	backdrop.scene = "dungeon"
	backdrop.build()
	assert_eq(backdrop._state.tiles.dungeon_id, 0)
	backdrop.scene = "overworld"
	backdrop.build()
	assert_eq(backdrop._state.tiles.dungeon_id, -1)


func test_auto_rolls_both_scenes():
	data.library.terrains = {23: TestOverworldTerrain.terrain()}
	var backdrop := _backdrop()
	var seen := {}
	for seed_value in range(1, 21):
		backdrop.seed_value = seed_value
		backdrop.build()
		seen[backdrop._state.tiles.dungeon_id] = true
	assert_true(seen.has(0) and seen.has(-1), "twenty rolls see a dungeon and an overworld")


func test_the_overworld_sweep_crosses_the_realm_then_rerolls():
	data.library.dungeons = {}
	data.library.terrains = {23: TestOverworldTerrain.terrain()}
	var backdrop := _backdrop()
	backdrop.build()
	var start := backdrop._camera.position
	var centre := backdrop._bounds.get_center()
	assert_gt(start.distance_to(centre), backdrop._bounds.size.x * 0.3, "it starts out by the shore")
	assert_gt(backdrop._state.entities.enemies.size(), 0, "the realm is populated")
	for enemy in backdrop._state.entities.enemies.values():
		assert_false(backdrop._state.tiles.blocks(enemy["pos"], int(enemy["size"])), "clear of obstacles")
	backdrop._travel_left = 1.0
	backdrop.step(0.1)
	assert_true(backdrop._rerolling, "a finished sweep fades to a fresh scene")


func test_a_live_overworld_build_is_spread_over_frames():
	data.library.dungeons = {}
	data.library.terrains = {23: TestOverworldTerrain.terrain()}
	var made := DungeonBackdrop.new()
	made.game_data = data
	made.seed_value = 5
	add_child_autofree(made)
	made.size = Vector2(256, 256)
	assert_false(made.built, "still generating after the first slice")
	var frames := 0
	while not made.built and frames < 600:
		await get_tree().process_frame
		frames += 1
	assert_true(made.built, "finished a few frames later")
	assert_gt(made._state.tiles.layers[0].size(), 0)


func test_a_phone_keeps_the_cheaper_torch_hall():
	var was := PhoneLayout.on
	PhoneLayout.on = true
	var screen := _login_screen()   # dungeon data is loaded, but a phone skips it
	add_child_autofree(screen)
	assert_null(screen._dungeon, "no scrolling dungeon on a phone")
	assert_not_null(screen._backdrop, "the torchlit hall instead")
	PhoneLayout.on = was


func test_desktop_with_data_gets_the_scrolling_dungeon():
	var was := PhoneLayout.on
	PhoneLayout.on = false
	var screen := _login_screen()
	add_child_autofree(screen)
	assert_not_null(screen._dungeon, "the scrolling dungeon on desktop")
	assert_null(screen._backdrop)
	PhoneLayout.on = was


## A login screen whose server list fetch answers from a fake backend, not
## the network.
func _login_screen() -> LoginScreen:
	var service := DataService.new()
	service.backend = FakeHttpBackend.new()
	service.base_url = "http://data.test"
	add_child_autofree(service)
	var screen := LoginScreen.new()
	screen.data_service = service
	screen.game_data = data
	return screen


func test_a_rebuild_tells_the_renderer_to_drop_the_last_scene():
	# Otherwise the previous scene shows wherever the new one has no tile, such
	# as the gaps between a dungeon's rooms after an overworld.
	var backdrop := _backdrop()
	backdrop.build()
	assert_true(backdrop._state.tiles.cleared, "the first build is a new map")
	backdrop._state.tiles.cleared = false
	backdrop.build()
	assert_true(backdrop._state.tiles.cleared, "a re-roll is a new map too")


func test_an_enemy_with_no_speed_stays_put():
	data.library.enemies[2]["maxSpeed"] = 0
	_assert_enemy_2_never_moves()


func test_an_enemy_standing_still_in_its_first_phase_stays_put():
	data.library.enemies[2]["phases"] = [{"movement": {"type": "STATIC"}}]
	_assert_enemy_2_never_moves()


func _assert_enemy_2_never_moves() -> void:
	var backdrop := _backdrop()
	backdrop.build()
	var enemies: Dictionary = backdrop._state.entities.enemies
	var homes: Dictionary = {}
	for id in enemies:
		if enemies[id]["enemy_id"] == 2:
			homes[id] = enemies[id]["pos"]
	assert_gt(homes.size(), 0, "the fixed spawn (enemy 2) is placed")
	for frame in 300:
		backdrop._drift_enemies(1.0 / 60.0)
	for id in homes:
		assert_eq(enemies[id]["pos"], homes[id], "a static enemy never drifts")
