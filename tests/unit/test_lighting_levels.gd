extends GutTest

## The Graphics tab's lighting sliders: kept, shown in their sections, and read by
## the flat view's lighting.

const PATH := "user://test_lighting_levels.cfg"


func before_each():
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func after_each():
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_a_level_starts_at_its_default_stays_in_range_and_is_kept():
	var settings := GameSettings.new()
	for key in GameSettings.LEVELS:
		assert_eq(settings.level(key), float(GameSettings.LEVELS[key][1]), key)
	settings.load_from(PATH)
	settings.set_level("tile_glow", 0.4)
	settings.set_level("scene_brightness", 9.0)
	settings.set_level("no_such_level", 0.1)
	assert_eq(settings.level("scene_brightness"), 1.5, "held to its range")
	var again := GameSettings.new()
	again.load_from(PATH)
	assert_almost_eq(again.level("tile_glow"), 0.4, 0.001, "kept for next time")
	assert_eq(again.level("no_such_level"), 1.0)


func test_every_level_belongs_to_one_views_section():
	for key in GameSettings.LEVELS:
		assert_ne(key in GameSettings.FLAT_LEVELS, key in GameSettings.LEVELS_25D, key)


func test_a_row_shows_its_level_and_keeps_a_move():
	var settings := GameSettings.new()
	var row := LevelRow.new(settings, "bloom_intensity")
	add_child_autofree(row)
	assert_eq(row.value_label.text, "100%")
	row.slider.value = 0.5
	assert_eq(settings.level("bloom_intensity"), 0.5, "applied the moment it moves")
	assert_eq(row.value_label.text, "50%")


func test_only_the_lighting_of_the_view_in_use_shows():
	var settings := GameSettings.new()
	var options := OptionsPanel.new()
	options.setup(settings, null)
	add_child_autofree(options)
	await wait_process_frames(1)
	assert_eq(options.level_rows.size(), GameSettings.LEVELS.size(), "a slider a level")
	options.refresh()
	assert_true(options.lighting_flat.visible)
	assert_false(options.lighting_25d.visible)
	settings.set_on("view_25d", true)
	options.refresh()
	assert_false(options.lighting_flat.visible, "the flat sliders do nothing in the 2.5D view")
	assert_true(options.lighting_25d.visible)


func test_the_flat_view_reads_its_brightness_and_bloom_sliders():
	var content := GameData.new()
	await content.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	var state := RealmState.new(content, func() -> int: return 0)
	state.local.id = 1
	state.tiles.width = 8
	state.tiles.height = 8
	state.settings.set_on("lighting", true)
	var lighting := SceneLighting.new()
	add_child_autofree(lighting)
	lighting.setup(state, content)
	lighting._process(0.016)
	var base := lighting._ambient.color
	state.settings.set_level("scene_brightness", 1.2)
	state.settings.set_level("scene_brightness_25d", 0.5)
	state.settings.set_level("bloom_intensity", 0.5)
	lighting._process(0.016)
	assert_almost_eq(lighting._ambient.color.r, base.r * 1.2, 0.001, "its own slider, not the 2.5D view's")
	assert_almost_eq(lighting._glow.glow_intensity, SceneLighting.BLOOM_INTENSITY * 0.5, 0.001)
