extends GutTest

## Confirm email: after registering (the welcome email's code), or from the
## home screen (no code sent yet), a new code on request, and Later.

var backend: FakeHttpBackend
var service: DataService
var panel: ConfirmEmailPanel


func before_each():
	backend = FakeHttpBackend.new()
	service = autofree(DataService.new())
	service.backend = backend
	service.token = "tok-1"
	panel = ConfirmEmailPanel.new(service)
	add_child_autofree(panel)


func test_open_names_the_address_the_code_went_to():
	panel.open("new@example.com")
	assert_true(panel.visible)
	assert_string_contains(panel.message.text, "new@example.com")
	assert_eq(backend.requests.size(), 0, "the welcome email already carried a code")


func test_from_the_home_screen_nothing_is_sent_until_asked():
	panel.open("me@example.com", false)
	assert_string_contains(panel.message.text, "me@example.com")
	assert_eq(panel.resend_button.text, "Send code")
	assert_eq(backend.requests.size(), 0)
	backend.push_json(200, {"pendingEmail": "me@example.com"})
	await panel.resend()
	assert_string_ends_with(backend.requests[0]["url"], "/admin/account/email/resend")
	assert_eq(panel.resend_button.text, "Send a new code")


func test_confirm_needs_a_code_first():
	panel.open("new@example.com")
	await panel.confirm()
	assert_eq(panel.status.text, "Enter the code from the email.")
	assert_eq(backend.requests.size(), 0)


func test_the_right_code_confirms_and_closes():
	panel.open("new@example.com")
	var confirmed := []
	panel.confirmed.connect(func(email: String) -> void: confirmed.append(email))
	panel.code.text = " 123456 "
	backend.push_json(200, {"email": "new@example.com"})
	await panel.confirm()
	assert_string_ends_with(backend.requests[0]["url"], "/admin/account/email/confirm")
	assert_eq(JSON.parse_string(backend.requests[0]["body"]), {"code": "123456"})
	assert_eq(confirmed, ["new@example.com"])
	assert_false(panel.visible)


func test_a_wrong_code_says_why_and_stays_open():
	panel.open("new@example.com")
	panel.code.text = "000000"
	backend.push_json(400, {"message": "Failed to confirm email",
		"reason": "That code is wrong or has expired. Ask for a new one."})
	await panel.confirm()
	assert_eq(panel.status.text, "That code is wrong or has expired. Ask for a new one.")
	assert_true(panel.visible)
	assert_false(panel.confirm_button.disabled, "usable again")


func test_send_a_new_code_asks_the_service_and_says_so():
	panel.open("new@example.com")
	panel.code.text = "999999"
	backend.push_json(200, {"pendingEmail": "new@example.com"})
	await panel.resend()
	assert_string_ends_with(backend.requests[0]["url"], "/admin/account/email/resend")
	assert_eq(panel.code.text, "")
	assert_string_contains(panel.status.text, "A code is on its way")


func test_a_held_back_code_says_to_wait():
	panel.open("new@example.com")
	backend.push_json(400, {"message": "Failed to send a code",
		"reason": "A code was sent a moment ago. Wait a minute and try again."})
	await panel.resend()
	assert_eq(panel.status.text, "A code was sent a moment ago. Wait a minute and try again.")


func test_later_closes_without_sending_anything():
	panel.open("new@example.com")
	panel.later_button.pressed.emit()
	assert_false(panel.visible)
	assert_eq(backend.requests.size(), 0)
