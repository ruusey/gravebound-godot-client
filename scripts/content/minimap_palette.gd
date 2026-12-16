class_name MinimapPalette
extends RefCounted

## What colour a tile is from above: the average of its own art.
##
## A floor is the average of its sprite's visible pixels. Whatever stands on
## the collision layer is laid over that floor by how much of the cell its art
## covers: a wall hides it, a tree mostly does, a torch tints it, and an
## invisible wall (blank art) leaves the floor showing.
##
## Only a tile whose art can't be read (no sheet, or none loaded yet) falls
## back to guessing from flags and name: red for a floor that burns, blue for
## a liquid, "sand", "grass" and "stone" in the name, else a brown hashed from
## its id so two unknown floors still tell apart.

const VOID := Color.BLACK
const WALL := Color("#aaaaaa")
const SAND := Color("#c8b888")
const GRASS := Color("#4a7a45")
const STONE := Color("#606068")
const WATER := Color("#3060a0")
const LAVA := Color("#c04020")
const DARK := Color("#2a2030")
const DEFAULT := Color("#3a3a38")

## The fallback's name rules, in order, so a name that matches two keeps its colour.
const BY_NAME := [
	[["sand", "beach", "desert"], SAND],
	[["grass", "forest", "green"], GRASS],
	[["stone", "grey", "rock", "cobble"], STONE],
	[["dark", "void", "obsidian"], DARK],
	[["water", "ocean", "sea"], WATER],
]

## tile id -> [average colour of its visible pixels, share of the cell they
## cover], or [] when its art can't be read, for the content it came from.
static var _art := {}
static var _content: GameData


## The pixel for one cell, given what each layer holds there (-1 or 0 for
## nothing). A cell with neither is a hole.
static func for_cell(content: GameData, base_id: int, collision_id: int) -> Color:
	var ground := for_base(content, base_id)
	if collision_id <= 0:
		return ground
	var art := art_of(content, collision_id)
	if art.is_empty():
		return WALL if content != null and content.tile_is_wall(collision_id) else STONE
	return ground.lerp(art[0], art[1])


static func for_base(content: GameData, tile_id: int) -> Color:
	if tile_id <= 0:
		return VOID
	if content == null or not content.tiles.has(tile_id):
		return DEFAULT
	var art := art_of(content, tile_id)
	if not art.is_empty() and art[1] > 0.0:
		return art[0]
	return guessed(content, tile_id)


## [average colour, coverage] of the tile's sprite, or [] when it has none to read.
static func art_of(content: GameData, tile_id: int) -> Array:
	if content != _content:
		_content = content
		_art.clear()
	if _art.has(tile_id):
		return _art[tile_id]
	var image: Variant = TileFeather.cell_image(content, tile_id) if content != null else null
	var found := average(image) if image != null else []
	# Before the sheets load there is no art yet; only a settled answer is kept.
	if content != null and content.ready:
		_art[tile_id] = found
	return found


## The alpha-weighted average of an image's pixels, and how much of it they cover.
static func average(image: Image) -> Array:
	var red := 0.0
	var green := 0.0
	var blue := 0.0
	var weight := 0.0
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			red += pixel.r * pixel.a
			green += pixel.g * pixel.a
			blue += pixel.b * pixel.a
			weight += pixel.a
	var area := float(image.get_width() * image.get_height())
	if weight <= 0.0 or area <= 0.0:
		return [VOID, 0.0]
	return [Color(red / weight, green / weight, blue / weight), weight / area]


## A tile with no art to read: by its flags, then its name.
static func guessed(content: GameData, tile_id: int) -> Color:
	if int(content.tile_data(tile_id).get("damaging", 0)) != 0:
		return LAVA
	if content.tile_is_liquid(tile_id):
		return LAVA if content.tile_is_lava(tile_id) else WATER
	var name := content.tile_name(tile_id).to_lower()
	for entry in BY_NAME:
		for keyword in entry[0]:
			if name.contains(keyword):
				return entry[1]
	return hashed(tile_id)


## hsl((id * 37) % 60 + 20, 30%, 35%): a hue between orange and yellow at low
## saturation -- a dirt brown.
static func hashed(tile_id: int) -> Color:
	return from_hsl(float((tile_id * 37) % 60 + 20) / 360.0, 0.3, 0.35)


## Godot has HSV and CSS has HSL; the conversion between the two.
static func from_hsl(hue: float, saturation: float, lightness: float) -> Color:
	var value := lightness + saturation * minf(lightness, 1.0 - lightness)
	var hsv_saturation := 0.0 if value == 0.0 else 2.0 * (1.0 - lightness / value)
	return Color.from_hsv(hue, hsv_saturation, value)
