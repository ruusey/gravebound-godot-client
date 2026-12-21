extends GutTest

## The Wardrobe: the server's snapshot, the panel it opens, and the commands
## its buttons send. Nothing here decides ownership -- the server does.

class FakeClient:
	extends GraveBoundClient
	var sent: Array = []

	func is_in_game() -> bool:
		return true

	func send_server_command(line: String) -> void:
		sent.append(line)


var data: GameData
var state: RealmState
var client: FakeClient
var panel: WardrobePanel

const SNAPSHOT := {"fame": 7000, "worn": 1, "skin": 0, "classId": 0,
	"badges": [{"id": 1, "owned": true}, {"id": 20, "owned": false, "cost": 50}],
	"skins": [{"id": 1, "classId": 0, "owned": false, "cost": 6700}]}


func before_each():
	data = GameData.new()
	await data.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	state = RealmState.new(data, func() -> int: return 0)
	state.local.id = 1
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(1, "Ruu", Vector2.ZERO)]})
	client = FakeClient.new()
	panel = WardrobePanel.new()
	panel.setup(state, data, client)
	add_child_autofree(panel)


func _send(snapshot: Dictionary, open: bool) -> void:
	state.apply_packet("WardrobeStatePacket", {"playerId": 1, "open": open, "json": JSON.stringify(snapshot)})


func test_the_snapshot_is_read_whole():
	_send(SNAPSHOT, false)
	assert_eq(state.progress.badges.size(), 2)
	assert_eq(state.progress.skins.size(), 1)
	assert_eq(state.progress.worn_badge, 1)
	assert_eq(state.progress.wardrobe_fame, 7000)
	assert_eq(state.progress.wardrobe_requests, 0, "a refresh doesn't ask to open")


func test_someone_elses_snapshot_is_ignored():
	state.apply_packet("WardrobeStatePacket", {"playerId": 9, "open": true, "json": JSON.stringify(SNAPSHOT)})
	assert_eq(state.progress.badges.size(), 0)


func test_the_open_flag_opens_the_panel_and_walking_off_closes_it():
	_send(SNAPSHOT, true)
	panel._process(0.0)
	assert_true(panel.visible)
	state.tile_popups.anchor_tile(0, 0)
	state.local.position = Vector2(4.0 * GameConstants.TILE_SIZE, 0.0)
	state.tile_popups.watch(state.local.centre())
	panel._process(0.0)
	assert_false(panel.visible)


func test_wearing_and_buying_are_server_commands():
	_send(SNAPSHOT, true)
	panel._process(0.0)
	panel._command("badge 0")
	panel._command("buyskin 1")
	assert_eq(client.sent, ["/wardrobe badge 0", "/wardrobe buyskin 1"])


func test_the_skins_tab_lists_class_art_first_then_the_class_skins():
	_send(SNAPSHOT, true)
	var rows := panel._skin_rows()
	assert_eq(int(rows[0]["id"]), 0, "the class's own art")
	assert_eq(int(rows[1]["id"]), 1)


func test_the_badge_effect_has_its_own_drawer_and_follows_its_owner():
	assert_eq(Fx.for_type(EffectType.BADGE_UNLOCK), Callable(FxBadgeUnlock.draw))
	assert_true(EffectRenderer.FOLLOWS_OWNER.has(EffectType.BADGE_UNLOCK))


func test_a_guild_member_sees_their_guild_badge_first():
	var snapshot := SNAPSHOT.duplicate(true)
	snapshot["guild"] = {"name": "Crows", "key": ""}
	_send(snapshot, true)
	var rows := panel._badge_rows()
	assert_eq(int(rows[0]["id"]), GuildBadges.GUILD_BADGE_ID)
	assert_false(bool(rows[0]["owned"]), "not painted yet: nothing to wear")
	assert_eq(panel._badge_status(rows[0])[0], "NOT PAINTED")
	snapshot["guild"] = {"name": "Crows", "key": "g1:5"}
	snapshot["worn"] = -1
	_send(snapshot, true)
	rows = panel._badge_rows()
	assert_true(bool(rows[0]["owned"]))
	assert_eq(panel._badge_status(rows[0])[0], "WORN")
	panel._process(0.0)
	assert_eq(rows.size(), 3, "then every badges.json badge")


func test_no_guild_no_guild_badge_row():
	_send(SNAPSHOT, true)
	assert_eq(int(panel._badge_rows()[0]["id"]), 1)


func test_skins_list_8px_first_and_16px_below():
	var library := ContentLibrary.new()
	library.skins = {
		1: {"objectName": "Big", "classId": 0, "spriteSize": 16},
		2: {"objectName": "Small B", "classId": 9, "spriteSize": 8},
		3: {"objectName": "Huge", "classId": 9, "spriteSize": 32},
		4: {"objectName": "Small A", "classId": 1, "spriteSize": 8},
	}
	var rows := library.sorted_skins([{"id": 1}, {"id": 3}, {"id": 2}, {"id": 4}])
	assert_eq(rows.map(func(row: Dictionary) -> int: return int(row["id"])), [4, 2, 1, 3])
