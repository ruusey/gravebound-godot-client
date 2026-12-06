extends GutTest

## The home screen's signed-in block: who is signed in beside Sign out, then
## Buy Fame (while fame is on sale), Change email and Change password on a row
## of their own between two rules.


func _buttons(row: SignedInRow) -> Array:
	return row.find_children("*", "Button", true, false)


func _texts(buttons: Array) -> Array:
	return buttons.map(func(button: Button) -> String: return button.text)


func test_buy_fame_hidden_until_on_sale():
	var opened := [0]
	var row: SignedInRow = autofree(SignedInRow.new(func() -> void: pass, func() -> void: opened[0] += 1))
	var buy: Button = _buttons(row)[1]
	assert_eq(buy.text, "Buy Fame")
	assert_false(buy.visible)
	row.show_buy_fame(true)
	assert_true(buy.visible)
	buy.pressed.emit()
	assert_eq(opened[0], 1)
	row.show_buy_fame(false)
	assert_false(buy.visible)


func test_no_buy_fame_without_a_handler():
	var row: SignedInRow = autofree(SignedInRow.new(func() -> void: pass))
	row.show_buy_fame(true)
	assert_eq(_texts(_buttons(row)), ["Sign out"])
	assert_false(row._actions.visible, "no actions, no actions row")


func test_confirm_email_hidden_until_the_email_is_unconfirmed():
	var opened := [0]
	var row: SignedInRow = autofree(SignedInRow.new(func() -> void: pass, Callable(), Callable(),
		func() -> void: pass, func() -> void: opened[0] += 1))
	assert_eq(_texts(row._actions.get_children()), ["Confirm email", "Change email"])
	var confirm: Button = row._actions.get_child(0)
	assert_false(confirm.visible)
	row.show_confirm_email(true)
	assert_true(confirm.visible)
	confirm.pressed.emit()
	assert_eq(opened[0], 1)
	row.show_confirm_email(false)
	assert_false(confirm.visible)


func test_change_password_opens_from_the_actions_row():
	var opened := [0]
	var row: SignedInRow = autofree(SignedInRow.new(func() -> void: pass, Callable(),
		func() -> void: opened[0] += 1))
	assert_eq(_texts(_buttons(row)), ["Sign out", "Change password"])
	_buttons(row)[1].pressed.emit()
	assert_eq(opened[0], 1)


func test_sign_out_sits_beside_the_name_and_the_actions_below_between_rules():
	var row: SignedInRow = autofree(SignedInRow.new(func() -> void: pass, func() -> void: pass,
		func() -> void: pass, func() -> void: pass))
	row.show_buy_fame(true)
	var parts := row.get_children()
	assert_eq(parts.size(), 4, "account line, rule, actions, rule")
	assert_eq(_texts(parts[0].find_children("*", "Button", true, false)), ["Sign out"])
	assert_true(parts[1] is HSeparator and parts[3] is HSeparator)
	assert_eq(parts[2], row._actions)
	assert_eq(_texts(row._actions.get_children()), ["Buy Fame", "Change email", "Change password"])
	assert_true(parts[1].visible and row._actions.visible and parts[3].visible)


func test_the_actions_row_and_rules_hide_when_only_buy_fame_could_show():
	var row: SignedInRow = autofree(SignedInRow.new(func() -> void: pass, func() -> void: pass))
	assert_false(row._actions.visible, "Buy Fame not on sale yet")
	row.show_buy_fame(true)
	assert_true(row._actions.visible)
	assert_true(row._rules[0].visible and row._rules[1].visible)
	row.show_buy_fame(false)
	assert_false(row._rules[0].visible, "rules go with the row")
