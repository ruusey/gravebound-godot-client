extends GutTest

## The desktop chat's corner grip: dragged, the log's width and open height follow,
## the tail keeps its share, and the size is kept for next time.

const PATH := "user://test_chat_resize.cfg"

var state: RealmState
var panel: ChatPanel


func before_each():
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	state = RealmState.new(null, func() -> int: return 0)
	state.settings.load_from(PATH)
	panel = _panel()


## In a desktop-sized viewport: the test window is too small to drag in.
func _panel() -> ChatPanel:
	var view := SubViewport.new()
	view.size = Vector2i(1280, 720)
	add_child_autofree(view)
	var made := ChatPanel.new()
	made.setup(state)
	view.add_child(made)
	return made


func after_all():
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func _drag(moved: Vector2) -> void:
	panel.grip.pressed.emit()
	panel.grip.dragging = true
	panel._on_grip_dragged(moved)


func test_the_default_size_is_the_one_shipped():
	assert_eq(panel._width, float(ChatPanel.WIDTH - ChatPanel.MARGIN))
	assert_eq(panel._expanded_height, float(ChatPanel.EXPANDED_LINES * ChatPanel.ROW_HEIGHT))
	assert_eq(panel._lines(), ChatPanel.COMPACT_LINES)


func test_dragging_right_and_up_makes_it_wider_and_taller():
	_drag(Vector2(60.0, -36.0))
	assert_eq(panel._width, float(ChatPanel.WIDTH - ChatPanel.MARGIN) + 60.0)
	assert_eq(panel._expanded_height, float(ChatPanel.EXPANDED_LINES * ChatPanel.ROW_HEIGHT) + 36.0)
	assert_eq(panel._box.offset_right - panel._box.offset_left, panel._width, "the box follows")
	assert_eq(panel._rows.map(func(row: ChatRow) -> float: return row.custom_minimum_size.x).filter(
		func(width: float) -> bool: return width != panel._width), [], "and every row")
	assert_true(panel._is_expanded(), "held open while dragged")
	assert_eq(panel._lines(), roundi(panel._expanded_height / ChatPanel.ROW_HEIGHT * 9.0 / 21.0))


func test_it_never_grows_past_the_window():
	_drag(Vector2(5000.0, -5000.0))
	assert_eq(panel._width, 1280.0 - panel._box.offset_left - ChatPanel.MARGIN)
	assert_eq(panel._expanded_height, panel.tallest())
	assert_eq(panel.tallest(), 720.0 * ChatPanel.MAX_SCREEN_FRACTION - ChatPanel.INPUT_ROW)


func test_it_never_goes_below_the_least_size():
	_drag(Vector2(-5000.0, 5000.0))
	assert_eq(panel._width, ChatPanel.MIN_WIDTH)
	assert_eq(panel._expanded_height, float(ChatPanel.MIN_EXPANDED_LINES * ChatPanel.ROW_HEIGHT))
	assert_eq(panel._lines(), 3, "the tail shrinks with it, to three rows at least")


func test_letting_go_keeps_the_size_and_a_double_click_resets_it():
	_drag(Vector2(-100.0, 0.0))
	panel.grip.dragging = false
	panel.grip.released.emit()
	assert_eq(state.settings.chat_size.x, panel._width)
	var again := GameSettings.new()
	again.load_from(PATH)
	assert_eq(again.chat_size, state.settings.chat_size, "kept for next time")
	panel.grip.reset.emit()
	assert_eq(state.settings.chat_size, Vector2.ZERO)
	assert_eq(panel._width, float(ChatPanel.WIDTH - ChatPanel.MARGIN))


func test_a_kept_size_is_the_one_it_opens_at():
	state.settings.set_chat_size(Vector2(300.0, 540.0))
	var other := _panel()
	assert_eq(other._width, 300.0)
	assert_eq(other._expanded_height, 540.0)
	assert_eq(other._lines(), roundi(540.0 / ChatPanel.ROW_HEIGHT * ChatPanel.COMPACT_LINES / ChatPanel.EXPANDED_LINES))


func test_the_grip_reports_a_drag_from_where_it_was_pressed():
	var grip := ResizeGrip.new()
	add_child_autofree(grip)
	var moves: Array = []
	grip.dragged.connect(func(moved: Vector2) -> void: moves.append(moved))
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.global_position = Vector2(10, 10)
	grip._gui_input(press)
	var motion := InputEventMouseMotion.new()
	motion.global_position = Vector2(30, 4)
	grip._gui_input(motion)
	assert_eq(moves, [Vector2(20, -6)])
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	grip._gui_input(release)
	assert_false(grip.dragging)
