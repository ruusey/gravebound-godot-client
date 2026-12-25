class_name GameSettings
extends RefCounted

## What the player has switched on and off, and where it is kept.
##
## The web client's graphics settings (game.js DEFAULT_SETTINGS), each wired
## to the one place it governs, plus the desktop's vsync. Defaults are the
## web's except where this client's look differs: the wall side-bands, which
## the web calls its 'fancy' wall mode, are on here because they are how the
## walls have always been drawn. Kept in a ConfigFile under user://, which a
## browser keeps in the page's IndexedDB. The path is empty until Main sets
## it from the config, and an empty path reads and writes nothing, so a test
## or a scripted render always sees the defaults and never touches the file.

signal changed
## The player picked another language (set_language).
signal language_changed(code: String)

const DEFAULT_PATH := "user://settings.cfg"
const SECTION := "settings"
## The keys (KeyBindings), kept beside the switches; only those changed.
const KEYS := "bindings"
## Which panels are folded (PanelFold), by the panel's key; only those chosen.
const PANELS := "panels"
## Key -> [label, default], in the order the options panel lists them.
const DISPLAY := {"vsync": ["VSync", true]}
const GRAPHICS := {
	"show_other_players": ["Show other players", true],
	"show_other_bullets": ["Show other players' bullets", true],
	"show_ally_effects": ["Show other players' ability effects", true],
	"show_other_auras": ["Show other players' Auras", true],
	"ability_animations": ["Play ability animations", true],
	"show_names": ["Show player names", true],
	"show_status_chips": ["Show status effects", true],
	"show_chat_bubbles": ["Show chat bubbles", true],
	"show_damage_numbers": ["Show damage numbers", true],
	"hit_particles": ["Hit impact particles", true],
	"sprite_outlines": ["Sprite outlines", true],
	"loot_preview": ["Loot bag preview", true],
	"wall_bands": ["Wall side-bands", true],
	"lighting": ["Dynamic lighting", true],
	"bloom": ["Light bloom", true],
	"projectile_lighting": ["Projectile lighting", true],
	"animated_liquids": ["Animated water & lava", true],
	"terrain_fade_in": ["Dissolve in new terrain", true],
	"show_transition_screen": ["Show the realm transition screen", true],
	"plain_font": ["Plain text font", false],
	"view_25d": ["2.5D view", false],
}
## The lighting sliders on the Graphics tab: key -> [label, default, min, max, hint],
## each a multiple of the view's own tuned value, so 1 is the game as shipped. The
## flat view and the 2.5D view light the scene differently, so each has its own set.
const LEVELS := {
	"scene_brightness": ["Scene brightness", 1.0, 0.5, 1.5, SCENE_HINT],
	"tile_glow": ["Tile glow", 1.0, 0.0, 2.0, TILE_HINT],
	"enemy_glow": ["Enemy glow", 1.0, 0.0, 2.0, ENEMY_HINT],
	"player_glow": ["Player glow", 1.0, 0.0, 2.0, PLAYER_HINT],
	"projectile_glow": ["Projectile glow", 1.0, 0.0, 2.0, PROJECTILE_HINT],
	"bloom_intensity": ["Bloom intensity", 1.0, 0.0, 2.0,
		"How far bright lights halo out (with Light bloom on)."],
	"scene_brightness_25d": ["Scene brightness", 1.0, 0.5, 1.5, SCENE_HINT],
	"tile_glow_25d": ["Tile glow", 1.0, 0.0, 2.0, TILE_HINT],
	"enemy_glow_25d": ["Enemy glow", 1.0, 0.0, 2.0, ENEMY_HINT],
	"player_glow_25d": ["Player glow", 1.0, 0.0, 2.0, PLAYER_HINT],
	"projectile_glow_25d": ["Projectile glow", 1.0, 0.0, 2.0, PROJECTILE_HINT],
}
const SCENE_HINT := "The light over the whole world; dungeons stay darker than the overworld."
const TILE_HINT := "Light thrown by glowing tiles: lava, candles, crystals."
const ENEMY_HINT := "Light thrown by glowing enemies."
const PLAYER_HINT := "Light thrown by players' Auras."
const PROJECTILE_HINT := "Light thrown by glowing shots (with Projectile lighting on)."
## Which levels each view reads, as the Graphics tab groups them.
const FLAT_LEVELS := ["scene_brightness", "tile_glow", "enemy_glow", "player_glow", "projectile_glow", "bloom_intensity"]
const LEVELS_25D := ["scene_brightness_25d", "tile_glow_25d", "enemy_glow_25d", "player_glow_25d", "projectile_glow_25d"]
## Where the sliders are kept, beside the switches.
const LEVELS_SECTION := "levels"
## The sound switches, each flipping one gate in Sfx. Volume is a float, kept
## beside them (sound_volume), not a switch.
const AUDIO := {
	"sound": ["Sound effects", true],
	"sound_others": ["Other players' sounds", true],
	"sound_hits": ["Hit & damage sounds", true],
	"mute_own_attacks": ["Mute my projectiles", false],
}

