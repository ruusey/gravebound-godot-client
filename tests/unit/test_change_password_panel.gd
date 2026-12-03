extends GutTest

## Change password: the fields are checked before anything is sent, the
## service's answer is shown, and success closes the panel.

var backend: FakeHttpBackend
var service: DataService
var panel: ChangePasswordPanel


func before_each():
	backend = FakeHttpBackend.new()
	service = autofree(DataService.new())
	service.backend = backend
	service.token = "tok-1"
	panel = ChangePasswordPanel.new(service)
	add_child_autofree(panel)
	panel.open()


func _fill(current: String, new_password: String, confirm: String) -> void:
	panel.current.text = current
	panel.new_password.text = new_password
	panel.confirm.text = confirm


func test_refuses_mismatched_new_passwords_without_sending():
	_fill("old", "new-1", "new-2")
	await panel.submit()
	assert_eq(panel.status.text, "The new passwords don't match.")
	assert_eq(backend.requests.size(), 0)
	assert_true(panel.visible)


func test_refuses_an_empty_or_unchanged_password():
	_fill("", "a", "a")
	assert_eq(panel.problem(), "Enter your current password.")
	_fill("old", "", "")
	assert_eq(panel.problem(), "Enter a new password.")
	_fill("same", "same", "same")
	assert_eq(panel.problem(), "The new password is the same as the current one.")


func test_sends_both_passwords_with_the_session_and_closes():
	var changed := [0]
	panel.changed.connect(func() -> void: changed[0] += 1)
	backend.push_json(200, "Password changed successfully")
	_fill("old", "new", "new")
	await panel.submit()
	var request: Dictionary = backend.requests[0]
	assert_string_ends_with(request["url"], "/admin/account/password")
	assert_true("Authorization: tok-1" in request["headers"])
	assert_eq(JSON.parse_string(request["body"]), {"currentPassword": "old", "newPassword": "new"})
	assert_false(panel.visible)
	assert_eq(changed[0], 1)


func test_shows_the_service_reason_and_stays_open():
	backend.push_json(400, {"message": "Failed to change password", "reason": "Current password is incorrect"})
	_fill("wrong", "new", "new")
	await panel.submit()
	assert_eq(panel.status.text, "Current password is incorrect")
	assert_true(panel.visible)
	assert_false(panel.change_button.disabled)


func test_signed_out_service_refuses_without_sending():
	service.token = ""
	var result: Dictionary = await service.change_password("a", "b")
	assert_false(result["success"])
	assert_eq(backend.requests.size(), 0)
