extends Node

## How the 2.5D view's props look as the camera orbits: fixed-facing furniture
## (tiles.json `fixedFacing`, drawn by SolidSprites), a vault chest, and a tree and a
## barrel that still turn to face the camera, captured at four orbit angles into one
## 2x2 sheet of the middle of each frame, at full size. Use it to check a prop after
## flagging it fixed-facing.
##
## Windowed (the headless driver has no rendering device); real content:
##   GRAVEBOUND_DATA_ROOT=<gravebound-data>/src/main/resources \
##   godot --path . --resolution 1280x960 res://tests/tools/prop_orbit_sheet.tscn -- <out.png>

const MainScript := preload("res://scripts/app/main.gd")
const MAP_SIZE := 48
const FLOOR := 319
const CENTRE := Vector2i(24, 26)
## Row by row from the north: the potion shelves and a banner wall as walls, then the
## furniture, then the round things that still billboard.
const WALLS := {Vector2i(19, 20): 326, Vector2i(20, 20): 327, Vector2i(21, 20): 325,
	Vector2i(24, 20): 455, Vector2i(27, 20): 68}
const PROPS := {Vector2i(18, 23): 329, Vector2i(20, 23): 330, Vector2i(22, 23): 667,
	Vector2i(24, 23): 417, Vector2i(26, 23): 207, Vector2i(28, 23): 461, Vector2i(30, 23): 478,
	Vector2i(19, 29): 110, Vector2i(21, 29): 211}
const CHESTS := [Vector2i(26, 29), Vector2i(28, 29)]
const ORBITS := [0.0, 45.0, 90.0, 180.0]
const FRAMES_SETTLE := 120
const WATCHDOG_S := 120.0

var transport := FakeTransport.new()
var main: Node
var _hide_hud := false


func _init() -> void:
	process_priority = 1000


func _process(_delta: float) -> void:
	if not _hide_hud:
		return
	for layer in main.screens.get_children():
		if layer is CanvasLayer:
			layer.visible = false


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_S).timeout.connect(func() -> void:
		push_error("prop_orbit_sheet: timed out")
		get_tree().quit(2))
	var args := OS.get_cmdline_user_args()
	var output: String = args[0] if args.size() > 0 else "reports/prop_orbit_sheet.png"
	var config := ClientConfig.new()
	config.data_root = OS.get_environment("GRAVEBOUND_DATA_ROOT")
	config.autoconnect = false
	main = MainScript.new()
	main.config = config
	add_child(main)
	while not main.game_data.ready:
		await get_tree().process_frame
	var at := _px(CENTRE)
	main.client.connection.transport = transport
	main.session.begin("a@b.c", "pw", "char-1")
	transport.become_connected()
	main.client._process(0.0)
	transport.deliver(WireHelper.login_response(1, 2, at))
	main.client._process(0.0)
	var state: RealmState = main.state
	state.settings.set_on("lighting", true)
	_hide_hud = true
	state.apply_packet("LoadMapPacket", _stage())
	_populate(state, at)
	state.settings.set_on("view_25d", true)
	var shots: Array = []
	for orbit in ORBITS:
		main._view_3d._yaw = deg_to_rad(orbit)
		for i in FRAMES_SETTLE:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		shots.append(get_viewport().get_texture().get_image())
	_sheet(shots, output)
	get_tree().quit()


func _sheet(shots: Array, output: String) -> void:
	var first: Image = shots[0]
	var half: Vector2i = first.get_size() / 2
	var sheet := Image.create(half.x * 2, half.y * 2, false, Image.FORMAT_RGBA8)
	for i in shots.size():
		var shot: Image = shots[i]
		shot.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(shot, Rect2i(half / 2, half), Vector2i(half.x * (i % 2), half.y * (i / 2)))
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	sheet.save_png(output)
	print("captured ", output)


static func _px(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * GameConstants.TILE_SIZE


static func _stage() -> Dictionary:
	var tiles: Array = []
	for x in MAP_SIZE:
		for y in MAP_SIZE:
			tiles.append({"tileId": FLOOR, "layer": 0, "xIndex": y, "yIndex": x})
	for placed in [WALLS, PROPS]:
		for cell in placed:
			tiles.append({"tileId": placed[cell], "layer": 1, "xIndex": cell.y, "yIndex": cell.x})
	return {"realmId": 1, "mapId": 9000, "mapWidth": MAP_SIZE, "mapHeight": MAP_SIZE,
		"tiles": tiles, "dungeonId": -1}


static func _populate(state: RealmState, at: Vector2) -> void:
	state.local.id = 1
	state.local.position = at
	var chests: Array = []
	for k in CHESTS.size():
		var corner := Vector2(CHESTS[k]) * GameConstants.TILE_SIZE
		chests.append({"lootContainerId": 50 + k, "tier": -1, "isChest": true, "items": [{}],
			"pos": {"x": corner.x, "y": corner.y}})
	state.apply_packet("LoadPacket", {"players": [VisualScenarios._player(1, "Ruu", at, 0)],
		"containers": chests})
