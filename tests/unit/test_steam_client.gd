extends GutTest

## The Steam build's wrapper around GodotSteam, against a scripted stand-in.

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


func test_a_failed_start_says_why_and_stays_off():
	fake.init_status = 2
	assert_false(steam.start())
	assert_false(steam.available())
	assert_eq(steam.failure, "Steam is not running.")
	assert_eq(steam.persona_name(), "")


func test_steam_language_maps_to_an_iso_code():
	assert_eq(steam.language(), "en", "English before Steam starts")
	steam.start()
	assert_eq(steam.language(), "de")


func test_a_web_api_ticket_comes_back_as_hex():
	steam.start()
	fake.get_ticket_for_web_api.emit.call_deferred(99, 1, 2, PackedByteArray([1, 2]))
	fake.get_ticket_for_web_api.emit.call_deferred(7, 1, 3, PackedByteArray([0xAB, 0x01, 0xFF]))
	assert_eq(await steam.web_api_ticket(), "ab01ff", "another ticket's answer is ignored")


func test_a_refused_ticket_is_empty():
	steam.start()
	fake.get_ticket_for_web_api.emit.call_deferred(7, 2, 0, PackedByteArray())
	assert_eq(await steam.web_api_ticket(), "")


func test_links_open_in_the_overlay_and_presence_is_set():
	assert_false(steam.open_overlay_url("https://grave-bound.com/wiki/"), "not before Steam starts")
	steam.start()
	assert_true(steam.open_overlay_url("https://grave-bound.com/wiki/"))
	assert_eq(fake.overlay_pages, ["https://grave-bound.com/wiki/"])
	steam.set_presence("In the realm")
	assert_eq(fake.presence, {"status": "In the realm", "steam_display": "#Status"})
	steam.set_presence("")
	assert_eq(fake.presence, {})
