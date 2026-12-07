extends GutTest

## The tip card at the top of the screen: the map's trigger rects, and the
## cards the server pushes (TutorialCardPacket).

const MAP_ID := 2

var state: RealmState
var content: GameData
var prompt: DialoguePrompt


func before_each():
	content = GameData.new()
	await content.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	state = RealmState.new(content)
	state.local.id = 9
	state.local.size = 32
	state.tiles.map_id = MAP_ID
	prompt = DialoguePrompt.new()
	prompt.setup(state, content)
	add_child_autofree(prompt)


func _push(header: String, text: String, duration_ms: int) -> void:
	state.apply_packet("TutorialCardPacket", {"header": header, "text": text, "durationMs": duration_ms})


func _add_trigger(header: String) -> void:
	content.maps._library.maps[MAP_ID]["dialogueTriggers"] = [
		{"x": 0, "y": 0, "width": 640, "height": 640, "header": header, "text": "rect text", "once": false}]


func test_a_pushed_card_shows_its_header_and_text():
	_push("Slowed", "You move at half speed.", 5000)
	prompt._process(0.0)
	assert_true(prompt.visible)
	assert_eq(prompt._header.text, "Slowed")
	assert_eq(prompt._body.text, "You move at half speed.")


func test_a_pushed_card_goes_away_when_its_time_is_up():
	_push("Slowed", "You move at half speed.", 5000)
	state.card["until_ms"] = Time.get_ticks_msec() - 1
	prompt._process(0.0)
	assert_false(prompt.visible)


func test_a_pushed_card_wins_over_the_rect_until_it_expires():
	_add_trigger("Gallery")
	state.local.position = Vector2(100, 100)
	prompt._process(0.0)
	assert_eq(prompt._header.text, "Gallery")
	_push("Homing shots", "Keep moving.", 5000)
	prompt._process(0.0)
	assert_eq(prompt._header.text, "Homing shots")
	state.card["until_ms"] = Time.get_ticks_msec() - 1
	prompt._process(0.0)
	assert_eq(prompt._header.text, "Gallery")


func test_no_card_shows_before_the_player_is_in_a_realm():
	state.local.id = 0
	_push("Slowed", "You move at half speed.", 5000)
	prompt._process(0.0)
	assert_false(prompt.visible)
