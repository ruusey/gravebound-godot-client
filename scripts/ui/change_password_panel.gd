class_name ChangePasswordPanel
extends Control

## Change password, over the dimmed home screen: the current password, the
## new one twice, Change and Cancel. Checks the fields before sending; the
## data service checks the current password. Closes itself on success and
## says so through `changed`.

signal changed()

const WIDTH := 400

var data_service: DataService

var panel: PanelContainer
var current: LineEdit
var new_password: LineEdit
var confirm: LineEdit
var status: Label
var change_button: Button
var cancel_button: Button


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
	var title := HudWidgets.label("Change password", 18, OptionsPanel.HEADING)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	current = _field(column, "current password")
	new_password = _field(column, "new password")
	confirm = _field(column, "new password again")
	confirm.text_submitted.connect(func(_text: String) -> void: submit())
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size = Vector2(WIDTH - 24, 0)
	column.add_child(status)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	column.add_child(buttons)
	cancel_button = InventoryLayout.button(buttons, "Cancel", close)
	change_button = InventoryLayout.button(buttons, "Change", submit)
	TouchSize.grow_all(panel)


func open() -> void:
	for field in [current, new_password, confirm]:
		field.text = ""
	_set_status("", false)
	set_busy(false)
	visible = true
	current.grab_focus.call_deferred()


func close() -> void:
	visible = false


## What is wrong with the fields before anything is sent, or "".
func problem() -> String:
	if current.text == "":
		return "Enter your current password."
	if new_password.text == "":
		return "Enter a new password."
	if new_password.text != confirm.text:
		return "The new passwords don't match."
	if new_password.text == current.text:
		return "The new password is the same as the current one."
	return ""


func submit() -> void:
	if change_button.disabled:
		return
	var wrong := problem()
	if wrong != "":
		_set_status(wrong, true)
		return
	set_busy(true)
	_set_status("Changing the password ...", false)
	var result: Dictionary = await data_service.change_password(current.text, new_password.text)
	set_busy(false)
	if not result["success"]:
		_set_status(reason(str(result["result"])), true)
		return
	for field in [current, new_password, confirm]:
		field.text = ""
	close()
	changed.emit()


## The service's reason without the "HTTP 400: " the transport puts in front.
static func reason(error: String) -> String:
	var regex := RegEx.create_from_string("^HTTP \\d+: ")
	return regex.sub(error, "")


func set_busy(busy: bool) -> void:
	change_button.disabled = busy
	cancel_button.disabled = busy


func _set_status(text: String, is_error: bool) -> void:
	status.text = text
	status.add_theme_color_override("font_color", Color(1, 0.45, 0.4) if is_error else Color(0.8, 0.8, 0.8))


func _field(column: Container, hint: String) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = hint
	field.secret = true
	column.add_child(field)
	return field
