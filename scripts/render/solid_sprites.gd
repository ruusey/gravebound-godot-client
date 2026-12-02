class_name SolidSprites
extends RefCounted

## The 2.5D view's fixed-facing props (tiles.json and loot-containers.json
## `fixedFacing`): a chair, a shelf, a chest. A camera-facing billboard turns to
## follow the orbit, which suits a tree or a rock -- round, the same from every side
## -- but makes a chair or a chest swing round with the screen. These are the art
## extruded into a solid that stays put in the world instead, its front to the
## south, where the camera sits at no orbit, so at no orbit it looks as it did and
## turning the camera walks round it.
##
## The front and back are the art on one quad each, alpha-cut (the back is the art
## mirrored, as a stencil seen from behind). Every edge between a solid texel and a
## clear one is a strip the solid's depth long in that texel's own colour, so the
## sides read as the art's rim carried back. The front and back carry the flat
## view's outline ring (OutlinedTextures, grounded); the sides do not, or every side
## would be the ring's dark.
##
## A mesh is built once per texture and size and shared by every prop drawing it.
## Its origin is the art's bottom centre on the ground, its front facing +z.

const ALPHA_SOLID := OutlinedTextures.ALPHA_SOLID
## Beyond this many meshes the cache starts over, so it can't grow without end.
const MAX_ENTRIES := 512

var _outlines: OutlinedTextures
var _meshes := {}   # [texture id, height, depth, outlined] -> ArrayMesh or null


func _init(outlines: OutlinedTextures) -> void:
	_outlines = outlines


## The solid for `texture` drawn `height` world units tall and `depth` deep, or null
## when its pixels can't be read.
func mesh(texture: Texture2D, height: float, depth: float, outlined := true) -> ArrayMesh:
	var key := [texture.get_instance_id(), height, depth, outlined]
	if _meshes.has(key):
		return _meshes[key]
	if _meshes.size() >= MAX_ENTRIES:
		_meshes.clear()
	var art := _outlines.image_of(texture)
	var built: ArrayMesh = null
	if art != null and art.get_height() > 0:
		built = build(art, height / float(art.get_height()), depth, outlined)
	_meshes[key] = built
	return built


## The solid of `art` with each texel `texel` world units square, `depth` deep.
static func build(art: Image, texel: float, depth: float, outlined := true) -> ArrayMesh:
	var w := art.get_width()
	var h := art.get_height()
	var scale := OutlinedTextures.scale_for(texel) if outlined else 1
	var pad := OutlinedTextures.PAD if outlined else 0
	var skin := OutlinedTextures.bake(art, scale, true) if outlined else art
	var skin_size := Vector2(skin.get_width(), skin.get_height())
	var unit := texel / float(scale)
	var half_w := w * texel * 0.5
	var z := depth * 0.5
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Front and back: the whole skin, ring and padding included.
	var left := -half_w - pad * unit
	var right := half_w + pad * unit
	var top := h * texel + pad * unit
	var bottom := -pad * unit
	_quad(builder, Vector3.BACK, [Vector3(left, top, z), Vector3(right, top, z),
		Vector3(right, bottom, z), Vector3(left, bottom, z)],
		[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	_quad(builder, Vector3.FORWARD, [Vector3(right, top, -z), Vector3(left, top, -z),
		Vector3(left, bottom, -z), Vector3(right, bottom, -z)],
		[Vector2(1, 0), Vector2(0, 0), Vector2(0, 1), Vector2(1, 1)])
	var solid := func(x: int, y: int) -> bool:
		return x >= 0 and y >= 0 and x < w and y < h and art.get_pixel(x, y).a > ALPHA_SOLID
	for y in h:
		for x in w:
			if not solid.call(x, y):
				continue
			var x0 := -half_w + x * texel
			var x1 := x0 + texel
			var y1 := (h - y) * texel
			var y0 := y1 - texel
			# Every corner samples this texel's centre in the skin, so the strip is its colour.
			var uv := (Vector2(pad, pad) + (Vector2(x, y) + Vector2(0.5, 0.5)) * scale) / skin_size
			var flat := [uv, uv, uv, uv]
			if not solid.call(x, y - 1):
				_quad(builder, Vector3.UP, [Vector3(x0, y1, -z), Vector3(x1, y1, -z),
					Vector3(x1, y1, z), Vector3(x0, y1, z)], flat)
			if not solid.call(x, y + 1):
				_quad(builder, Vector3.DOWN, [Vector3(x0, y0, z), Vector3(x1, y0, z),
					Vector3(x1, y0, -z), Vector3(x0, y0, -z)], flat)
			if not solid.call(x + 1, y):
				_quad(builder, Vector3.RIGHT, [Vector3(x1, y1, z), Vector3(x1, y1, -z),
					Vector3(x1, y0, -z), Vector3(x1, y0, z)], flat)
			if not solid.call(x - 1, y):
				_quad(builder, Vector3.LEFT, [Vector3(x0, y1, -z), Vector3(x0, y1, z),
					Vector3(x0, y0, z), Vector3(x0, y0, -z)], flat)
	var built := builder.commit()
	built.surface_set_material(0, _material(skin))
	return built


## A quad from its corners clockwise as seen from outside (top-left first), all
## facing `normal`.
static func _quad(builder: SurfaceTool, normal: Vector3, corners: Array, uvs: Array) -> void:
	for i in [0, 1, 2, 0, 2, 3]:
		builder.set_normal(normal)
		builder.set_uv(uvs[i])
		builder.add_vertex(corners[i])


## Lit like the walls, alpha-cut so the art's clear texels let the world through.
static func _material(skin: Image) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(skin)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = ALPHA_SOLID
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	return material
