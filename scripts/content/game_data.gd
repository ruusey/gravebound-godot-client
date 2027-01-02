class_name GameData
extends RefCounted

## Resolves wire ids into sprites and gameplay definitions: a thin facade over
## ContentLibrary (the JSON) and SpriteCache (the atlases).

## The JSON is in and the sheets it names are about to be fetched.
signal tables_loaded
## The content now reads in `language` (use_language).
signal language_applied

const DEFAULT_TILE_SPRITE_SIZE := SpriteCache.DEFAULT_SPRITE_SIZE
const TILE_RENDER_SIZE := 32
const CRACK_CELL_HEIGHT := 16
## The shortest wait between two cosmetics top-ups (an unknown badge or skin seen).
const TOP_UP_GAP_MS := 30000
## A tile_look entry: what the ground passes ask of a tile id, by index.
const LOOK_TEXTURE := 0
const LOOK_SIZE := 1
const LOOK_HEIGHT := 2
const LOOK_FLAGS := 3
const LOOK_WALL := 1
const LOOK_COLLISION := 2
const LOOK_SLOWS := 4
const LOOK_LIQUID := 8
const LOOK_NO_BLEND := 16
const LOOK_ANIMATED := 32
const NO_LOOK: Array = []
## StatusEffectType.SLOWED.
const SLOWED_EFFECT := 21
## The data.liquid kinds a player stands in up to the shins, and is drawn sunk into.
const SUBMERGING_LIQUIDS := ["water", "lava", "slime"]
## What each interaction type floats over a tile with no label of its own. Anything
## absent falls back to `type.capitalize()`, which stays English.
const TILE_CAPTIONS := {"display_text": "Read", "forge": "Forge", "fame_store": "Fame Store",
	"potion_storage": "Potion Storage", "guild_potion_storage": "Guild Potion Storage",
	"exchange_market": "Exchange Market", "create_guild": "Create Guild", "guild_roster": "Guild Roster",
	"arena": "Arena"}

var library := ContentLibrary.new()
## The language the content's text is in, and what put it there.
var language := GameLanguage.ENGLISH
var translation := ContentTranslation.new()
var interface_text := UiTranslation.new()
var server_text := ServerText.new()
## ui-text.json's English by id, read with the first translation.
var _interface_texts := {}
var sprites := SpriteCache.new()
## Class artwork, which is involved enough to live on its own.
var classes_art := ClassSprites.new(library, sprites)
## Per-group projectile attributes: the art's rotation offset and its spin.
var projectiles_art := ProjectileArt.new(library)
## A portal's art and name, which only its portalId carries on the wire.
var portals := PortalCatalog.new(library, sprites)
## Which map a mapId names, for the transition guards.
var maps := MapCatalog.new(library)
## What each class casts, and what a cast costs.
var abilities := AbilityCatalog.new(library, sprites)
## What experience means: level, and fame past the last level.
var levels := ExperienceLevels.new()
## Guild badges, fetched per guild as players wearing them are seen.
var guild_badges := GuildBadges.new()
## Where the content came from, kept so cosmetics published later can be fetched.
var _source: ContentSource
var _topping_up := false
var _topped_up_at := -TOP_UP_GAP_MS
var _top_up_tried := {}   # "badge:7" / "skin:12" -> true once a top-up went looking for it
## The same for projectile groups the server added after this client started.
var _groups_topping_up := false
var _groups_topped_up_at := -TOP_UP_GAP_MS
var _groups_top_up_tried := {}   # group id -> true once a top-up went looking for it
var ready := false
## tile id -> {color, radius in tiles, flickers}; built once from data.light,
## shared by the 2D SceneLighting and the 3D view. See light_emitters().
var _light_emitters := {}
var _light_emitters_built := false
## tile id -> "water"/"lava", from data.liquid; the animated LiquidRenderer draws
## only these and branches on the value (water gets a shoreline, lava its bubbling
## edge). Built once, like _light_emitters.
var _liquid_tiles := {}
var _liquid_built := false
## tile id -> AtlasTexture, so the per-frame wall/tile passes skip rebuilding a
## string atlas key per cell. Populated once content is ready.
var _tex_by_id := {}
var _frames_by_id := {}
var _top_face_by_id := {}
## The same memoization for the per-bullet/per-enemy passes, which otherwise
## rebuilt a string atlas key per projectile and per enemy every frame.
var _proj_tex_by_group := {}
var _enemy_tex_by_id := {}
## tile id -> its data sub-dict, so the per-frame wall/collision/light scans stop
## re-walking library.tiles.get(id).get("data") on every cell every call.
var _data_by_id := {}
## group id -> {color: Color, radius, flickers}, the resolved projectile light the
## 2D/3D lighting scans read per bullet; the hex is parsed once here, not per frame.
var _proj_light_by_group := {}
## enemy id -> {color: Color, radius, flickers}, the resolved enemy glow (e.g. the
## cult effigies) the lighting scan reads; same shape and parse-once rule as above.
var _enemy_light_by_id := {}
## enemy id -> enemy_look(), read directly by the enemy queue each frame.
var enemy_looks := {}
## group id -> how long its shots slow a player they hit, in ms (0: they don't).
var _slow_ms_by_group := {}
## tile id -> tile_look(), read directly by the ground passes (a call per cell into
## another script costs more than the cell's draw).
var tile_looks := {}
## tile id -> tile_solid_rows(), read per collision cell by movement prediction.
var _solid_rows_by_id := {}
## tile id -> tile_caption().
var _caption_by_id := {}
## The most rows any tile blocks, and the most rows any tile's art reaches below its
## own cell; 0 until first asked once the content is ready.
var _tallest_solid := 0
var _tallest_spill := 0


