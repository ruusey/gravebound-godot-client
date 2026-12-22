extends GutTest

## Chat bubbles draw the items they name, as the chat log does.

var stack: HeadStack


func before_each():
	var content := GameData.new()
	await content.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	HeadStack.links = ChatItemLinks.new(content)
	stack = HeadStack.new()
	add_child_autofree(stack)


func after_each():
	HeadStack.links = null


func _say(text: String) -> void:
	stack.show_stack([], [], {"message": text, "alpha": 1.0})


func test_a_line_naming_an_item_shows_its_sprite_and_name():
	_say("wts short bow 5k")
	assert_true(stack._bubble_items.visible)
	assert_false(stack._bubble_text.visible)
	assert_eq(stack._bubble_items.get_parsed_text(), "wts   [Short Bow] 5k", "a character each for the sprite and the gap")


func test_a_plain_line_stays_a_plain_label():
	_say("hello there")
	assert_true(stack._bubble_text.visible)
	assert_false(stack._bubble_items.visible)
	assert_eq(stack._bubble_text.text, "hello there")


func test_the_next_plain_line_puts_the_label_back():
	_say("[300]")
	assert_true(stack._bubble_items.visible)
	_say("thanks")
	assert_false(stack._bubble_items.visible)
	assert_eq(stack._bubble_text.text, "thanks")


func test_an_item_bubble_is_no_wider_than_the_wrap():
	_say("selling short bow and health potion and vit crystal shard for a lot of fame please")
	await get_tree().process_frame
	_say("selling short bow and health potion and vit crystal shard for a lot of fame please")
	assert_lte(stack._bubble_items.size.x, HeadStack.BUBBLE_WRAP + 1.0)
	assert_gt(stack._bubble.size.y, 28.0, "wraps onto more rows")


func test_without_links_every_bubble_is_text():
	HeadStack.links = null
	_say("wts short bow")
	assert_true(stack._bubble_text.visible)
	assert_eq(stack._bubble_text.text, "wts short bow")
