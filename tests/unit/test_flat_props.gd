extends GutTest

## In the 2.5D view a prop whose art never reaches the ground lies flat on the
## floor instead of floating on a billboard.

const ANVIL := 9
const WALL := 2
const FORGE := 300

var content: GameData


func before_each():
	content = GameData.new()
	await content.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))


## An 8x8 sprite with `bottom` opaque pixels on its last row and a blob above.
static func _sprite(bottom: int) -> Image:
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(2, 2, 4, 3), Color.WHITE)
	for x in bottom:
		image.set_pixel(x, 7, Color(1, 1, 1, 0.2))
	return image


## Gives the anvil this art instead of its own.
func _draw_anvil_as(image: Image) -> void:
	var atlas := AtlasTexture.new()
	atlas.atlas = ImageTexture.create_from_image(image)
	atlas.region = Rect2(0, 0, 8, 8)
	content._tex_by_id[ANVIL] = atlas


func test_only_an_empty_bottom_row_lies_flat():
	assert_true(FlatProps.bottom_row_empty(_sprite(0)), "shells, algae: nothing touches the ground")
	assert_false(FlatProps.bottom_row_empty(_sprite(1)), "a one-pixel trunk or stem still stands on it")
	assert_false(FlatProps.bottom_row_empty(_sprite(8)))


func test_a_prop_whose_art_floats_lies_flat_and_one_on_the_ground_stands():
	assert_false(FlatProps.lies_flat(content, ANVIL), "its art fills the bottom row")
	content = GameData.new()
	await content.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	_draw_anvil_as(_sprite(0))
	assert_true(FlatProps.lies_flat(content, ANVIL))


func test_floor_on_the_collision_layer_lies_flat_unless_it_blocks():
	var full := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	full.fill(Color.WHITE)
	_draw_anvil_as(full)
	content.library.tiles[ANVIL]["data"]["hasCollision"] = 1
	assert_false(FlatProps.lies_flat(content, ANVIL), "a solid block you bump into stands")
	FlatProps._content = null
	content.library.tiles[ANVIL]["data"]["hasCollision"] = 0
	assert_true(FlatProps.lies_flat(content, ANVIL), "a pit or a pool is floor")


func test_walls_and_labelled_tiles_always_stand():
	assert_false(FlatProps.lies_flat(content, WALL), "a wall is a box")
	assert_false(FlatProps.lies_flat(content, FORGE), "the forge's caption has to be seen")
	_draw_anvil_as(_sprite(0))
	content.library.tiles[ANVIL]["label"] = "Old Anvil"
	assert_false(FlatProps.lies_flat(content, ANVIL), "a label stands it up whatever its art")


func test_the_view_stands_no_billboard_for_a_flat_prop_and_the_floor_paints_it():
	_draw_anvil_as(_sprite(0))
	var state := RealmState.new(content, func() -> int: return 0)
	state.apply_packet("LoadMapPacket", {"realmId": 1, "tiles": [
		WireHelper.tile(ANVIL, GameConstants.COLLISION_LAYER, 3, 4),
		WireHelper.tile(FORGE, GameConstants.COLLISION_LAYER, 6, 4)]})
	var view := WorldView3D.new()
	view.setup(state, content)
	add_child_autofree(view)
	view._update_map(Vector2.ZERO)
	var standing: Array = []
	for chunk: Node3D in view._chunks.values():
		standing.append_array(chunk.get_children().filter(func(node: Node) -> bool: return node is Sprite3D))
	assert_eq(standing.size(), 1, "only the forge stands")
	# The projected floor paints it instead; drawn for real, so any error shows.
	var log := ErrorLog.new()
	OS.add_logger(log)
	var floor := FloorPaint.new()
	floor.renderer = TileRenderer.new()
	floor.renderer.state = state
	floor.renderer.content = content
	floor.renderer.ground_only = true
	floor.cells = state.tiles.layers[GameConstants.COLLISION_LAYER]
	add_child_autofree(floor)
	await wait_process_frames(2)
	OS.remove_logger(log)
	assert_true(floor.painted)
	assert_eq(log.errors, [])
	floor.renderer.free()


## Runs the floor's flat-prop pass inside a real draw.
class FloorPaint extends Node2D:
	var renderer: TileRenderer
	var cells: Dictionary
	var painted := false

	func _draw() -> void:
		renderer._paint_flat_props(self, cells, Vector2i.ZERO, Vector2i(8, 8))
		painted = true