## Content first, then every sheet it refers to. Awaited, because over HTTP
## both are requests; against the data repo on disk neither suspends, so the
## desktop path stays effectively synchronous through the same call.
func load_from(source: ContentSource, code := GameLanguage.ENGLISH) -> bool:
	_source = source
	var loaded: bool = await library.load_from(source)
	await use_language(code)
	tables_loaded.emit()
	levels.parse(library.exp_levels)
	await sprites.preload_sheets(source, library.sheet_keys())
	ready = true
	return loaded


## Puts the data service's translation into `code` over the content's and the
## interface's English; English itself, or a language with no translations served
## yet, leaves the English.
func use_language(code: String) -> void:
	language = code
	ServerText.current = server_text
	if code == GameLanguage.ENGLISH or _source == null:
		translation.reset()
		interface_text.remove()
		server_text.reset()
	else:
		var catalog: Variant = await _read_json(ContentTranslation.catalog_file(code))
		if _interface_texts.is_empty():
			_interface_texts = UiTranslation.texts_from(await _read_json(UiTranslation.FILE))
		if language != code:
			return
		var entries: Dictionary = catalog.get("entries", {}) if catalog is Dictionary else {}
		translation.apply(library, entries)
		interface_text.apply(code, _interface_texts, entries)
		server_text.apply(entries)
	_caption_by_id.clear()
	language_applied.emit()


## The file's JSON, or null when it is missing or unreadable.
func _read_json(file: String) -> Variant:
	var read: Array = await _source.read(file)
	if int(read[0]) != OK:
		return null
	return JSON.parse_string(PackedByteArray(read[1]).get_string_from_utf8())


func summary() -> String:
	return library.summary()


## Content-load problems plus any sprite sheet that turned out to be missing.
var errors: Array[String]:
	get:
		var all: Array[String] = []
		all.append_array(library.errors)
		all.append_array(sprites.errors)
		return all

var tiles: Dictionary:
	get: return library.tiles
var enemies: Dictionary:
	get: return library.enemies
var items: Dictionary:
	get: return library.items
var projectile_groups: Dictionary:
	get: return library.projectile_groups


# --- tiles -----------------------------------------------------------------

