extends GutTest

## The character list opens on the character played last.

var picker: CharacterPicker


func before_each():
	picker = CharacterPicker.new()
	add_child_autofree(picker)


func _uuids() -> Array:
	var uuids := []
	for character in picker._pages[picker.tabs.current_tab]:
		uuids.append(character["characterUuid"])
	return uuids


func test_most_recently_played_comes_first():
	picker.show_characters([
		{"characterUuid": "old", "characterClass": 0, "lastPlayed": "2026-12-01T10:00:00.000+00:00"},
		{"characterUuid": "new", "characterClass": 0, "lastPlayed": "2026-12-21T09:30:00.000+00:00"},
		{"characterUuid": "mid", "characterClass": 0, "lastPlayed": "2026-12-15T23:59:59.000+00:00"},
	])
	assert_eq(_uuids(), ["new", "mid", "old"])
	assert_eq(picker.selected()["characterUuid"], "new", "the cursor starts on the one played last")


func test_never_played_go_last_in_service_order():
	picker.show_characters([
		{"characterUuid": "a", "characterClass": 0},
		{"characterUuid": "b", "characterClass": 0, "lastPlayed": "2026-12-20T00:00:00.000+00:00"},
		{"characterUuid": "c", "characterClass": 0, "lastPlayed": null},
	])
	assert_eq(_uuids(), ["b", "a", "c"])


func test_graveyard_sorts_too():
	picker.show_characters([
		{"characterUuid": "first", "characterClass": 0, "deleted": "2026-11-01T00:00:00Z",
			"lastPlayed": "2026-11-01T00:00:00.000+00:00"},
		{"characterUuid": "second", "characterClass": 0, "deleted": "2026-12-01T00:00:00Z",
			"lastPlayed": "2026-12-01T00:00:00.000+00:00"},
	])
	assert_eq(picker.tabs.current_tab, CharacterPicker.GRAVEYARD)
	assert_eq(_uuids(), ["second", "first"])


func test_select_newest_picks_the_one_just_created():
	picker.show_characters([
		{"characterUuid": "played", "characterClass": 0, "lastPlayed": "2026-12-21T12:00:00.000+00:00"},
		{"characterUuid": "created", "characterClass": 0, "lastPlayed": "2026-12-20T00:00:00.000+00:00"},
	])
	picker.select_newest()
	assert_eq(picker.selected()["characterUuid"], "created")
