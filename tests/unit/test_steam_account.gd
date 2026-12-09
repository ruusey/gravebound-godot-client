extends GutTest

## Continue with Steam: a Web API ticket traded for the data service's session.

var fake: FakeSteamApi
var steam: SteamClient
var backend: FakeHttpBackend
var service: DataService


func before_each():
	fake = FakeSteamApi.new()
	steam = SteamClient.new(fake)
	add_child_autofree(steam)
	steam.set_process(false)
	backend = FakeHttpBackend.new()
	service = DataService.new()
	service.backend = backend
	service.base_url = "http://data.test"
	service.token = "tok"
	service.account_guid = "guid-1"
	add_child_autofree(service)


func test_a_persona_name_is_cut_to_an_account_name():
	assert_eq(SteamAccount.suggested_name("Grave Digger!"), "GraveDigger")
	assert_eq(SteamAccount.suggested_name("a_very_long_persona_name_here"), "a_very_long_pers")
	assert_eq(SteamAccount.suggested_name("!!"), "", "too short to suggest")
	assert_true(SteamAccount.valid_name("Grave_1"))
	assert_false(SteamAccount.valid_name("no spaces"))
	assert_false(SteamAccount.valid_name("ab"))


func test_continue_with_steam_signs_in_a_linked_account():
	steam.start()
	service.token = ""
	backend.push_json(200, {"linked": true, "accountGuid": "guid-9", "token": "steam-tok",
		"accountName": "GraveDigger", "platformOnly": true})
	fake.get_ticket_for_web_api.emit.call_deferred(7, 1, 1, PackedByteArray([0x0F]))
	var got: Dictionary = await SteamAccount.sign_in(service, steam)
	assert_true(got["linked"])
	assert_eq(service.token, "steam-tok")
	assert_eq(service.account_guid, "guid-9")
	var request: Dictionary = backend.requests[0]
	assert_eq(request["url"], "http://data.test/admin/account/platform/steam/login")
	assert_eq(JSON.parse_string(request["body"]), {"proof": "0f", "displayName": "Grave Digger!"})


func test_an_unlinked_steam_user_is_not_signed_in():
	steam.start()
	service.token = ""
	backend.push_json(200, {"linked": false, "platform": "steam"})
	fake.get_ticket_for_web_api.emit.call_deferred(7, 1, 1, PackedByteArray([0x0F]))
	var got: Dictionary = await SteamAccount.sign_in(service, steam)
	assert_true(got["success"])
	assert_false(got["linked"])
	assert_eq(service.token, "")


func _ticket() -> void:
	fake.get_ticket_for_web_api.emit.call_deferred(7, 1, 1, PackedByteArray([0x0F]))


func _widget() -> SteamSignIn:
	steam.start()
	service.token = ""
	var widget := SteamSignIn.new(service, steam)
	add_child_autofree(widget)
	watch_signals(widget)
	return widget


func test_an_unlinked_user_is_offered_a_new_account_or_a_link():
	var widget := _widget()
	backend.push_json(200, {"linked": false, "platform": "steam"})
	_ticket()
	await widget.continue_with_steam()
	assert_true(widget.link_pending)
	assert_true(widget._choices.visible)
	assert_eq(widget.name_field.text, "GraveDigger", "the persona name, cut to fit")
	assert_signal_not_emitted(widget, "signed_in")


func test_a_bad_name_is_refused_before_asking():
	var widget := _widget()
	widget.name_field.text = "no spaces"
	await widget.create_account()
	assert_eq(backend.requests.size(), 0)
	assert_signal_emitted_with_parameters(widget, "status_changed",
		["Pick a name of 3 to 16 letters, digits or underscores.", true])


func test_creating_an_account_signs_it_in():
	var widget := _widget()
	widget.name_field.text = "Grave_1"
	backend.push_json(200, {"linked": true, "created": true, "accountGuid": "guid-9", "token": "steam-tok",
		"accountName": "Grave_1", "platformOnly": true})
	_ticket()
	await widget.create_account()
	assert_eq(backend.requests[0]["url"], "http://data.test/admin/account/platform/steam/register")
	assert_eq(JSON.parse_string(backend.requests[0]["body"])["accountName"], "Grave_1")
	assert_signal_emitted(widget, "signed_in")
	assert_eq(service.token, "steam-tok")


func test_an_email_sign_in_links_a_pending_steam_user():
	var widget := _widget()
	assert_eq(await widget.link_signed_in_account(), "", "nothing pending, nothing asked")
	widget.link_pending = true
	service.token = "email-tok"
	backend.push_json(200, {"platform": "steam", "externalId": "7656"})
	_ticket()
	var said: String = await widget.link_signed_in_account()
	assert_string_contains(said, "Linked to your Steam account")
	assert_eq(backend.requests[0]["url"], "http://data.test/admin/account/platform/steam/link")
	assert_true(backend.requests[0]["headers"].has("Authorization: email-tok"))
	assert_false(widget.link_pending)


func test_the_login_screen_lists_a_steam_accounts_characters_under_its_name():
	steam.start()
	service.token = ""
	var screen := LoginScreen.new(service, GameData.new())
	add_child_autofree(screen)
	screen.enable_steam(steam)
	assert_eq(screen._steam_sign_in.get_index(), screen._form.get_index() - 1, "above the email form")
	backend.push_json(200, {"linked": true, "accountGuid": "guid-9", "token": "steam-tok",
		"email": "steam_7656@players.grave-bound.com", "accountName": "GraveDigger", "platformOnly": true})
	backend.push_json(200, {"currentVersion": 1, "acceptedVersion": 1, "needsAcceptance": false})
	backend.push_json(200, {"characters": []})
	_ticket()
	await screen.sign_in_with_steam()
	await wait_process_frames(2)
	assert_false(screen._form.visible)
	assert_false(screen._steam_sign_in.visible)
	assert_eq(screen._account._name.text, "Signed in as GraveDigger")
	assert_eq(screen._signed_in_email(), "steam_7656@players.grave-bound.com")