## Everything the ground passes ask of a tile, resolved once: its texture, the
## square it draws into, its draw height and its LOOK_* flags.
func tile_look(tile_id: int) -> Array:
	var look: Array = tile_looks.get(tile_id, NO_LOOK)
	if not look.is_empty():
		return look
	var data := tile_data(tile_id)
	var flags := 0
	if int(data.get("isWall", 0)) != 0:
		flags |= LOOK_WALL
	if int(data.get("hasCollision", 0)) != 0:
		flags |= LOOK_COLLISION
	if int(data.get("slows", 0)) != 0:
		flags |= LOOK_SLOWS
	if tile_is_liquid(tile_id):
		flags |= LOOK_LIQUID
	if int(data.get("noBlend", 0)) != 0:
		flags |= LOOK_NO_BLEND
	if not tile_frames(tile_id).is_empty() and not flags & (LOOK_WALL | LOOK_LIQUID):
		flags |= LOOK_ANIMATED
	look = [tile_texture(tile_id), tile_render_size(tile_id), tile_render_height(tile_id), flags]
	if ready:
		tile_looks[tile_id] = look
	return look


func tile_texture(tile_id: int) -> AtlasTexture:
	if _tex_by_id.has(tile_id):
		return _tex_by_id[tile_id]
	var texture := sprites.atlas_for(library.tiles.get(tile_id, {}))
	if ready:
		_tex_by_id[tile_id] = texture
	return texture


## The frames of a tile that moves on its own (a flame, a twinkling star): tiles.json
## "animation" {"frames", "frameMs"}, drawn in the columns from its own. Empty for a
## still tile.
func tile_frames(tile_id: int) -> Array:
	if _frames_by_id.has(tile_id):
		return _frames_by_id[tile_id]
	var definition: Dictionary = library.tiles.get(tile_id, {})
	var animation: Variant = definition.get("animation")
	var frames: Array = []
	if animation is Dictionary and int(animation.get("frames", 0)) > 1:
		for i in int(animation["frames"]):
			var cell := definition.duplicate()
			cell["col"] = int(definition.get("col", 0)) + i
			frames.append(sprites.atlas_for(cell))
		if frames.has(null):
			frames = []
	if ready:
		_frames_by_id[tile_id] = frames
	return frames


## Seconds each of a moving tile's frames shows.
func tile_frame_seconds(tile_id: int) -> float:
	var animation: Dictionary = library.tiles.get(tile_id, {}).get("animation", {})
	return maxf(float(animation.get("frameMs", 150)), 16.0) / 1000.0


## How tall to draw this tile, in world pixels. Wall art is 8x16: the upper
## square is the top face and the lower one the front face, so it draws two
## cells tall anchored at the cell top and spills south over the floor below.
## Drawing it one cell tall shows only the top face.
func tile_render_height(tile_id: int) -> float:
	var definition: Dictionary = library.tiles.get(tile_id, {})
	var size := int(definition.get("spriteSize", DEFAULT_TILE_SPRITE_SIZE))
	var height := int(definition.get("spriteHeight", 0))
	if size <= 0 or height <= size:
		return float(TILE_RENDER_SIZE)
	return TILE_RENDER_SIZE * (float(height) / float(size))


## Rows of the map a collision tile blocks, counting down from its own cell: its own
## cell for a square tile or an 8x16 wall, every row it covers for taller wall art.
## Mirrors the server's TileModel.solidRows; prediction and the server must agree.
func tile_solid_rows(tile_id: int) -> int:
	if _solid_rows_by_id.has(tile_id):
		return _solid_rows_by_id[tile_id]
	var definition: Dictionary = library.tiles.get(tile_id, {})
	var size := int(definition.get("spriteSize", 0))
	if size <= 0:
		size = DEFAULT_TILE_SPRITE_SIZE
	var rows := ceili(float(int(definition.get("spriteHeight", 0))) / size)
	rows = rows if rows > 2 else 1
	if ready:
		_solid_rows_by_id[tile_id] = rows
	return rows


## The most rows any tile blocks: how far north a collision test has to look.
func tallest_solid_rows() -> int:
	if _tallest_solid > 0:
		return _tallest_solid
	var tallest := 1
	for tile_id in library.tiles:
		tallest = maxi(tallest, tile_solid_rows(tile_id))
	if ready:
		_tallest_solid = tallest
	return tallest


## The most rows any tile's art reaches south of its own cell: one for an 8x16 wall,
## two for 8x24. How far a chunk has to look north for faces spilling into it.
func tallest_spill_rows() -> int:
	if _tallest_spill > 0:
		return _tallest_spill
	var tallest := 1
	for tile_id in library.tiles:
		tallest = maxi(tallest, ceili(tile_render_height(tile_id) / TILE_RENDER_SIZE) - 1)
	if ready:
		_tallest_spill = tallest
	return tallest


