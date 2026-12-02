extends GutTest

## Fixed-facing props: the art extruded into a solid that stays put, front south.


## A `w` x `h` image, solid where `filled` says.
static func _art(w: int, h: int, filled: Array) -> Image:
	var image := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for cell: Vector2i in filled:
		image.set_pixelv(cell, Color(0.8, 0.4, 0.1))
	return image


static func _faces(mesh: ArrayMesh) -> Dictionary:
	var arrays := mesh.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var counts := {}
	# Read back from the packed vertex format, so only near the axis.
	for i in range(0, normals.size(), 6):
		var axis := normals[i].round()
		counts[axis] = int(counts.get(axis, 0)) + 1
	return counts


func test_a_single_texel_is_a_box_with_the_art_on_front_and_back():
	var mesh := SolidSprites.build(_art(1, 1, [Vector2i.ZERO]), 4.0, 10.0, false)
	var faces := _faces(mesh)
	assert_eq(faces.get(Vector3.BACK), 1, "the front, facing south")
	assert_eq(faces.get(Vector3.FORWARD), 1, "the back")
	for side in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT]:
		assert_eq(faces.get(side), 1, "one strip on each open edge")
	var bounds := mesh.get_aabb()
	assert_almost_eq(bounds.position, Vector3(-2.0, 0.0, -5.0), Vector3.ONE * 0.001, "stands on the floor, centred")
	assert_almost_eq(bounds.size, Vector3(4.0, 4.0, 10.0), Vector3.ONE * 0.001, "a texel square, the depth deep")


func test_only_edges_open_to_a_clear_texel_get_a_strip():
	# An L: three texels, the corner top-right clear.
	var mesh := SolidSprites.build(_art(2, 2, [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]), 1.0, 2.0, false)
	var faces := _faces(mesh)
	assert_eq(faces.get(Vector3.UP), 2, "the L's two tops")
	assert_eq(faces.get(Vector3.DOWN), 2)
	assert_eq(faces.get(Vector3.LEFT), 2)
	assert_eq(faces.get(Vector3.RIGHT), 2, "the arm's end and the upright's side by the gap")


func test_an_edge_strip_is_the_colour_of_its_texel():
	var art := _art(2, 1, [Vector2i(0, 0)])
	var mesh := SolidSprites.build(art, 1.0, 1.0, false)
	var arrays := mesh.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var strips := 0
	for i in normals.size():
		if normals[i].round() == Vector3.UP:
			strips += 1
			assert_almost_eq(uvs[i], Vector2(0.25, 0.5), Vector2.ONE * 0.001, "the solid texel's centre")
	assert_eq(strips, 6, "one strip on top")


func test_the_outlined_front_reaches_past_the_art_by_its_ring():
	var mesh := SolidSprites.build(_art(4, 4, [Vector2i(1, 1), Vector2i(2, 2)]), 8.0, 4.0, true)
	var bounds := mesh.get_aabb()
	var ring := float(OutlinedTextures.PAD) * SpriteOutline.OFFSET
	assert_almost_eq(bounds.size.x, 32.0 + ring * 2.0, 0.001)
	var material: StandardMaterial3D = mesh.surface_get_material(0)
	assert_eq(material.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, "clear texels let the world through")


func test_a_texture_is_built_once_and_shared():
	var solids := SolidSprites.new(OutlinedTextures.new())
	var texture := ImageTexture.create_from_image(_art(2, 2, [Vector2i(0, 0)]))
	var first := solids.mesh(texture, 32.0, 32.0)
	assert_not_null(first)
	assert_same(solids.mesh(texture, 32.0, 32.0), first)
	assert_ne(solids.mesh(texture, 32.0, 8.0), first, "a different depth is a different solid")


func test_tiles_and_chests_say_whether_they_keep_facing_south():
	var content := GameData.new()
	await content.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	assert_false(content.tile_fixed_facing(9), "billboards by default")
	assert_eq(content.tile_solid_depth(9), float(GameConstants.TILE_SIZE), "a whole cell deep by default")
	content.library.tiles[9]["fixedFacing"] = true
	content.library.tiles[9]["solidDepth"] = 6
	assert_true(content.tile_fixed_facing(9))
	assert_eq(content.tile_solid_depth(9), 6.0)
	assert_false(LootArt.fixed_facing(content, 0, false))
	content.library.loot_containers[-1]["fixedFacing"] = true
	assert_true(LootArt.fixed_facing(content, -1, true))
	assert_eq(LootArt.solid_depth(content, -1, true), 0.0, "as deep as it is wide")
