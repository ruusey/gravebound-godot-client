class_name ChangeEmailPanel
extends Control

## Change email, over the dimmed home screen. Shows the account's email and
## whether it is confirmed. The new address and the current password send a
## code to that address; the code confirms it, and only then does the email
## change. Entering the same address confirms it. Closes on success and
## hands the new email up through `changed`.

signal changed(email: String)

const WIDTH := 400

var data_service: DataService

var panel: PanelContainer
var current_label: Label
var new_email: LineEdit
var password: LineEdit
## A Steam-only account has no password, so none is asked for.
var platform_only := false
var send_button: Button
var code_step: VBoxContainer
var code: LineEdit
var confirm_button: Button
var cancel_button: Button
var status: Label


func _init(service: DataService = null) -> void:
	data_service = service


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(WIDTH, 0)
	panel.add_theme_stylebox_override("panel", TermsGate._box(Color(0.12, 0.10, 0.14), 12))
	centre.add_child(panel)
	var column := InventoryLayout.column(panel)
	var title := HudWidgets.label("Change email", 18, OptionsPanel.HEADING)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	current_label = Label.new()
	current_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	current_label.custom_minimum_size = Vector2(WIDTH - 24, 0)
	column.add_child(current_label)
	new_email = AccountForm.email_field()
	new_email.placeholder_text = "new email"
	column.add_child(new_email)
	password = LineEdit.new()
	password.placeholder_text = "current password"
	password.secret = true
	password.text_submitted.connect(func(_text: String) -> void: send_code())
	column.add_child(password)
	send_button = Button.new()
	send_button.text = "Send code"
	send_button.pressed.connect(send_code)
	column.add_child(send_button)
	code_step = VBoxContainer.new()
	code_step.add_theme_constant_override("separation", 8)
	code_step.visible = false
	column.add_child(code_step)
	code = LineEdit.new()
	code.placeholder_text = "code from the email"
	code.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	code.text_submitted.connect(func(_text: String) -> void: confirm())
	code_step.add_child(code)
	confirm_button = Button.new()
	confirm_button.text = "Confirm"
	confirm_button.pressed.connect(confirm)
	code_step.add_child(confirm_button)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size = Vector2(WIDTH - 24, 0)
	column.add_child(status)
	cancel_button = InventoryLayout.button(column, "Cancel", close)
	TouchSize.grow_all(panel)


func open() -> void:
	for field in [new_email, password, code]:
		field.text = ""
	code_step.visible = false
	current_label.text = ""
	_set_status("", false)
	set_busy(false)
	visible = true
	new_email.grab_focus.call_deferred()
	var account: Dictionary = await data_service.account_email()
	if account.is_empty():
		return
	show_account(str(account.get("email", "")), bool(account.get("verified", false)),
		bool(account.get("guest", false)), bool(account.get("platformOnly", false)))


## The account's email and whether it is confirmed. An unconfirmed one is
## put in the field, so confirming it is just the password and Send code; a
## guest's made-up address is not.
func show_account(email: String, verified: bool, guest := false, steam_only := false) -> void:
	platform_only = steam_only
	password.visible = not steam_only
	if steam_only:
		current_label.text = "This account signs in with Steam. Add an email to sign in on the web and desktop too."
	elif verified:
		current_label.text = tr("Your email: %s (confirmed)") % email
	elif guest:
		current_label.text = tr("Your email: %s (guest account). Enter a real one to confirm it.") % email
	else:
		current_label.text = ("Your email: %s (not confirmed). Confirm it, or enter a real one, "
			+ "so a forgotten password can be reset by email.") % email
		if new_email.text == "":
			new_email.text = email


func close() -> void:
	visible = false


func send_code() -> void:
	if send_button.disabled:
		return
	var address := AccountForm.normalized(new_email.text)
	if address == "" or not "@" in address:
		_set_status("Enter an email address.", true)
		return
	if password.text == "" and not platform_only:
		_set_status("Enter your current password.", true)
		return
	set_busy(true)
	_set_status("Sending a code ...", false)
	var result: Dictionary = await data_service.change_email(password.text, address)
	set_busy(false)
	if not result["success"]:
		_set_status(str(result["result"]), true)
		return
	password.text = ""
	code_step.visible = true
	code.grab_focus.call_deferred()
	_set_status("A code is on its way to %s. It expires in 15 minutes." % address, false)


func confirm() -> void:
	if confirm_button.disabled:
		return
	if code.text.strip_edges() == "":
		_set_status("Enter the code from the email.", true)
		return
	set_busy(true)
	_set_status("Confirming ...", false)
	var result: Dictionary = await data_service.confirm_email(code.text.strip_edges())
	set_busy(false)
	if not result["success"]:
		_set_status(str(result["result"]), true)
		return
	close()
	changed.emit(str(result["result"]))


func set_busy(busy: bool) -> void:
	send_button.disabled = busy
	confirm_button.disabled = busy
	cancel_button.disabled = busy


func _set_status(text: String, is_error: bool) -> void:
	status.text = text
	status.add_theme_color_override("font_color", Color(1, 0.45, 0.4) if is_error else Color(0.8, 0.8, 0.8))