## The square px a tile's sprite is drawn at (tiles.json `size`). Oversized decorations
## (large trees/bushes) render bigger than the 32px cell and spill over the neighbours you
## can walk under; the solid trunk stays the centre cell. Defaults to the cell, so ordinary
## tiles are unchanged.
func tile_render_size(tile_id: int) -> float:
	var definition: Dictionary = library.tiles.get(tile_id, {})
	var drawn := int(definition.get("size", TILE_RENDER_SIZE))
	return float(drawn) if drawn > 0 else float(TILE_RENDER_SIZE)


## The rect a tile's sprite is drawn into: its 32px cell, or a larger square centred on
## the cell for oversized decorations (large trees). One source of truth so every pass
## that draws the prop (billboard ring, body, bottom outline) agrees -- mismatched sizes
## were double-rendering a 32 behind the 64.
func tile_render_rect(tile_id: int, cell_rect: Rect2) -> Rect2:
	var drawn := tile_render_size(tile_id)
	if drawn <= cell_rect.size.x:
		return cell_rect
	var inset := (drawn - cell_rect.size.x) * 0.5
	if tile_anchor_bottom(tile_id):
		# Pin the sprite's bottom edge to the cell's bottom and grow upward (centred
		# horizontally), so the extra size spills north/sideways but never renders down
		# over the tile below.
		var top := cell_rect.position.y + cell_rect.size.y - drawn
		return Rect2(Vector2(cell_rect.position.x - inset, top), Vector2(drawn, drawn))
	return Rect2(cell_rect.position - Vector2(inset, inset), Vector2(drawn, drawn))


## True when an oversized tile pins its bottom to the cell's bottom edge and scales upward
## (tiles.json `anchorBottom`), instead of the default centred spill. Lets a tweaked-size
## sprite sit on its cell without covering the tile to its south.
func tile_anchor_bottom(tile_id: int) -> bool:
	return bool(library.tiles.get(tile_id, {}).get("anchorBottom", false))


## The top `fraction` of a large decoration's sprite -- its canopy -- redrawn over the
## entities so a character behind/under it is covered. Null for ordinary tiles.
func tile_canopy(tile_id: int, fraction: float) -> AtlasTexture:
	return sprites.canopy_for(library.tiles.get(tile_id, {}), fraction, DEFAULT_TILE_SPRITE_SIZE)


## The square top face of a tall wall, or null for anything else. Redrawn
## above the entities so a character behind the wall is covered by it while
## one standing in front of its south-spilling face is not.
func tile_top_face(tile_id: int) -> AtlasTexture:
	if _top_face_by_id.has(tile_id):
		return _top_face_by_id[tile_id]
	var texture := sprites.top_face_for(library.tiles.get(tile_id, {}), DEFAULT_TILE_SPRITE_SIZE)
	if ready:
		_top_face_by_id[tile_id] = texture
	return texture


## A breakable wall's crack overlay for `stage` (1-3), the full 8x16 cell.
## A supporter tier's heart (1 plain, 2 gold): the badge that tier grants. Null if none or its image is missing.
func supporter_badge(tier := 1) -> Texture2D:
	for badge_id in library.badges:
		if int(library.badges[badge_id].get("supporterTier", 0)) == tier:
			return badge_texture(badge_id)
	return null


## The badge worn beside a name, by its badges.json id; null for none or a missing image.
## The badge a player wears: their guild's painted one for id -1, otherwise a badges.json badge.
## A badge id this client doesn't know was published after it started: fetch the cosmetics again.
func worn_badge_texture(player: Dictionary) -> Texture2D:
	var badge_id := int(player.get("badge_id", 0))
	if badge_id == GuildBadges.GUILD_BADGE_ID:
		return guild_badges.texture(String(player.get("guild_badge", "")))
	if badge_id > 0 and not library.badges.has(badge_id):
		request_cosmetics_top_up("badge:%d" % badge_id)
	return badge_texture(badge_id)