var path := ""
## Master sound-effect volume, 0..1; Sfx reads it per play. The oggs are already
## loudness-normalized quiet, so this starts low.
var sound_volume := 0.5
## The player's UI scale and world zoom from the options, each 0 for
## automatic (DisplayScale); ScaleRow names them by these keys.
var ui_scale := 0.0
var world_zoom := 0.0
## The desktop chat's width and open height, dragged by its corner; zero for the default.
var chat_size := Vector2.ZERO
## How fast the 2.5D camera turns, as a multiple of its default rate (OrbitSpeedRow).
var orbit_speed := 1.0
## The language the player picked; "" until they pick one, which follows Steam or the system.
var language := ""
var _values := {}
var _levels := {}
var _panels := {}


func _init() -> void:
	for table in [DISPLAY, GRAPHICS, AUDIO]:
		for key in table:
			_values[key] = table[key][1]
	for key in LEVELS:
		_levels[key] = float(LEVELS[key][1])
	# Mobile GPUs can't afford the dynamic lights (20-30 fps in testing), so the
	# setting starts off there. A returning player's saved choice still wins, since
	# load_from overwrites these defaults.
	if _mobile_default_off():
		_values["lighting"] = false
		_values["bloom"] = false


## True on a phone/tablet (native or a touch web build), where lighting defaults off.
static func _mobile_default_off() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios") \
		or (OS.has_feature("web") and DisplayServer.is_touchscreen_available())


func is_on(key: String) -> bool:
	return bool(_values.get(key, true))


func set_on(key: String, on: bool) -> void:
	if not _values.has(key) or _values[key] == on:
		return
	_values[key] = on
	apply()
	save()
	changed.emit()


## Reads what was kept at `file_path` and keeps later changes there;
## anything missing or unknown keeps its default. An empty path keeps nothing.
func load_from(file_path: String) -> void:
	path = file_path
	var file := ConfigFile.new()
	var keys := {}
	if path != "" and file.load(path) == OK:
		for key in _values:
			_values[key] = bool(file.get_value(SECTION, key, _values[key]))
		for key in _levels:
			_levels[key] = _clamp_level(key, float(file.get_value(LEVELS_SECTION, key, _levels[key])))
		ui_scale = float(file.get_value(SECTION, "ui_scale", 0.0))
		world_zoom = float(file.get_value(SECTION, "world_zoom", 0.0))
		sound_volume = float(file.get_value(SECTION, "sound_volume", sound_volume))
		orbit_speed = float(file.get_value(SECTION, "orbit_speed", orbit_speed))
		chat_size = Vector2(float(file.get_value(SECTION, "chat_width", 0.0)),
			float(file.get_value(SECTION, "chat_height", 0.0)))
		language = String(file.get_value(SECTION, "language", ""))
		for action in file.get_section_keys(KEYS) if file.has_section(KEYS) else []:
			keys[action] = int(file.get_value(KEYS, action, 0))
		for panel in file.get_section_keys(PANELS) if file.has_section(PANELS) else []:
			_panels[panel] = bool(file.get_value(PANELS, panel, false))
	KeyBindings.apply(keys)
	apply()


