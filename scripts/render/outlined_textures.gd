class_name OutlinedTextures
extends RefCounted

## The 2.5D view's sprite outline: SpriteOutline's dark ring, baked into a copy of
## the texture once instead of stamped as offset copies every frame (a Sprite3D is
## one quad with one material, so it can't stamp copies of itself).
##
## The copy is the art scaled up `scale` times (nearest), so one of its pixels is
## one world unit -- SpriteOutline.OFFSET, the flat view's stroke width -- with a
## one-pixel ring of SpriteOutline.TINT where a transparent pixel borders an opaque
## one across a cardinal edge, as the flat view's four offset copies leave it. The
## ring needs room outside the art, so the copy is PAD pixels larger on every side.
##
## `grounded` leaves the ring off the row beneath the art: the edge a prop stands on.

const PAD := 1
## Beyond this many baked copies the cache starts over, so it can't grow without end.
const MAX_ENTRIES := 2048
const MAX_SCALE := 8
const ALPHA_SOLID := 0.5
## Time of_soon may spend baking in one frame: a big boss frame takes several ms.
const FRAME_BUDGET_USEC := 2000

var _baked := {}    # [texture id, scale, grounded] -> ImageTexture
var _sheets := {}   # atlas sheet id -> Image (read once; a sheet read is a GPU readback)
var _spent_usec := 0


## How many times to scale art whose texel spans `world_per_texel` units so one
## baked pixel is one world unit.
static func scale_for(world_per_texel: float) -> int:
	return clampi(roundi(world_per_texel / SpriteOutline.OFFSET), 1, MAX_SCALE)


## Starts a frame's baking budget for of_soon.
func new_frame() -> void:
	_spent_usec = 0


## Like `of`, but once this frame's budget is spent an unbaked texture comes back
## bare, to be baked on a later frame -- for art redrawn every frame.
func of_soon(texture: Texture2D, scale: int, grounded := false) -> Texture2D:
	var hit: Variant = _baked.get([texture.get_instance_id(), scale, grounded])
	if hit != null:
		return hit
	if _spent_usec >= FRAME_BUDGET_USEC:
		return texture
	var started := Time.get_ticks_usec()
	var baked := of(texture, scale, grounded)
	_spent_usec += Time.get_ticks_usec() - started
	return baked


## The outlined copy of `texture` at `scale`, baked on first use.
func of(texture: Texture2D, scale: int, grounded := false) -> Texture2D:
	var key := [texture.get_instance_id(), scale, grounded]
	var hit: Variant = _baked.get(key)
	if hit != null:
		return hit
	if _baked.size() >= MAX_ENTRIES:
		_baked.clear()
	var image := image_of(texture)
	var baked := ImageTexture.create_from_image(bake(image, scale, grounded)) if image != null else texture
	_baked[key] = baked
	return baked


## The art, the ring and the padding as an image (see the class note).
static func bake(art: Image, scale: int, grounded := false) -> Image:
	var w := art.get_width()
	var h := art.get_height()
	var big := art.duplicate()
	if scale > 1:
		big.resize(w * scale, h * scale, Image.INTERPOLATE_NEAREST)
	var out := Image.create_empty(w * scale + PAD * 2, h * scale + PAD * 2, false, Image.FORMAT_RGBA8)
	out.blit_rect(big, Rect2i(Vector2i.ZERO, big.get_size()), Vector2i(PAD, PAD))
	var width := out.get_width()
	var height := out.get_height()
	var solid := func(x: int, y: int) -> bool:
		return x >= 0 and y >= 0 and x < w and y < h and art.get_pixel(x, y).a > ALPHA_SOLID
	# Every clear art pixel, and the padding around the art as a ring of clear
	# pixels one baked pixel deep, gets a 1-pixel strip on each side it shares with
	# a solid pixel.
	for y in range(-1, h + 1):
		for x in range(-1, w + 1):
			if solid.call(x, y):
				continue
			var x0 := maxi(0, PAD + x * scale)
			var x1 := mini(width, PAD + (x + 1) * scale)
			var y0 := maxi(0, PAD + y * scale)
			var y1 := mini(height, PAD + (y + 1) * scale)
			if x1 <= x0 or y1 <= y0:
				continue
			if solid.call(x + 1, y):
				out.fill_rect(Rect2i(x1 - 1, y0, 1, y1 - y0), SpriteOutline.TINT)
			if solid.call(x - 1, y):
				out.fill_rect(Rect2i(x0, y0, 1, y1 - y0), SpriteOutline.TINT)
			if solid.call(x, y + 1):
				out.fill_rect(Rect2i(x0, y1 - 1, x1 - x0, 1), SpriteOutline.TINT)
			if solid.call(x, y - 1) and not (grounded and y == h):
				out.fill_rect(Rect2i(x0, y0, x1 - x0, 1), SpriteOutline.TINT)
	return out


## The texture's pixels as a readable RGBA8 image; an atlas sheet is read back once.
func image_of(texture: Texture2D) -> Image:
	var image: Image
	if texture is AtlasTexture:
		var atlas: AtlasTexture = texture
		if atlas.atlas == null:
			return null
		var id := atlas.atlas.get_instance_id()
		var sheet: Image = _sheets.get(id)
		if sheet == null:
			sheet = _readable(atlas.atlas.get_image())
			if sheet == null:
				return null
			_sheets[id] = sheet
		image = sheet.get_region(Rect2i(atlas.region))
	else:
		image = _readable(texture.get_image())
	return image


static func _readable(image: Image) -> Image:
	if image == null or image.is_empty():
		return null
	if image.is_compressed():
		image.decompress()
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	return image
