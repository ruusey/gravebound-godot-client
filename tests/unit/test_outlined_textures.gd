extends GutTest

## The 2.5D view's baked sprite outline: the flat view's four-way dark ring, one
## world unit wide, round the art and (for a prop) not under it.


static func _art(w: int, h: int, solid: Array) -> Image:
	var image := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for at: Vector2i in solid:
		image.set_pixelv(at, Color.RED)
	return image


static func _dark(image: Image, x: int, y: int) -> bool:
	# Stored at 8 bits a channel, so near the tint rather than equal to it.
	var pixel := image.get_pixel(x, y)
	return pixel.r == 0.0 and pixel.g == 0.0 and absf(pixel.a - SpriteOutline.TINT.a) < 0.01


func test_a_pixel_is_ringed_on_its_four_sides_and_not_its_corners():
	var out := OutlinedTextures.bake(_art(1, 1, [Vector2i.ZERO]), 1)
	assert_eq(out.get_size(), Vector2i(3, 3), "a border of PAD all round")
	assert_eq(out.get_pixel(1, 1), Color.RED, "the art itself")
	for side in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(2, 1), Vector2i(1, 2)]:
		assert_true(_dark(out, side.x, side.y), str(side))
	for corner in [Vector2i(0, 0), Vector2i(2, 0), Vector2i(0, 2), Vector2i(2, 2)]:
		assert_eq(out.get_pixel(corner.x, corner.y).a, 0.0, str(corner))


func test_scaled_art_keeps_a_one_pixel_ring():
	var out := OutlinedTextures.bake(_art(2, 1, [Vector2i(0, 0)]), 3)
	assert_eq(out.get_size(), Vector2i(8, 5))
	assert_eq(out.get_pixel(1, 1), Color.RED)
	assert_eq(out.get_pixel(3, 3), Color.RED, "the art pixel fills its 3x3 block")
	assert_true(_dark(out, 4, 2), "the ring just right of the art")
	assert_eq(out.get_pixel(5, 2).a, 0.0, "and only one pixel of it")
	assert_true(_dark(out, 2, 0), "over the art")
	assert_true(_dark(out, 2, 4), "under the art")


func test_a_grounded_prop_has_no_ring_where_it_meets_the_ground():
	var out := OutlinedTextures.bake(_art(1, 2, [Vector2i(0, 0), Vector2i(0, 1)]), 1, true)
	assert_eq(out.get_pixel(1, 3).a, 0.0, "nothing under the foot")
	assert_true(_dark(out, 1, 0), "the top is ringed")
	assert_true(_dark(out, 0, 2), "the sides are ringed down to the ground")


func test_a_prop_ringed_in_mid_air_keeps_its_underside():
	# A canopy over a gap: the underside is in the air, not on the ground.
	var out := OutlinedTextures.bake(_art(1, 3, [Vector2i(0, 0), Vector2i(0, 2)]), 1, true)
	assert_true(_dark(out, 1, 2), "under the canopy")


func test_scale_makes_a_baked_pixel_one_world_unit():
	assert_eq(OutlinedTextures.scale_for(4.0), 4)
	assert_eq(OutlinedTextures.scale_for(0.5), 1, "never below the art's own pixels")


func test_one_texture_bakes_once():
	var cache := OutlinedTextures.new()
	var texture := ImageTexture.create_from_image(_art(2, 2, [Vector2i(0, 0)]))
	var first := cache.of(texture, 2)
	assert_same(cache.of(texture, 2), first)
	assert_eq(first.get_size(), Vector2(6, 6))


func test_art_past_the_frames_bake_budget_shows_bare_then_bakes_next_frame():
	var cache := OutlinedTextures.new()
	var texture := ImageTexture.create_from_image(_art(2, 2, [Vector2i(0, 0)]))
	cache._spent_usec = OutlinedTextures.FRAME_BUDGET_USEC
	assert_same(cache.of_soon(texture, 2), texture, "bare while the budget is spent")
	cache.new_frame()
	var baked := cache.of_soon(texture, 2)
	assert_ne(baked, texture, "baked on the next frame")
	cache._spent_usec = OutlinedTextures.FRAME_BUDGET_USEC
	assert_same(cache.of_soon(texture, 2), baked, "and kept once baked, budget or not")