## A cosmetic effect (an Aura; not a status effect) by its id, {} for none. An id this client
## doesn't know was published after it started: fetch the cosmetics again.
func cosmetic_effect(effect_id: int) -> Dictionary:
	var effect: Dictionary = library.cosmetic_effects.get(effect_id, {})
	if effect.is_empty() and effect_id > 0:
		request_cosmetics_top_up("aura:%d" % effect_id)
	return effect


## A skin id this client doesn't know (published after it started): fetch the cosmetics again.
func note_skin(skin_id: int) -> void:
	if skin_id > 0 and not library.skins.has(skin_id):
		request_cosmetics_top_up("skin:%d" % skin_id)


## Re-reads badges, skins and their sheets for an unknown cosmetic (`wanted`), at most once every
## TOP_UP_GAP_MS and once per cosmetic. Fire and forget: callers are draw code, and what arrives
## is simply drawn from the next frame.
func request_cosmetics_top_up(wanted: String) -> void:
	if _source == null or _topping_up or _top_up_tried.has(wanted) or Time.get_ticks_msec() - _topped_up_at < TOP_UP_GAP_MS:
		return
	_top_up_tried[wanted] = true
	_topping_up = true
	_topped_up_at = Time.get_ticks_msec()
	_top_up_cosmetics()


func _top_up_cosmetics() -> void:
	var keys: Array = await library.reload_cosmetics(_source)
	# One at a time and swapped in place: the old art keeps drawing until the new arrives.
	for key in keys:
		var texture := await SheetPreloader.read_sheet(_source, key)
		if texture != null:
			sprites.replace(key, texture)
	classes_art.refresh()
	_topping_up = false


func badge_texture(badge_id: int) -> Texture2D:
	var badge: Dictionary = library.badges.get(badge_id, {})
	if badge_id <= 0 or badge.is_empty():
		return null
	var size := maxi(1, int(badge.get("spriteSize", 16)))
	return sprites.atlas(String(badge.get("spriteKey", "")), int(badge.get("row", 0)), int(badge.get("col", 0)), size)


func crack_overlay(stage: int) -> AtlasTexture:
	return sprites.atlas(ContentLibrary.CRACK_SHEET, 0, stage - 1, DEFAULT_TILE_SPRITE_SIZE,
		DEFAULT_TILE_SPRITE_SIZE, CRACK_CELL_HEIGHT)


## The overlay's upper square: for square tiles, and for the wall top face redrawn over entities.
func crack_top_face(stage: int) -> AtlasTexture:
	return sprites.top_face(ContentLibrary.CRACK_SHEET, 0, stage - 1, DEFAULT_TILE_SPRITE_SIZE,
		CRACK_CELL_HEIGHT)


func tile_data(tile_id: int) -> Dictionary:
	if _data_by_id.has(tile_id):
		return _data_by_id[tile_id]
	var data: Dictionary = library.tiles.get(tile_id, {}).get("data", {})
	if ready:
		_data_by_id[tile_id] = data
	return data


## The caption floated under an interactive tile: its `label`, else its interaction
## type's name ("fame_store" -> "Fame Store"); "" for a tile nobody interacts with.
func tile_caption(tile_id: int) -> String:
	if _caption_by_id.has(tile_id):
		return _caption_by_id[tile_id]
	var caption := ""
	var definition: Dictionary = library.tiles.get(tile_id, {})
	# interactionType and label are often present-but-null, and str(null) is "<null>".
	var type_value: Variant = definition.get("interactionType")
	if type_value != null and str(type_value) != "":
		var override: Variant = definition.get("label")
		if override != null and str(override) != "":
			caption = str(override)
		else:
			var kind := str(type_value)
			caption = TranslationServer.translate(TILE_CAPTIONS.get(kind, kind.capitalize()))
	if ready:
		_caption_by_id[tile_id] = caption
	return caption


func tile_has_collision(tile_id: int) -> bool:
	return int(tile_data(tile_id).get("hasCollision", 0)) != 0


func tile_slows(tile_id: int) -> bool:
	return int(tile_data(tile_id).get("slows", 0)) != 0


