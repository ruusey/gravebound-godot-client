extends Node

## Every effect as the 2.5D view draws it, for checking what stands up and
## what lies flat. Each effect is cast beside a player on a small floor and
## caught through the real WorldView3D at three points in its life; the
## crops are written as contact sheets, a row an effect, and the order of the
## rows is printed (and written beside the sheets as index.txt).
##
##   godot --path . --resolution 1280x960 res://tests/visual/fx_gallery_3d.tscn -- \
##     <out_dir> [pitch=40] [yaw=0] [first-last | id,id,... | bullets]
##
## `bullets` instead lays a Trapper's bear trap (its trigger ring under it) and
## a tar shot in flight on the floor, and writes the one picture, bullets.png.
##
## Needs a window, like the other captures: headless has no device to draw with.

const PROGRESS := [0.15, 0.45, 0.8]
const ROWS_PER_SHEET := 6
const CROP := Vector2i(560, 380)
## The camera's orthographic height in world px: the game's is 720, closer here so the
## effects read.
const ZOOM_SIZE := 360.0
## The crop sits a little above the screen's middle: effects rise over the floor.
const CROP_LIFT := 40
const RADIUS := 48.0
const DURATION := 1000
## A thrown or aimed effect goes this far, across the screen so a lob's height
## shows against the floor.
const THROW := Vector2(150.0, 0.0)
const SETTLE := 3
const Gallery := preload("res://tests/visual/fx_gallery.gd")

var _content: GameData
var _state: RealmState
var _view: WorldView3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "reports/fx3d"
	var pitch: float = args[1].to_float() if args.size() > 1 else 40.0
	var yaw: float = args[2].to_float() if args.size() > 2 else 0.0
	var types: Array = EffectType.NAMES.keys()
	types.sort()
	var bullets := args.size() > 3 and args[3] == "bullets"
	if args.size() > 3 and not bullets and "," in args[3]:
		var listed := Array(args[3].split(",")).map(func(id: String) -> int: return id.to_int())
		types = types.filter(func(kind: int) -> bool: return kind in listed)
	elif args.size() > 3 and not bullets:
		var ids := args[3].split("-")
		types = types.filter(func(kind: int) -> bool:
			return kind >= ids[0].to_int() and kind <= ids[ids.size() - 1].to_int())
	var config := ClientConfig.new()
	if OS.has_environment("GRAVEBOUND_DATA_ROOT"):
		config.data_root = OS.get_environment("GRAVEBOUND_DATA_ROOT")
	_content = GameData.new()
	if not await _content.load_from(FileContentSource.new(config.resolved_data_root())):
		push_error("content load failed")
		get_tree().quit(1)
		return
	_state = RealmState.new(_content, func() -> int: return 0)
	VisualScenarios._terrain(_state)
	_state.local.id = 1
	_state.local.position = Vector2(-16, -16)
	_state.apply_packet("LoadPacket", {"players": [VisualScenarios._player(1, "Ruu", Vector2(-16, -16), 0)]})
	_view = WorldView3D.new()
	_view.setup(_state, _content)
	add_child(_view)
	_view._pitch = pitch
	_view._yaw = deg_to_rad(yaw)
	_view._camera.size = ZOOM_SIZE
	for i in SETTLE * 4:
		await RenderingServer.frame_post_draw

	DirAccess.make_dir_recursive_absolute(out_dir)
	if bullets:
		await _shoot_bullets(out_dir)
		get_tree().quit(0)
		return
	var index := []
	var sheet := 0
	for first in range(0, types.size(), ROWS_PER_SHEET):
		var shown := types.slice(first, first + ROWS_PER_SHEET)
		var image := Image.create(CROP.x * PROGRESS.size(), CROP.y * shown.size(), false, Image.FORMAT_RGBA8)
		for row in shown.size():
			var kind: int = shown[row]
			for column in PROGRESS.size():
				var crop := await _shoot(kind, PROGRESS[column])
				image.blit_rect(crop, Rect2i(Vector2i.ZERO, CROP), Vector2i(CROP.x * column, CROP.y * row))
		sheet += 1
		var path := "%s/fx3d_%02d.png" % [out_dir, sheet]
		image.save_png(path)
		var names := shown.map(func(kind: int) -> String: return "%d %s" % [kind, EffectType.NAMES[kind]])
		index.append("%s: %s" % [path.get_file(), ", ".join(names)])
		print("captured ", path, "  ", ", ".join(names))
	var file := FileAccess.open("%s/index.txt" % out_dir, FileAccess.WRITE)
	file.store_string("\n".join(index) + "\n")
	file.close()
	get_tree().quit(0)


## One effect of `kind` caught at `progress`, cropped round the player.
func _shoot(kind: int, progress: float) -> Image:
	_state.abilities.effects.clear()
	var line: bool = Gallery.LINE_RADIUS.has(kind)
	var radius: float = Gallery.LINE_RADIUS[kind] if line else RADIUS
	var target := THROW if line else Vector2.ZERO
	_state.apply_packet("CreateEffectPacket", {"effectType": kind, "posX": 0.0, "posY": 0.0,
		"radius": radius, "duration": DURATION, "targetPosX": target.x, "targetPosY": target.y,
		"tier": 0, "ownerId": 1})
	for fx in _state.abilities.effects:
		fx["started"] = -int(progress * DURATION)
	for i in SETTLE:
		await RenderingServer.frame_post_draw
	var frame := get_viewport().get_texture().get_image()
	var size := frame.get_size()
	# A thrown effect's crop is centred half way along its path.
	var shift := int(THROW.x * 0.5 * size.y / ZOOM_SIZE) if line else 0
	var corner := Vector2i(size.x / 2 - CROP.x / 2 + shift, size.y / 2 - CROP.y / 2 - CROP_LIFT)
	var crop := frame.get_region(Rect2i(corner, CROP))
	crop.convert(Image.FORMAT_RGBA8)
	return crop


## The Trapper's bear trap lying beside the player, and a tar shot passing.
func _shoot_bullets(out_dir: String) -> void:
	var shots := [[1665, Vector2(48, -16), 32, 0.6, 0.0], [1019, Vector2(-30, 50), 26, 0.0, 6.0]]
	var id := 500
	for shot in shots:
		var bullet := Projectile.from_wire({"id": id, "projectileId": shot[0], "size": shot[2],
			"pos": {"x": shot[1].x, "y": shot[1].y}, "angle": shot[3], "magnitude": shot[4], "range": 480.0,
			"flags": [10], "invert": false, "timeStep": 0, "amplitude": 0, "frequency": 0,
			"orbitCenterX": 0.0, "orbitCenterY": 0.0, "orbitRadius": 0.0, "orbitPhase": 0.0,
			"damage": 1, "lifetimeTicks": 384, "srcEntityId": 1}, -2000)
		_state.projectiles.bullets[id] = bullet
		id += 1
	for i in SETTLE * 2:
		await RenderingServer.frame_post_draw
	var frame := get_viewport().get_texture().get_image()
	var size := frame.get_size()
	var crop := frame.get_region(Rect2i(Vector2i(size.x / 2 - CROP.x / 2, size.y / 2 - CROP.y / 2), CROP))
	crop.save_png("%s/bullets.png" % out_dir)
	print("captured ", out_dir, "/bullets.png")
