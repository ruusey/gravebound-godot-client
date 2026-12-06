class_name ConfirmEmailPanel
extends Control

## Confirms the account's current email, over the dimmed home screen. A new
## account opens it with the welcome email's code already sent; the home
## screen's Confirm email opens it with none sent yet, so its first press sends
## one to the address the account has. Entering the code confirms it so a
## forgotten password can be reset. Later closes it. Says so through
## `confirmed` once done.

signal confirmed(email: String)

const WIDTH := 400

var data_service: DataService

var panel: PanelContainer
var message: Label
var code: LineEdit
var confirm_button: Button
var resend_button: Button
var later_button: Button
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
	var title := HudWidgets.label("Confirm your email", 18, OptionsPanel.HEADING)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	message = Label.new()
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size = Vector2(WIDTH - 24, 0)
	column.add_child(message)
	code = LineEdit.new()
	code.placeholder_text = "code from the email"
	code.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	code.text_submitted.connect(func(_text: String) -> void: confirm())
	column.add_child(code)
	confirm_button = Button.new()
	confirm_button.text = "Confirm"
	confirm_button.pressed.connect(confirm)
	column.add_child(confirm_button)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size = Vector2(WIDTH - 24, 0)
	column.add_child(status)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	column.add_child(buttons)
	later_button = InventoryLayout.button(buttons, "Later", close)
	resend_button = InventoryLayout.button(buttons, "Send a new code", resend)
	TouchSize.grow_all(panel)


func open(email: String, welcome := true) -> void:
	if welcome:
		message.text = ("Welcome to GraveBound! We sent a code to %s. Enter it to confirm your email, "
			+ "so a forgotten password can be reset. Not there? Check your spam folder.") % email
	else:
		message.text = ("Press Send code and we'll email a code to %s. Enter it to confirm your email, "
			+ "so a forgotten password can be reset. Not there? Check your spam folder.") % email
	resend_button.text = "Send a new code" if welcome else "Send code"
	code.text = ""
	_set_status("", false)
	set_busy(false)
	visible = true
	code.grab_focus.call_deferred()


func close() -> void:
	visible = false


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
		_set_status(ChangePasswordPanel.reason(str(result["result"])), true)
		return
	close()
	confirmed.emit(str(result["result"]))


func resend() -> void:
	if resend_button.disabled:
		return
	set_busy(true)
	_set_status("Sending a new code ...", false)
	var result: Dictionary = await data_service.resend_email_code()
	set_busy(false)
	if not result["success"]:
		_set_status(ChangePasswordPanel.reason(str(result["result"])), true)
		return
	resend_button.text = "Send a new code"
	code.text = ""
	code.grab_focus.call_deferred()
	_set_status("A code is on its way. It expires in 15 minutes.", false)


func set_busy(busy: bool) -> void:
	confirm_button.disabled = busy
	resend_button.disabled = busy
	later_button.disabled = busy


func _set_status(text: String, is_error: bool) -> void:
	status.text = text
	status.add_theme_color_override("font_color", Color(1, 0.45, 0.4) if is_error else Color(0.8, 0.8, 0.8))
