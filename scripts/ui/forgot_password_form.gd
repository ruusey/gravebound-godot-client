class_name ForgotPasswordForm
extends VBoxContainer

## Forgot password, in place of the sign-in fields: the email and Send code,
## then the emailed code and the new password twice. The service answers the
## same whether or not the email has an account. On success it hands the
## email up and the sign-in form takes over with it filled in.

signal reset_done(email: String)
signal status_changed(text: String, is_error: bool)
signal back()

var data_service: DataService

var email: LineEdit
var send_button: Button
var code: LineEdit
var new_password: LineEdit
var confirm: LineEdit
var reset_button: Button
var back_button: Button
## The code and new-password fields, shown once a code has been asked for.
var code_step: VBoxContainer


func _init(service: DataService = null) -> void:
	data_service = service


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	email = AccountForm.email_field()
	email.text_submitted.connect(func(_text: String) -> void: send_code())
	add_child(email)
	send_button = Button.new()
	send_button.text = "Send code"
	send_button.pressed.connect(send_code)
	add_child(send_button)
	code_step = VBoxContainer.new()
	code_step.add_theme_constant_override("separation", 8)
	code_step.visible = false
	add_child(code_step)
	code = LineEdit.new()
	code.placeholder_text = "code from the email"
	code.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	code_step.add_child(code)
	new_password = _secret("new password")
	confirm = _secret("new password again")
	confirm.text_submitted.connect(func(_text: String) -> void: reset())
	reset_button = Button.new()
	reset_button.text = "Reset password"
	reset_button.pressed.connect(reset)
	code_step.add_child(reset_button)
	back_button = Button.new()
	back_button.text = "Back to sign in"
	back_button.flat = true
	back_button.pressed.connect(func() -> void: back.emit())
	add_child(back_button)


## Starts over with the sign-in form's email, if it had one.
func open(email_text: String) -> void:
	email.text = email_text
	for field in [code, new_password, confirm]:
		field.text = ""
	code_step.visible = false
	set_busy(false)


func send_code() -> void:
	if send_button.disabled:
		return
	if email.text.strip_edges() == "" or not "@" in email.text:
		status_changed.emit("Enter your account's email address.", true)
		return
	set_busy(true)
	status_changed.emit("Sending a code ...", false)
	var result: Dictionary = await data_service.request_password_reset(AccountForm.normalized(email.text))
	set_busy(false)
	if not result["success"]:
		status_changed.emit(ChangePasswordPanel.reason(str(result["result"])), true)
		return
	code_step.visible = true
	code.grab_focus.call_deferred()
	status_changed.emit("If an account uses that email, a code is on its way. It expires in 15 minutes.", false)


## What is wrong with the code step's fields, or "".
func problem() -> String:
	if code.text.strip_edges() == "":
		return "Enter the code from the email."
	if new_password.text == "":
		return "Enter a new password."
	if new_password.text != confirm.text:
		return "The new passwords don't match."
	return ""


func reset() -> void:
	if reset_button.disabled:
		return
	var wrong := problem()
	if wrong != "":
		status_changed.emit(wrong, true)
		return
	set_busy(true)
	status_changed.emit("Resetting the password ...", false)
	var address := AccountForm.normalized(email.text)
	var result: Dictionary = await data_service.reset_password(address, code.text.strip_edges(), new_password.text)
	set_busy(false)
	if not result["success"]:
		status_changed.emit(ChangePasswordPanel.reason(str(result["result"])), true)
		return
	reset_done.emit(address)


func set_busy(busy: bool) -> void:
	send_button.disabled = busy
	reset_button.disabled = busy
	back_button.disabled = busy


func _secret(hint: String) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = hint
	field.secret = true
	code_step.add_child(field)
	return field
