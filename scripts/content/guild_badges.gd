class_name GuildBadges
extends RefCounted

## Guild badges: one painted image per guild, not part of the content files.
##
## A player wearing their guild's badge (badge id -1) carries a key,
## "guildId:version", on the wire. The image is fetched the first time a key
## is seen and kept by key, so a repainted badge (a new version) is fetched
## once and an unchanged one never again. Until it arrives nothing is drawn.

## The worn badge id that means "my guild's badge".
const GUILD_BADGE_ID := -1

## func(path: String) -> [ok: bool, bytes: PackedByteArray], awaited. Unset in tests
## that don't need images, which then simply draw no guild badge.
var fetch: Callable
var _textures := {}
var _pending := {}


## The image for a key, or null while it loads (or if the guild has none).
func texture(key: String) -> Texture2D:
	if key == "":
		return null
	if _textures.has(key):
		return _textures[key]
	if not _pending.has(key) and fetch.is_valid():
		_pending[key] = true
		_load(key)
	return null


## The path the image is served at; the version keeps a repaint from hitting a stale cache.
static func path_for(key: String) -> String:
	var parts := key.split(":")
	var version := parts[1] if parts.size() > 1 else "0"
	return "/game/guild/badge/%s.png?v=%s" % [parts[0].uri_encode(), version]


## Stores a decoded image for a key (the loader's last step, and a seam for tests).
func store(key: String, image: Image) -> void:
	_pending.erase(key)
	_textures[key] = ImageTexture.create_from_image(image) if image != null else null


func _load(key: String) -> void:
	var result: Array = await fetch.call(path_for(key))
	var image: Image = null
	if bool(result[0]):
		image = Image.new()
		if image.load_png_from_buffer(result[1]) != OK:
			image = null
	store(key, image)
