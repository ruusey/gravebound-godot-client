extends GutTest

## The chat log steps right of the panels over its corner: the bag, and the
## party and nearby lists beside it.

var panel: ChatPanel


func before_each():
	panel = ChatPanel.new()
	panel.setup(RealmState.new(null, func() -> int: return 0))
	add_child_autofree(panel)


func _home() -> Rect2:
	return panel._box.get_global_rect()


func test_nothing_over_it_leaves_it_home():
	var left := panel._box.offset_left
	panel._clear_of([Rect2()])
	assert_eq(panel._box.offset_left, left)


func test_it_steps_past_the_bag_and_the_column_beside_it():
	var home := _home()
	var bag := Rect2(0.0, home.position.y - 50.0, home.position.x + 40.0, 200.0)
	var column := Rect2(bag.end.x + 8.0, home.position.y - 50.0, 236.0, 200.0)
	panel._clear_of([bag, column])
	assert_eq(panel._box.offset_left, column.end.x + ChatPanel.MARGIN)


func test_a_column_clear_of_its_row_does_not_move_it_past():
	var home := _home()
	var bag := Rect2(0.0, home.position.y - 50.0, home.position.x + 40.0, 200.0)
	var column := Rect2(bag.end.x + 8.0, 0.0, 236.0, 20.0)
	panel._clear_of([bag, column])
	assert_eq(panel._box.offset_left, bag.end.x + ChatPanel.MARGIN)


func test_a_panel_it_fits_under_shortens_it_and_does_not_move_it():
	var foot := panel._foot()
	var loot := Rect2(8.0, 0.0, 236.0, foot - 90.0)
	assert_true(panel._fits_under(loot))
	assert_eq(panel._room_under([loot, Rect2()]), 90.0)
	assert_false(panel._fits_under(Rect2(8.0, 0.0, 236.0, foot - 30.0)), "too little left: it steps past")
	assert_eq(panel._room_under([Rect2(2000.0, 0.0, 236.0, foot - 90.0)]), INF, "not over its corner")
