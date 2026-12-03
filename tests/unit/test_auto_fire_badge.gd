extends GutTest

## The HUD chip that shows while auto-fire is on.

var state: RealmState
var badge: AutoFireBadge
var firing := [false]


func before_each():
	var content := GameData.new()
	await content.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	state = RealmState.new(content)
	firing[0] = false
	badge = AutoFireBadge.new()
	badge.setup(state)
	badge.on = func() -> bool: return firing[0]
	badge.above = func() -> float: return 500.0
	add_child_autofree(badge)


func _in_realm() -> void:
	state.local.enter_realm({"playerId": 9, "classId": 0})


func test_hidden_while_auto_fire_is_off():
	_in_realm()
	badge._process(0.0)
	assert_false(badge.visible)


func test_shows_in_a_realm_with_auto_fire_on_and_names_its_key():
	_in_realm()
	firing[0] = true
	badge._process(0.0)
	assert_true(badge.visible)
	assert_eq(badge.text(), "AUTO-FIRE  [%s]" % KeyBindings.binding_name("toggle_auto_fire"))
	assert_lt(badge._chip.position.y + badge._chip.size.y, 500.0, "sits above the ability bar")


func test_hidden_outside_a_realm_even_when_on():
	firing[0] = true
	badge._process(0.0)
	assert_false(badge.visible)


func test_goes_away_when_auto_fire_turns_off():
	_in_realm()
	firing[0] = true
	badge._process(0.0)
	firing[0] = false
	badge._process(0.0)
	assert_false(badge.visible)