## The movement speed multiplier for standing on this tile: 1.0 for normal ground,
## 1/3 for a full slow (slowFactor 1.0, matching the server's old divide-by-3), and
## >1 for a speed-up tile (negative slowFactor). A tile with an exposure curve
## applies its slowFactor in proportion to the meter's exposure. Mirrors
## TileManager.speedMul so local movement prediction agrees with the server.
func tile_speed_mul(tile_id: int, exposure: ExposureMeter = null) -> float:
	if not tile_slows(tile_id):
		return 1.0
	var factor := float(tile_data(tile_id).get("slowFactor", 0.0))
	if factor == 0.0:
		factor = 1.0  # legacy slows tile with no explicit factor = the old divide-by-3
	factor = clampf(factor, -1.0, 1.0)
	var curve := tile_exposure_curve(tile_id)
	if curve != "":
		factor *= ExposureCurve.strength_at(curve, exposure.ticks_on(tile_id) if exposure else 0)
	return 1.0 - (2.0 / 3.0) * factor


## How far a moving floor carries whoever stands on it, in tiles a second. Mirrors
## TileManager.feetPush.
func tile_push(tile_id: int) -> Vector2:
	var data := tile_data(tile_id)
	return Vector2(float(data.get("pushX", 0.0)), float(data.get("pushY", 0.0)))


## The exposure curve ("SLOW", "MEDIUM", "FAST") a speed tile builds its effect
## with, or "" for one that applies it at once (or doesn't change speed).
func tile_exposure_curve(tile_id: int) -> String:
	if not tile_slows(tile_id):
		return ""
	var curve := str(tile_data(tile_id).get("exposureCurve", ""))
	return curve if ExposureCurve.CURVES.has(curve) else ""


## Whether the animated liquid layer draws this tile -- any non-empty data.liquid name
## ("water", "lava", "acid", ...). Cached once the content has loaded (an empty library
## is never cached, so a lookup during the slow remote load doesn't freeze the set empty).
func tile_is_liquid(tile_id: int) -> bool:
	_build_liquids()
	return _liquid_tiles.has(tile_id)


## Whether a liquid tile is lava (vs water). Drives the renderer's edge animation
## branch; replaces the old average-colour heuristic.
func tile_is_lava(tile_id: int) -> bool:
	_build_liquids()
	return _liquid_tiles.get(tile_id, "") == "lava"


## A liquid tile's data.liquid kind ("water", "lava", "slime", ...), lower case; "" for dry ground.
func liquid_kind(tile_id: int) -> String:
	_build_liquids()
	return _liquid_tiles.get(tile_id, "")


func tile_submerges(tile_id: int) -> bool:
	_build_liquids()
	return SUBMERGING_LIQUIDS.has(_liquid_tiles.get(tile_id, ""))


## Whether a dry tile swallows a body standing on it (data.sinks), as quicksand does:
## drawn sunk like a liquid, down as far as its exposure has built.
func tile_sinks(tile_id: int) -> bool:
	return int(tile_data(tile_id).get("sinks", 0)) != 0


func _build_liquids() -> void:
	if _liquid_built:
		return
	if library.tiles.is_empty():
		return
	_liquid_built = true
	for id in library.tiles:
		var kind := str(library.tiles[id].get("data", {}).get("liquid", "")).to_lower()
		# Any named liquid animates and blends a shoreline, not just water/lava: "lava"
		# keeps its bubbling edge, every other name (acid, swamp, slime...) gets the
		# water-style shore tinted from its own tile palette.
		if kind != "":
			_liquid_tiles[id] = kind


func tile_is_wall(tile_id: int) -> bool:
	return int(tile_data(tile_id).get("isWall", 0)) != 0


func tile_name(tile_id: int) -> String:
	return library.tiles.get(tile_id, {}).get("name", "Unknown_%d" % tile_id)


## The light a tile emits, or an empty dict for the vast majority that emit
## none. {strength: reach in tiles, color: "#rrggbb", style: "flicker"|"steady"}.
func tile_light(tile_id: int) -> Dictionary:
	var light: Variant = tile_data(tile_id).get("light")
	return light if light is Dictionary else {}


