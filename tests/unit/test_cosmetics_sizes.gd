extends GutTest

## Cosmetics made in the editor's Cosmetics tab, end to end on the client: a class skin
## uploaded at 8, 16 or 32 px cells, a badge painted at 8 or 16 px, and a guild's painted
## badge. Each has to slice from the right spot, draw at the same on-screen size, and
## turn up for a client that started before it was published.

const FIXTURE := "res://tests/fixtures/datadir"
const BODY := 32.0

## The fixture data dir, with some files replaced or added (a later publish).
class OverrideSource extends ContentSource:
	var base: ContentSource
	var files := {}

	func _init(inner: ContentSource) -> void:
		base = inner

	func read(name: String) -> Array:
		if files.has(name):
			return [OK, files[name]]
		return await base.read(name)


var source: OverrideSource
var data: GameData


func before_each():
	source = OverrideSource.new(FileContentSource.new(ProjectSettings.globalize_path(FIXTURE)))
	data = GameData.new()
	await data.load_from(source)


## A sheet of `cols` x `rows` cells of `cell` px, each with one opaque pixel at its centre
## whose red channel is the cell's index (row * cols + col + 1), so a slice can be traced back.
static func sheet(cell: int, cols: int, rows: int) -> PackedByteArray:
	var image := Image.create_empty(cell * cols, cell * rows, false, Image.FORMAT_RGBA8)
	for row in rows:
		for col in cols:
			image.set_pixel(col * cell + cell / 2, row * cell + cell / 2, Color8(row * cols + col + 1, 0, 0, 255))
	return image.save_png_to_buffer()


## Which cell of `sheet` a slice came from (0 for a slice with no marked pixel).
static func cell_mark(texture: AtlasTexture) -> int:
	var image := texture.atlas.get_image()
	var region := texture.region
	for y in range(int(region.position.y), int(region.end.y)):
		for x in range(int(region.position.x), int(region.end.x)):
			var pixel := image.get_pixel(x, y)
			if pixel.a > 0.0:
				return pixel.r8
	return 0


## The editor's standard skin layout (editor.js standardSkinAnimations) at `cell` px.
static func standard_layout(cell: int) -> Dictionary:
	var clip := func(row: int, cols: Array, strike_width := 0) -> Dictionary:
		var frames: Array = []
		for col in cols:
			var frame := {"row": row, "col": col}
			if strike_width > 0 and col == cols[-1]:
				frame["spriteWidth"] = strike_width
			frames.append(frame)
		return {"frames": frames}
	return {
		"idle_side": clip.call(0, [0]), "walk_side": clip.call(0, [1, 2]), "attack_side": clip.call(0, [3, 4], cell * 2),
		"idle_front": clip.call(1, [0]), "walk_front": clip.call(1, [1, 2]), "attack_down": clip.call(1, [3, 4]),
		"idle_back": clip.call(2, [0]), "walk_back": clip.call(2, [1, 2]), "attack_up": clip.call(2, [3, 4]),
	}


## Publishes skins and badges the way the editor's Save does: animations.json and badges.json
## rewritten, the sheets uploaded.
func publish(skins: Array, badges: Array, sheets: Dictionary) -> void:
	var animations: Array = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE + "/data/animations.json"))
	source.files["animations.json"] = JSON.stringify(animations + skins).to_utf8_buffer()
	source.files["badges.json"] = JSON.stringify(badges).to_utf8_buffer()
	for key in sheets:
		source.files[key] = sheets[key]


func skin(id: int, cell: int, key: String) -> Dictionary:
	return {"objectType": "skin", "objectId": id, "classId": 0, "objectName": "Skin %d" % id,
		"spriteKey": key, "spriteSize": cell, "spriteHeight": 0, "fameCost": 100, "animations": standard_layout(cell)}


# --- skins -------------------------------------------------------------------

func test_8_16_and_32_px_skins_slice_from_their_layout_spots():
	publish([skin(7, 8, "skin-eight.png"), skin(8, 16, "skin-sixteen.png"), skin(9, 32, "skin-thirty-two.png")], [],
		{"skin-eight.png": sheet(8, 6, 3), "skin-sixteen.png": sheet(16, 6, 3), "skin-thirty-two.png": sheet(32, 6, 3)})
	await data._top_up_cosmetics()
	for case in [[7, 8], [8, 16], [9, 32]]:
		var id: int = case[0]
		var cell: int = case[1]
		var expect := {  # [action, facing, frame] -> [row, col]
			["idle", "side", 0]: [0, 0], ["walk", "side", 1]: [0, 2], ["attack", "side", 0]: [0, 3],
			["idle", "front", 0]: [1, 0], ["walk", "front", 0]: [1, 1], ["attack", "down", 1]: [1, 4],
			["idle", "back", 0]: [2, 0], ["walk", "back", 1]: [2, 2], ["attack", "up", 0]: [2, 3],
		}
		for pose in expect:
			var texture: AtlasTexture = data.classes_art.frame(0, pose[0], pose[1], pose[2], 0, id)
			var spot: Array = expect[pose]
			assert_not_null(texture, "%d px %s" % [cell, pose])
			assert_eq(texture.region, Rect2(spot[1] * cell, spot[0] * cell, cell, cell), "%d px %s" % [cell, pose])
			assert_eq(cell_mark(texture), spot[0] * 6 + spot[1] + 1, "%d px %s holds that cell's art" % [cell, pose])
		var strike: AtlasTexture = data.classes_art.frame(0, "attack", "side", 1, 0, id)
		assert_eq(strike.region, Rect2(4 * cell, 0, cell * 2, cell), "%d px side strike is two cells wide" % cell)
		assert_eq(data.classes_art.cell_size(0, id), cell)


