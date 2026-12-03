extends GutTest

## Change email: the account's email and whether it is confirmed, a code sent
## to the new address with the current password, then the code.

var backend: FakeHttpBackend
var service: DataService
var panel: ChangeEmailPanel


func before_each():
	backend = FakeHttpBackend.new()
	service = autofree(DataService.new())
	service.backend = backend
	service.token = "tok-1"
	panel = ChangeEmailPanel.new(service)
	add_child_autofree(panel)


func test_open_shows_an_unconfirmed_email_and_puts_it_in_the_field():
	backend.push_json(200, {"email": "me@example.com", "verified": false, "available": true})
	await panel.open()
	assert_string_contains(panel.current_label.text, "not confirmed")
	assert_eq(panel.new_email.text, "me@example.com")


func test_open_shows_a_confirmed_email_and_leaves_the_field_empty():
	backend.push_json(200, {"email": "me@example.com", "verified": true, "available": true})
	await panel.open()
	assert_string_contains(panel.current_label.text, "(confirmed)")
	assert_eq(panel.new_email.text, "")


func test_a_guests_made_up_address_is_not_put_in_the_field():
	backend.push_json(200, {"email": "guest_1@grave-bound.com", "verified": false, "guest": true, "available": true})
	await panel.open()
	assert_string_contains(panel.current_label.text, "guest account")
	assert_eq(panel.new_email.text, "")


func test_send_code_needs_the_password_first():
	panel.visible = true
	panel.new_email.text = "new@example.com"
	await panel.send_code()
	assert_eq(panel.status.text, "Enter your current password.")
	assert_eq(backend.requests.size(), 0)


func test_send_code_then_confirm_changes_the_email():
	panel.visible = true
	var changed := []
	panel.changed.connect(func(email: String) -> void: changed.append(email))
	panel.new_email.text = " New@Example.com "
	panel.password.text = "pw"
	backend.push_json(200, {"pendingEmail": "new@example.com"})
	await panel.send_code()
	assert_string_ends_with(backend.requests[0]["url"], "/admin/account/email/change")
	assert_eq(JSON.parse_string(backend.requests[0]["body"]),
		{"currentPassword": "pw", "newEmail": "new@example.com"})
	assert_true(panel.code_step.visible)
	panel.code.text = "123456"
	backend.push_json(200, {"email": "new@example.com"})
	await panel.confirm()
	assert_string_ends_with(backend.requests[1]["url"], "/admin/account/email/confirm")
	assert_eq(changed, ["new@example.com"])
	assert_false(panel.visible)


func test_a_refusal_is_shown_and_the_code_step_stays_hidden():
	panel.visible = true
	panel.new_email.text = "taken@example.com"
	panel.password.text = "pw"
	backend.push_json(400, {"message": "Failed to change email", "reason": "Another account already uses that email."})
	await panel.send_code()
	assert_eq(panel.status.text, "Another account already uses that email.")
	assert_false(panel.code_step.visible)
