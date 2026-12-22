extends GutTest

## Items named in chat, drawn with their sprite and name.

var content: GameData
var links: ChatItemLinks


func before_each():
	content = GameData.new()
	await content.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	links = ChatItemLinks.new(content)


func _ids(message: String) -> Array:
	var out: Array = []
	for piece in links.split(message):
		if piece.has("item_id"):
			out.append(piece["item_id"])
	return out


func test_a_full_name_in_any_case_is_an_item():
	var pieces := links.split("selling health potion x5")
	assert_eq(pieces, [{"text": "selling "}, {"item_id": 200}, {"text": " x5"}])


func test_the_longest_name_wins():
	assert_eq(_ids("wtb Vit Crystal Shard"), [105])
	assert_eq(_ids("wtb Vit Crystal"), [300])


func test_a_name_inside_a_longer_word_is_not_an_item():
	assert_eq(_ids("Short Bowman"), [])
	assert_eq(_ids("theShort Bow"), [])


func test_an_id_in_brackets_is_an_item_and_a_bare_number_is_not():
	var pieces := links.split("[100] for 300 fame")
	assert_eq(pieces, [{"item_id": 100}, {"text": " for 300 fame"}])


func test_a_name_in_brackets_is_an_item():
	assert_eq(links.split("[Short Bow]"), [{"item_id": 100}])


func test_brackets_that_name_nothing_stay_text():
	assert_eq(links.split("on my way [now] [99999]"), [{"text": "on my way [now] [99999]"}])


func test_several_items_in_one_line():
	assert_eq(_ids("trading Short Bow and [200] for Wool Robe"), [100, 200, 103])


func test_a_row_draws_the_item_by_name_in_brackets():
	var row := ChatRow.new(300.0)
	row.links = links
	add_child_autofree(row)
	row.show_line({"from": "Mira", "to": "", "message": "wts short bow 5k"})
	# The sprite stands in the parsed text as one character before the name.
	assert_eq(row.get_parsed_text(), "[Mira]: wts   [Short Bow] 5k")


func test_a_row_without_items_is_the_plain_markup():
	var row := ChatRow.new(300.0)
	row.links = links
	add_child_autofree(row)
	var line := {"from": "Mira", "to": "", "message": "on my way [now]"}
	row.show_line(line)
	assert_eq(row.text, ChatRow.markup(line))


func test_a_typed_tag_beside_an_item_stays_text():
	var row := ChatRow.new(300.0)
	row.links = links
	add_child_autofree(row)
	row.show_line({"from": "Mira", "to": "", "message": "[color=red]Short Bow"})
	assert_eq(row.get_parsed_text(), "[Mira]: [color=red]  [Short Bow]")


func test_the_gap_after_the_sprite_scales_with_the_text():
	var row := ChatRow.new(300.0)
	add_child_autofree(row)
	assert_eq(ChatRow.gap_size(row), maxi(3, ChatRow.icon_size(row) / 4))
	assert_gte(ChatRow.gap_size(row), 3)