func test_every_skin_size_draws_the_same_size_on_screen():
	publish([skin(7, 8, "skin-eight.png"), skin(8, 16, "skin-sixteen.png"), skin(9, 32, "skin-thirty-two.png")], [],
		{"skin-eight.png": sheet(8, 6, 3), "skin-sixteen.png": sheet(16, 6, 3), "skin-thirty-two.png": sheet(32, 6, 3)})
	await data._top_up_cosmetics()
	for id in [7, 8, 9]:
		var idle := data.classes_art.frame(0, "idle", "front", 0, 0, id)
		var strike := data.classes_art.frame(0, "attack", "side", 1, 0, id)
		assert_eq(EntityQueue.frame_size(idle, data.classes_art.cell_size(0, id), BODY), Vector2(BODY, BODY))
		assert_eq(EntityQueue.frame_size(strike, data.classes_art.cell_size(0, id), BODY), Vector2(BODY * 2, BODY))


func test_a_skin_can_draw_its_wearer_bigger_than_the_usual_size():
	var big := skin(9, 32, "skin-thirty-two.png")
	big["renderSize"] = 40
	publish([skin(8, 16, "skin-sixteen.png"), big], [],
		{"skin-sixteen.png": sheet(16, 6, 3), "skin-thirty-two.png": sheet(32, 6, 3)})
	await data._top_up_cosmetics()
	assert_eq(data.classes_art.render_size(0, 9), 40.0, "the skin's own size")
	assert_eq(data.classes_art.render_size(0, 8), float(GameConstants.PLAYER_RENDER_SIZE), "no renderSize: the usual")
	assert_eq(data.classes_art.render_size(0, 0), float(GameConstants.PLAYER_RENDER_SIZE), "the class's own art")
	assert_eq(data.classes_art.render_size(3, 9), float(GameConstants.PLAYER_RENDER_SIZE), "another class can't wear it")


func test_a_skin_published_after_start_is_fetched_when_someone_wears_it():
	assert_null(data.library.skins.get(7), "not known at start")
	publish([skin(7, 8, "skin-eight.png")], [], {"skin-eight.png": sheet(8, 6, 3)})
	var before := data.classes_art.frame(0, "idle", "front", 0, 0, 7)
	data.note_skin(7)
	await wait_until(func() -> bool: return data.library.skins.has(7) and not data._topping_up, 2.0)
	var after: AtlasTexture = data.classes_art.frame(0, "idle", "front", 0, 0, 7)
	assert_ne(after, before, "the cached class frame is not reused")
	assert_eq(after.region, Rect2(0, 8, 8, 8))
	assert_eq(cell_mark(after), 7, "front idle cell")


func test_a_top_up_runs_once_per_unknown_cosmetic():
	data.note_skin(99)
	await wait_until(func() -> bool: return not data._topping_up, 2.0)
	data._topped_up_at = -GameData.TOP_UP_GAP_MS
	data.note_skin(99)
	assert_false(data._topping_up, "skin 99 was already looked for")
	data.note_skin(98)
	assert_true(data._top_up_tried.has("skin:98"), "a different unknown skin is looked for")
	await wait_until(func() -> bool: return not data._topping_up, 2.0)


func test_a_reuploaded_sheet_replaces_its_slices():
	data.sprites.replace("x.png", ImageTexture.create_from_image(Image.load_from_file(FIXTURE + "/entity/atlas.png")))
	var first := data.sprites.atlas("x.png", 0, 0, 8)
	var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	data.sprites.replace("x.png", ImageTexture.create_from_image(image))
	var second := data.sprites.atlas("x.png", 0, 0, 8)
	assert_ne(second, first)
	assert_eq(second.atlas.get_size(), Vector2(16, 16))


# --- badges ------------------------------------------------------------------

