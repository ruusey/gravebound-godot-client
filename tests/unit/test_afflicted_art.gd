extends GutTest

## The iced and envenomed copies of a sprite (AfflictedArt).


func _art() -> Image:
	var art := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	art.fill_rect(Rect2i(1, 1, 6, 7), Color("884422"))
	return art


func test_the_stage_follows_the_stacks():
	assert_eq(AfflictedArt.look_of([], [], 0), Vector2i.ZERO)
	var last := 0
	for stacks in [1, 5, 8, 10]:
		var stage := AfflictedArt.look_of([51], [stacks], 0).x
		assert_gt(stage, last, "%d stacks of Freeze" % stacks)
		last = stage


func test_every_look_is_whole_pixels_and_shows():
	# The 2.5D view cuts sprites out by alpha, so a half-clear texel would vanish.
	var plain := AfflictedArt.bake(_art(), 2, Vector2i.ZERO)
	for look in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, AfflictedArt.GLINT_FRAMES), Vector2i(11, 0), Vector2i(13, 2)]:
		var baked := AfflictedArt.bake(_art(), 2, look)
		assert_eq(baked.get_size(), plain.get_size())
		assert_ne(baked.get_data(), plain.get_data(), str(look))
		for y in baked.get_height():
			for x in baked.get_width():
				if not baked.get_pixel(x, y).a in [0.0, 1.0]:
					fail_test("%s half clear at %d,%d" % [look, x, y])
					return


func test_a_glint_only_brightens_the_block():
	var block := AfflictedArt.bake(_art(), 2, Vector2i(4, AfflictedArt.GLINT_FRAMES))
	var shining := AfflictedArt.glint(block, 4)
	assert_ne(shining.get_data(), block.get_data())
	assert_eq(shining.get_used_rect(), block.get_used_rect())
