class_name SpriteCache
extends RefCounted

## Slices sprite sheets into AtlasTextures and caches both.
##
## Sheets are read through a ContentSource at runtime, not imported as Godot
## resources, so the data repo stays the source of truth and needs no reimport.
## Every sheet is read up front. texture() is called from _draw, which cannot
## await, so nothing can be fetched on demand -- over HTTP the frame would be
## long gone before the bytes arrived. Both sources preload for that reason,
## which also means the desktop exercises the path the browser depends on.

const DEFAULT_SPRITE_SIZE := 8

var errors: Array[String] = []

var _textures := {}   # sprite key -> Texture2D (null when missing)
var _pending := {}    # sprite key -> true while its read is in flight
var _unlisted := {}   # sprite key -> true once asked for without being read
var _preloaded := false
var _atlases := {}    # "key:row:col:size:width" -> AtlasTexture


## How many sheets have been read so far, missing ones included: progress.
func sheet_count() -> int:
	return _textures.size()


## Reads each sheet once, all of them at once, recording the ones that are
## not there. Called with ContentLibrary.sheet_keys() as soon as the content
## JSON has landed.
func preload_sheets(source: ContentSource, keys: Array) -> void:
	await SheetPreloader.new(self).run(source, keys)
	_preloaded = true


## Whether a sheet has been read or is being read: asked for once, either way.
func holds(key: String) -> bool:
	return _textures.has(key) or _pending.has(key)


func expect(key: String) -> void:
	_pending[key] = true


## Swaps in a re-read sheet (changed on the server) and drops the slices cut from the old one.
func replace(key: String, texture: Texture2D) -> void:
	_textures[key] = texture
	_pending.erase(key)
	_unlisted.erase(key)
	var prefix := key + ":"
	for slice_key in _atlases.keys():
		if String(slice_key).begins_with(prefix):
			_atlases.erase(slice_key)


func store(key: String, texture: Texture2D) -> void:
	_pending.erase(key)
	_textures[key] = texture


## Region for one cell of a sheet.
##
## `width` differs from `size` only for the double-width frames some attack
## animations use. `height` is the cell's own height and doubles as the row
## stride, because a sheet of 8x16 cells indexes rows by 16 -- that is how the
## reference clients slice it (`rect(col * cellW, row * cellH, w, h)`), and 42
## of the shipped tiles are 8x16 walls.
func atlas(sprite_key: String, row: int, col: int, size: int, width: int = -1,
		height: int = -1) -> AtlasTexture:
	if sprite_key == "" or size <= 0:
		return null
	if width <= 0:
		width = size
	if height <= 0:
		height = size

	var key := "%s:%d:%d:%d:%d:%d" % [sprite_key, row, col, size, width, height]
	if _atlases.has(key):
		return _atlases[key]

	var sheet := texture(sprite_key)
	if sheet == null:
		_remember_missing(key, sprite_key)
		return null

	var slice := AtlasTexture.new()
	slice.atlas = sheet
	slice.region = Rect2(col * size, row * height, width, height)
	slice.filter_clip = true
	_atlases[key] = slice
	return slice


## A cache lookup, nothing more -- see the note above on why. A sheet asked for
## before it is read (a panel built before content lands) is not cached as
## missing: that would make the preload skip it, and it would never load.
func texture(sprite_key: String) -> Texture2D:
	if _textures.has(sprite_key):
		return _textures[sprite_key]
	# Content naming a sheet that sheet_keys() did not enumerate. Recorded once
	# rather than once per frame per sprite, and only after the preload ran.
	if _preloaded and not _unlisted.has(sprite_key):
		_unlisted[sprite_key] = true
		errors.append("sprite sheet not preloaded: %s" % sprite_key)
	return null


## A slice of a missing sheet is cached as missing only once the sheet has been
## read (or the preload is over); before that, a later call may still find it.
func _remember_missing(slice_key: String, sprite_key: String) -> void:
	if _preloaded or _textures.has(sprite_key):
		_atlases[slice_key] = null


## The upper square of a tall cell.
##
## Wall art is 8x16 -- top face above, front face below -- and the top face
## alone is what gets redrawn over the entities. The row stride stays the full
## cell height while the region is square, which is the one case the general
## call cannot express (it uses one value for both).
func top_face(sprite_key: String, row: int, col: int, size: int, cell_height: int) -> AtlasTexture:
	if sprite_key == "" or size <= 0 or cell_height <= size:
		return null

	var key := "top:%s:%d:%d:%d:%d" % [sprite_key, row, col, size, cell_height]
	if _atlases.has(key):
		return _atlases[key]

	var sheet := texture(sprite_key)
	if sheet == null:
		_remember_missing(key, sprite_key)
		return null

	var slice := AtlasTexture.new()
	slice.atlas = sheet
	slice.region = Rect2(col * size, row * cell_height, size, size)
	slice.filter_clip = true
	_atlases[key] = slice
	return slice


## The top `fraction` of a cell, for a large decoration's canopy redrawn over the
## entities. Row stride stays the full cell size (`general` can't express a non-square
## region at a square stride), the region is the top slice. Null for an empty def.
func canopy_for(definition: Dictionary, fraction: float, default_size := DEFAULT_SPRITE_SIZE) -> AtlasTexture:
	if definition.is_empty() or fraction <= 0.0:
		return null
	var size := int(definition.get("spriteSize", default_size))
	if size <= 0:
		size = default_size
	var sprite_key := str(definition.get("spriteKey", ""))
	if sprite_key == "":
		return null
	var slice_h := int(round(size * clampf(fraction, 0.01, 1.0)))
	if slice_h <= 0:
		return null
	var row := int(definition.get("row", 0))
	var col := int(definition.get("col", 0))
	var key := "canopy:%s:%d:%d:%d:%d" % [sprite_key, row, col, size, slice_h]
	if _atlases.has(key):
		return _atlases[key]
	var sheet := texture(sprite_key)
	if sheet == null:
		_remember_missing(key, sprite_key)
		return null
	var slice := AtlasTexture.new()
	slice.atlas = sheet
	slice.region = Rect2(col * size, row * size, size, slice_h)
	slice.filter_clip = true
	_atlases[key] = slice
	return slice


## `top_face` for the same definition shape `atlas_for` takes.
func top_face_for(definition: Dictionary, default_size := DEFAULT_SPRITE_SIZE) -> AtlasTexture:
	if definition.is_empty():
		return null
	var size := int(definition.get("spriteSize", default_size))
	if size <= 0:
		size = default_size
	return top_face(
		definition.get("spriteKey", ""),
		int(definition.get("row", 0)),
		int(definition.get("col", 0)),
		size,
		int(definition.get("spriteHeight", 0)),
	)


## Convenience for the common "definition dict with spriteKey/row/col" shape.
func atlas_for(definition: Dictionary, default_size := DEFAULT_SPRITE_SIZE) -> AtlasTexture:
	if definition.is_empty():
		return null
	var size := int(definition.get("spriteSize", default_size))
	if size <= 0:
		size = default_size
	return atlas(
		definition.get("spriteKey", ""),
		int(definition.get("row", 0)),
		int(definition.get("col", 0)),
		size,
		-1,
		int(definition.get("spriteHeight", 0)),
	)
