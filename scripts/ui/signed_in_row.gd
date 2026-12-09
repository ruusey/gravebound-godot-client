class_name SignedInRow
extends VBoxContainer

## What the sign-in form gives way to once the account is listed: who is
## signed in beside Sign out, then the account's other actions on a row of
## their own between two rules. Both references leave the sign-in behind at
## this point; keeping the form under the characters ran the Enter realm
## button off the bottom of a phone's rows. Buy Fame shows while the data
## service is selling fame, Confirm email while the account's email is
## unconfirmed, and Change email and Change password whenever their handlers
## are given. The row wraps when it runs out of width. With none of them
## showing, the actions row and its rules hide too.

## Pixels between the action buttons, so the row reads as separate buttons.
const ACTION_GAP := 18

var _name: Label
var _buy_fame: Button
var _confirm_email: Button
var _actions: HFlowContainer
var _rules: Array[HSeparator] = []


func _init(on_sign_out: Callable, on_buy_fame := Callable(), on_change_password := Callable(),
		on_change_email := Callable(), on_confirm_email := Callable()) -> void:
	visible = false
	var account := HBoxContainer.new()
	add_child(account)
	_name = Label.new()
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
	account.add_child(_name)
	InventoryLayout.button(account, "Sign out", on_sign_out)

	_rules.append(_rule())
	_actions = HFlowContainer.new()
	_actions.alignment = FlowContainer.ALIGNMENT_CENTER
	_actions.add_theme_constant_override("h_separation", ACTION_GAP)
	_actions.add_theme_constant_override("v_separation", ACTION_GAP / 2)
	add_child(_actions)
	_rules.append(_rule())
	if on_buy_fame.is_valid():
		_buy_fame = InventoryLayout.button(_actions, "Buy Fame", on_buy_fame)
		_buy_fame.visible = false
	if on_confirm_email.is_valid():
		_confirm_email = InventoryLayout.button(_actions, "Confirm email", on_confirm_email)
		_confirm_email.visible = false
	if on_change_email.is_valid():
		InventoryLayout.button(_actions, "Change email", on_change_email)
	if on_change_password.is_valid():
		InventoryLayout.button(_actions, "Change password", on_change_password)
	_fit_actions()


func show_for(email: String) -> void:
	_name.text = tr("Signed in as %s") % email
	visible = true


func show_buy_fame(on: bool) -> void:
	if _buy_fame != null and _buy_fame.visible != on:
		_buy_fame.visible = on
		_fit_actions()


func show_confirm_email(on: bool) -> void:
	if _confirm_email != null and _confirm_email.visible != on:
		_confirm_email.visible = on
		_fit_actions()


func _rule() -> HSeparator:
	var rule := HSeparator.new()
	add_child(rule)
	return rule


## The actions row and its rules show only while one of its buttons does.
func _fit_actions() -> void:
	var any := _actions.get_children().any(func(button: Node) -> bool: return button.visible)
	_actions.visible = any
	for rule in _rules:
		rule.visible = any
