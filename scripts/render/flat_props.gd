class_name FlatProps
extends RefCounted

## Which collision-layer props lie flat on the floor in the 2.5D view.
##
## The 2.5D view stands every prop up as a billboard with its bottom edge on
## the ground. Art whose bottom pixel row is empty never reaches that edge, so
## standing it up leaves it floating: shells, algae, lily pads, grass tufts,
## flowers. Those are painted flat into the projected ground instead, exactly
## as the flat view draws them. Walls are boxes, and a labelled tile (the forge,
## the stores, the market, any tile with a label) always stands so its caption
## shows; this is only for terrain.

## tile id -> lies flat, and tile id -> has no art, for the content they were worked out from.
static var _flat := {}
static var _blank := {}
static var _content: GameData


static func lies_flat(content: GameData, tile_id: int) -> bool:
	_track(content)
	if _flat.has(tile_id):
		return _flat[tile_id]
	var flat := false
	if not always_stands(content, tile_id):
		var image: Variant = TileFeather.cell_image(content, tile_id)
		flat = image != null and bottom_row_empty(image)
	_flat[tile_id] = flat
	return flat


## No pixel of the tile's art shows: an invisible wall. It draws nothing, so
## nothing it would cast (a ground shadow) gives it away either.
static func blank(content: GameData, tile_id: int) -> bool:
	_track(content)
	if _blank.has(tile_id):
		return _blank[tile_id]
	var image: Variant = TileFeather.cell_image(content, tile_id)
	var empty: bool = image != null and (image as Image).is_invisible()
	_blank[tile_id] = empty
	return empty


static func _track(content: GameData) -> void:
	if content != _content:
		_content = content
		_flat.clear()
		_blank.clear()


## Walls, and any tile with a label: its caption has to be seen, so it stands
## whatever its art. Every interactive tile is captioned, so they stand too.
static func always_stands(content: GameData, tile_id: int) -> bool:
	if content.tile_is_wall(tile_id) or content.tile_caption(tile_id) != "":
		return true
	var label: Variant = content.tiles.get(tile_id, {}).get("label")
	return label != null and str(label) != ""


## No pixel of the image's bottom row shows.
static func bottom_row_empty(image: Image) -> bool:
	var bottom := image.get_height() - 1
	for x in image.get_width():
		if image.get_pixel(x, bottom).a > 0.0:
			return false
	return true