func save() -> void:
	if path == "":
		return
	var file := ConfigFile.new()
	for key in _values:
		file.set_value(SECTION, key, _values[key])
	for key in _levels:
		file.set_value(LEVELS_SECTION, key, _levels[key])
	file.set_value(SECTION, "ui_scale", ui_scale)
	file.set_value(SECTION, "world_zoom", world_zoom)
	file.set_value(SECTION, "sound_volume", sound_volume)
	file.set_value(SECTION, "orbit_speed", orbit_speed)
	file.set_value(SECTION, "chat_width", chat_size.x)
	file.set_value(SECTION, "chat_height", chat_size.y)
	file.set_value(SECTION, "language", language)
	var keys := KeyBindings.custom()
	for action in keys:
		file.set_value(KEYS, action, keys[action])
	for panel in _panels:
		file.set_value(PANELS, panel, _panels[panel])
	file.save(path)


func set_language(code: String) -> void:
	if code == language:
		return
	language = code
	save()
	language_changed.emit(code)


## Whether a panel was folded by choice; `otherwise` when nothing was chosen.
func panel_folded(key: String, otherwise: bool) -> bool:
	return bool(_panels.get(key, otherwise))


func set_panel_folded(key: String, folded: bool) -> void:
	if _panels.get(key) == folded:
		return
	_panels[key] = folded
	save()


## A lighting slider's value (LEVELS); 1 for an unknown key.
func level(key: String) -> float:
	return float(_levels.get(key, 1.0))


## A lighting slider moved, clamped to its range and kept for next time.
func set_level(key: String, value: float) -> void:
	if not _levels.has(key):
		return
	value = _clamp_level(key, value)
	if is_equal_approx(value, level(key)):
		return
	_levels[key] = value
	save()
	changed.emit()


static func _clamp_level(key: String, value: float) -> float:
	return clampf(value, float(LEVELS[key][2]), float(LEVELS[key][3]))


## "ui_scale" or "world_zoom", 0 for automatic.
func set_scale(key: String, scale: float) -> void:
	if is_equal_approx(scale, scale_of(key)):
		return
	set(key, scale)
	save()
	changed.emit()


func scale_of(key: String) -> float:
	return float(get(key))


## The master SFX volume, 0..1; kept for next time.
func set_sound_volume(volume: float) -> void:
	volume = clampf(volume, 0.0, 1.0)
	if is_equal_approx(volume, sound_volume):
		return
	sound_volume = volume
	save()
	changed.emit()


## The 2.5D camera's turn rate, a multiple of the default; kept for next time.
func set_orbit_speed(speed: float) -> void:
	speed = clampf(speed, OrbitSpeedRow.MIN, OrbitSpeedRow.MAX)
	if is_equal_approx(speed, orbit_speed):
		return
	orbit_speed = speed
	save()
	changed.emit()


## The chat's dragged size, or zero to go back to the default; kept for next time.
func set_chat_size(size: Vector2) -> void:
	if size.is_equal_approx(chat_size):
		return
	chat_size = size
	save()
	changed.emit()


## A key for an action, kept; see KeyBindings.rebind for the swap.
func rebind(action: String, key: int) -> void:
	if not KeyBindings.rebind(action, key).is_empty():
		save()
		changed.emit()


func reset_keys() -> void:
	KeyBindings.apply({})
	save()
	changed.emit()


## What is not read at the point of drawing: the window's vsync, the
## outline every sprite pass stamps, and the interface's typeface.
func apply() -> void:
	SpriteOutline.enabled = is_on("sprite_outlines")
	InterfaceFont.use_plain(is_on("plain_font"))
	WallBandPass.enabled = is_on("wall_bands")
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if is_on("vsync") else DisplayServer.VSYNC_DISABLED)