func test_8_and_16_px_badges_slice_from_a_mixed_sheet():
	# The editor's packing: a 16 px badge at (0,0), 8 px badges at (16,0) and (24,8).
	var image := Image.create_empty(32, 16, false, Image.FORMAT_RGBA8)
	image.set_pixel(8, 8, Color8(1, 0, 0))
	image.set_pixel(19, 3, Color8(2, 0, 0))
	image.set_pixel(29, 12, Color8(3, 0, 0))
	publish([], [
		{"badgeId": 90, "name": "Big", "spriteKey": "badges-mixed.png", "row": 0, "col": 0, "spriteSize": 16},
		{"badgeId": 91, "name": "Small", "spriteKey": "badges-mixed.png", "row": 0, "col": 2, "spriteSize": 8},
		{"badgeId": 92, "name": "Small 2", "spriteKey": "badges-mixed.png", "row": 1, "col": 3, "spriteSize": 8},
	], {"badges-mixed.png": image.save_png_to_buffer()})
	assert_false(data.library.badges.has(91), "unknown at start")
	data.worn_badge_texture({"badge_id": 91})
	await wait_until(func() -> bool: return data.library.badges.has(91) and not data._topping_up, 2.0)
	for case in [[90, Rect2(0, 0, 16, 16), 1], [91, Rect2(16, 0, 8, 8), 2], [92, Rect2(24, 8, 8, 8), 3]]:
		var texture: AtlasTexture = data.worn_badge_texture({"badge_id": case[0]})
		assert_not_null(texture, "badge %d" % case[0])
		assert_eq(texture.region, case[1], "badge %d" % case[0])
		assert_eq(cell_mark(texture), case[2], "badge %d holds its own art" % case[0])


func test_the_nameplate_draws_any_badge_at_one_size():
	var tag := EntityTag.new()
	add_child_autofree(tag)
	for size in [8, 16]:
		var texture := ImageTexture.create_from_image(Image.create_empty(size, size, false, Image.FORMAT_RGBA8))
		tag.show_player(Vector2.ZERO, 32.0, "Name", Color.WHITE, 10, 10, 10, 10, [], [], {}, 0, "", texture)
		assert_eq(tag._badge.size, Vector2(EntityTag.BADGE_SIZE, EntityTag.BADGE_SIZE), "%d px badge" % size)
		assert_true(tag._badge.visible)


# --- guild badges --------------------------------------------------------------

func test_a_guild_badge_loads_at_either_size():
	var served := {}
	data.guild_badges.fetch = func(path: String) -> Array:
		return [served.has(path), served.get(path, PackedByteArray())]
	for size in [8, 16]:
		var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
		image.set_pixel(0, 0, Color.RED)
		served[GuildBadges.path_for("g%d:5" % size)] = image.save_png_to_buffer()
		var player := {"badge_id": GuildBadges.GUILD_BADGE_ID, "guild_badge": "g%d:5" % size}
		var first := data.worn_badge_texture(player)
		await wait_until(func() -> bool: return data.worn_badge_texture(player) != null, 1.0)
		var texture := data.worn_badge_texture(player)
		assert_true(first == null or first == texture)
		assert_eq(texture.get_size(), Vector2(size, size), "%d px guild badge" % size)


func test_a_repainted_guild_badge_is_a_new_key():
	assert_eq(GuildBadges.path_for("abc:5"), "/game/guild/badge/abc.png?v=5")
	assert_ne(GuildBadges.path_for("abc:6"), GuildBadges.path_for("abc:5"))
	assert_null(data.guild_badges.texture(""), "no guild badge")


func test_a_missing_guild_badge_draws_nothing():
	data.guild_badges.fetch = func(_path: String) -> Array: return [false, PackedByteArray()]
	var player := {"badge_id": -1, "guild_badge": "gone:1"}
	data.worn_badge_texture(player)
	await wait_frames(2)
	assert_null(data.worn_badge_texture(player))


func test_the_guild_badge_rides_the_wire_for_everyone():
	var state := RealmState.new(data, func() -> int: return 0)
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(2, "Mingau", Vector2.ZERO)]})
	# The update reaches every player in view, so everyone learns the key.
	state.apply_packet("UpdatePacket", {"playerId": 2, "badgeId": -1, "guildBadge": "g1:42", "guildName": "Crows"})
	assert_eq(int(state.entities.players[2]["badge_id"]), -1)
	assert_eq(String(state.entities.players[2]["guild_badge"]), "g1:42")


func test_the_badge_painter_opens_its_own_page():
	assert_eq(GuildActions.editor_url("https://x", "t1", "badge"), "https://x/game-data/editor/guild-badge.html?token=t1")
	assert_eq(GuildActions.editor_url("https://x", "t1", "hall"), "https://x/game-data/editor/index.html?guildHall=t1")
	var guild := GuildState.new()
	guild.apply_editor({"token": "t2", "page": "badge"})
	assert_eq(guild.editor_page, "badge")
	guild.apply_editor({"token": "t3"})
	assert_eq(guild.editor_page, "hall", "an older server sends no page")