## Every light-emitting tile id -> {color: Color, radius: reach in tiles,
## flickers: bool, lava: bool}, parsed once from data.light. The one source of truth both
## the 2D and 3D lighting scan against.
func light_emitters() -> Dictionary:
	if _light_emitters_built:
		return _light_emitters
	# Don't cache an empty map before the content has loaded, or a scan that ran
	# during the (slow, over-HTTP) load would freeze the lighting off for good.
	if library.tiles.is_empty():
		return _light_emitters
	_light_emitters_built = true
	for id in library.tiles:
		var light := tile_light(id)
		var strength := float(light.get("strength", 0.0))
		if strength <= 0.0:
			continue
		var hex := str(light.get("color", "#ffffff"))
		_light_emitters[id] = {
			"color": Color.html(hex) if Color.html_is_valid(hex) else Color.WHITE,
			"radius": strength,
			"flickers": str(light.get("style", "steady")) == "flicker",
			"lava": tile_is_lava(id),
		}
	return _light_emitters


# --- entities --------------------------------------------------------------

func enemy_texture(enemy_id: int) -> AtlasTexture:
	if _enemy_tex_by_id.has(enemy_id):
		return _enemy_tex_by_id[enemy_id]
	var texture := sprites.atlas_for(library.enemies.get(enemy_id, {}))
	if ready:
		_enemy_tex_by_id[enemy_id] = texture
	return texture


func enemy_name(enemy_id: int) -> String:
	return library.enemies.get(enemy_id, {}).get("name", "Enemy_%d" % enemy_id)


func projectile_texture(group_id: int) -> AtlasTexture:
	if _proj_tex_by_group.has(group_id):
		return _proj_tex_by_group[group_id]
	var texture := sprites.atlas_for(library.projectile_groups.get(group_id, {}))
	if ready:
		_proj_tex_by_group[group_id] = texture
	return texture


## A bullet's group this client doesn't know was added on the server after it started: the
## server still moves and lands those shots, but with no definition they draw nothing. Re-reads
## projectile-groups.json at most once every TOP_UP_GAP_MS and once per group. Fire and forget,
## like the cosmetics top-up: the shots draw from the frame after the groups arrive.
func note_projectile_group(group_id: int) -> void:
	if group_id <= 0 or library.projectile_groups.has(group_id):
		return
	if _source == null or _groups_topping_up or _groups_top_up_tried.has(group_id) \
			or Time.get_ticks_msec() - _groups_topped_up_at < TOP_UP_GAP_MS:
		return
	_groups_top_up_tried[group_id] = true
	_groups_topping_up = true
	_groups_topped_up_at = Time.get_ticks_msec()
	_top_up_projectile_groups()


func _top_up_projectile_groups() -> void:
	var keys: Array = await library.reload_projectile_groups(_source)
	for key in keys:
		if sprites.holds(key):
			continue
		sprites.expect(key)
		var texture := await SheetPreloader.read_sheet(_source, key)
		if texture != null:
			sprites.store(key, texture)
	# Groups looked up before they arrived cached as empty: look them up again.
	_proj_tex_by_group.clear()
	_proj_light_by_group.clear()
	_slow_ms_by_group.clear()
	projectiles_art.forget()
	_groups_topping_up = false


## How long a shot from this group slows the player it hits, in ms, or 0. The
## wire names a bullet's group, not which of the group's projectiles it is, so a
## group whose projectiles disagree counts as slowing only if most of them do.
func slow_ms(group_id: int) -> int:
	if _slow_ms_by_group.has(group_id):
		return _slow_ms_by_group[group_id]
	var projectiles: Array = library.projectile_groups.get(group_id, {}).get("projectiles", [])
	var slowing := 0
	var longest := 0
	for definition in projectiles:
		for effect in definition.get("effects", []):
			if int(effect.get("effectId", -1)) == SLOWED_EFFECT:
				slowing += 1
				longest = maxi(longest, int(effect.get("duration", 0)))
				break
	var result := longest if slowing * 2 > projectiles.size() else 0
	if ready:
		_slow_ms_by_group[group_id] = result
	return result


## The projectiles a group fires, with angles resolved from their string form.
func projectiles_in_group(group_id: int) -> Array:
	var out: Array = []
	for definition in library.projectile_groups.get(group_id, {}).get("projectiles", []):
		var resolved: Dictionary = definition.duplicate()
		resolved["angle"] = ProjectileAngle.parse(definition.get("angle", 0))
		out.append(resolved)
	return out


