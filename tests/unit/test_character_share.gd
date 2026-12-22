extends GutTest

## The character screen's "..." menu: Copy build link makes the picked
## character a new link and copies it; Open build page asks for its current one.

var screen: LoginScreen
var service: DataService
var backend: FakeHttpBackend
var data: GameData

const LIVING := [
	{"characterUuid": "c1", "characterClass": 0, "stats": {"hp": 200, "spd": 15}},
	{"characterUuid": "c2", "characterClass": 2, "stats": {"hp": 300, "spd": 20}},
]


func before_each():
	backend = FakeHttpBackend.new()
	service = DataService.new()
	service.backend = backend
	service.base_url = "http://data.test"
	add_child_autofree(service)
	data = GameData.new()
	await data.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	screen = LoginScreen.new()
	screen.data_service = service
	screen.game_data = data
	add_child_autofree(screen)


func _sign_in(characters: Array) -> CharacterStage:
	backend.push_json(200, {"accountGuid": "g", "token": "t"})
	backend.push_json(200, {"currentVersion": 1, "acceptedVersion": 1, "needsAcceptance": false})
	backend.push_json(200, {"characters": characters})
	screen.prefill("me@example.com", "pw")
	await screen._on_login_pressed()
	return screen._stage


func test_the_menu_is_offered_for_a_living_pick_only():
	var stage := await _sign_in(LIVING + [
		{"characterUuid": "c3", "characterClass": 0, "stats": {}, "deleted": "2026-01-01T00:00:00Z"}])
	assert_true(stage.menu.visible)
	assert_eq(stage.menu.get_popup().get_item_text(0), "Copy build link")
	assert_eq(stage.menu.get_popup().get_item_text(1), "Open build page")
	stage.picker.tabs.current_tab = CharacterPicker.GRAVEYARD
	assert_false(stage.menu.visible, "the dead have no build to share")


func test_share_asks_for_the_picked_characters_link():
	var stage := await _sign_in(LIVING)
	stage.picker.list.select(1)
	var before := backend.requests.size()
	backend.push_json(200, {"code": "abc", "url": "https://grave-bound.com/build/abc"})
	await stage.share_build()
	var sent: Array = backend.requests.slice(before)
	assert_eq(sent.size(), 1)
	assert_eq(sent[0]["method"], HTTPClient.METHOD_POST)
	assert_string_ends_with(sent[0]["url"], "/data/account/g/character/%s/share" % stage.picker.selected()["characterUuid"])
	assert_eq(screen._status.text, "Build link copied: https://grave-bound.com/build/abc")


func test_open_asks_for_the_current_link():
	var stage := await _sign_in(LIVING)
	var before := backend.requests.size()
	backend.push_json(200, {"code": "abc", "url": "https://grave-bound.com/build/abc"})
	await stage._build_link(false)
	var sent: Array = backend.requests.slice(before)
	assert_eq(sent.size(), 1)
	assert_eq(sent[0]["method"], HTTPClient.METHOD_GET, "a GET leaves the character's link as it is")
	assert_string_ends_with(sent[0]["url"], "/share")


func test_a_refused_share_says_why():
	var stage := await _sign_in(LIVING)
	backend.push_json(404, {"message": "No such character", "reason": "No such character"})
	await stage.share_build()
	assert_string_contains(screen._status.text, "Could not share the build")
