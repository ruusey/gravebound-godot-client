extends GutTest

## Forgot password: ask for a code, then send the code and the new password;
## the fields are checked before anything is sent.

var backend: FakeHttpBackend
var service: DataService
var form: ForgotPasswordForm
var statuses: Array


func before_each():
	backend = FakeHttpBackend.new()
	service = autofree(DataService.new())
	service.backend = backend
	form = ForgotPasswordForm.new(service)
	add_child_autofree(form)
	form.open("")
	statuses = []
	form.status_changed.connect(func(text: String, error: bool) -> void: statuses.append([text, error]))


func test_needs_an_email_before_sending():
	await form.send_code()
	assert_eq(backend.requests.size(), 0)
	assert_true(statuses[-1][1])
	assert_false(form.code_step.visible)


func test_send_code_posts_the_normalized_email_and_shows_the_code_step():
	backend.push_json(200, "ok")
	form.email.text = "  Someone@Example.com "
	await form.send_code()
	var request: Dictionary = backend.requests[0]
	assert_string_ends_with(request["url"], "/admin/account/password/forgot")
	assert_eq(JSON.parse_string(request["body"]), {"email": "someone@example.com"})
	assert_true(form.code_step.visible)


func test_a_disabled_service_says_why():
	backend.push_json(503, {"message": "Password reset unavailable", "reason": "Ask a moderator on Discord."})
	form.email.text = "a@b.c"
	await form.send_code()
	assert_eq(statuses[-1], ["Ask a moderator on Discord.", true])
	assert_false(form.code_step.visible)


func test_reset_checks_fields_then_sends_code_and_password():
	form.email.text = "a@b.c"
	form.code.text = "123456"
	form.new_password.text = "one"
	form.confirm.text = "two"
	assert_eq(form.problem(), "The new passwords don't match.")
	form.confirm.text = "one"
	var done := []
	form.reset_done.connect(func(address: String) -> void: done.append(address))
	backend.push_json(200, "Password reset.")
	await form.reset()
	assert_eq(JSON.parse_string(backend.requests[0]["body"]),
		{"email": "a@b.c", "code": "123456", "newPassword": "one"})
	assert_eq(done, ["a@b.c"])


func test_a_wrong_code_is_shown():
	form.email.text = "a@b.c"
	form.code.text = "000000"
	form.new_password.text = "x"
	form.confirm.text = "x"
	backend.push_json(400, {"message": "Failed to reset password", "reason": "That code is wrong or has expired. Ask for a new one."})
	await form.reset()
	assert_eq(statuses[-1], ["That code is wrong or has expired. Ask for a new one.", true])