func item_projectile_group(item_id: int) -> int:
	return int(library.items.get(item_id, {}).get("damage", {}).get("projectileGroupId", 0))


## The light a projectile group emits, or an empty dict. Authored per group in
## projectile-groups.json (peer of spriteKey/fx), same {strength, color, style}
## shape as a tile's data.light -- so any projectile can glow, not just magic.
func projectile_light(group_id: int) -> Dictionary:
	var light: Variant = library.projectile_groups.get(group_id, {}).get("light")
	return light if light is Dictionary else {}


## The same light resolved to a Color + reach, parsed once per group -- what the
## per-frame lighting scans read, so they stop re-parsing the hex every bullet.
## Empty for the groups that emit none; built lazily, cached once content is ready.
func projectile_light_resolved(group_id: int) -> Dictionary:
	if _proj_light_by_group.has(group_id):
		return _proj_light_by_group[group_id]
	var light := projectile_light(group_id)
	var resolved := {}
	var strength := float(light.get("strength", 0.0))
	if strength > 0.0:
		var hex := str(light.get("color", "#ffffff"))
		resolved = {
			"color": Color.html(hex) if Color.html_is_valid(hex) else Color.WHITE,
			"radius": strength,
			"flickers": str(light.get("style", "steady")) == "flicker",
		}
	if ready:
		_proj_light_by_group[group_id] = resolved
	return resolved


## An enemy type's data.light ({strength, color, style}) resolved to {color, radius,
## flickers} -- same shape and parse-once caching as projectile_light_resolved, so the
## lighting scan can hang a travelling glow on glowing enemies (e.g. cult effigies).
func enemy_light_resolved(enemy_id: int) -> Dictionary:
	if _enemy_light_by_id.has(enemy_id):
		return _enemy_light_by_id[enemy_id]
	var light: Variant = library.enemies.get(enemy_id, {}).get("light")
	var resolved := {}
	if light is Dictionary:
		var strength := float(light.get("strength", 0.0))
		if strength > 0.0:
			var hex := str(light.get("color", "#ffffff"))
			resolved = {
				"color": Color.html(hex) if Color.html_is_valid(hex) else Color.WHITE,
				"radius": strength,
				"flickers": str(light.get("style", "steady")) == "flicker",
			}
	if ready:
		_enemy_light_by_id[enemy_id] = resolved
	return resolved


## How an enemy type is posed on the ground layer: `rotates` turns the sprite to
## face its travel instead of mirroring it (data.rotateToMotion -- chain bosses,
## wyrms), and `layer` lifts it above every body on a lower layer regardless of
## depth (data.drawLayer -- flyers over walkers, a head over its own neck). Empty
## for the ordinary enemy, so the queue can skip it in one test.
func enemy_look(enemy_id: int) -> Dictionary:
	if enemy_looks.has(enemy_id):
		return enemy_looks[enemy_id]
	var entry: Dictionary = library.enemies.get(enemy_id, {})
	var look := {}
	if bool(entry.get("rotateToMotion", false)):
		look["rotates"] = true
	if int(entry.get("drawLayer", 0)) != 0:
		look["layer"] = int(entry["drawLayer"])
	if ready:
		enemy_looks[enemy_id] = look
	return look


func item_name(item_id: int) -> String:
	return library.items.get(item_id, {}).get("name", "Item_%d" % item_id)


## The catalog entry behind a wire item: itemClass, archetypeId and the art
## travel by itemId, not on the item itself.
func item_definition(item_id: int) -> Dictionary:
	return library.items.get(item_id, {})


## Item art defaults to 8px cells, as the web client's `spriteSize || 8`.
func item_texture(item_id: int) -> AtlasTexture:
	return sprites.atlas_for(library.items.get(item_id, {}))


## Archetypes drive the multi-shot fan, spread, range and piercing the server
## applies, so a predicted shot has to read the same numbers.
func archetype_for_item(item_id: int) -> Dictionary:
	var archetype_id := int(library.items.get(item_id, {}).get("archetypeId", 0))
	return library.weapon_archetypes.get(archetype_id, {})
