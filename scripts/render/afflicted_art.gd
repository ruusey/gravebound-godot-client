class_name AfflictedArt
extends RefCounted

## A body's own frame redrawn with what is building up on it: Freeze (Frost Gem)
## and poison (Venom Gem).
##
## Freeze grows with its stacks: rime along the feet and edges, then ice climbing the
## body, then crystals standing out from it, and at FROZEN_STACKS the whole body shut
## in a block of ice that glints until something shatters it. Venom shows from
## VENOM_STACKS up: ooze running down from the top edges, dripping further the more
## there is.
##
## Each look is baked into a copy of the frame once and kept, so it follows every
## animation frame, sorts and outlines as the body does, and draws in both views for
## the cost of the plain sprite. A copy has MARGIN clear texels round the art for
## what stands out from it; `dress` says how many world px that is.

const FREEZE := 51
const POISONED := 17
const FROZEN_STACKS := 10
## Stacks each venom stage starts at. Under the first a body only takes the green wash.
const VENOM_STACKS := [8, 30, 70]
const MARGIN := 5
## World px a baked texel spans, or the art's own when that is finer.
const TEXEL := 2.0
const MAX_SCALE := 4
## Art already this tall is painted at its own size: a big boss at twice it takes too long to bake.
const FINE_ART := 24
const GLINT_FRAMES := 8
const GLINT_MS := 90
## The block rests this many glint frames between sweeps.
const GLINT_REST := 10
const DRIP_FRAMES := 5
const DRIP_MS := 150
const MAX_ENTRIES := 1024
## Time dress may spend baking in one frame; what is left waits, undressed.
const FRAME_BUDGET_USEC := 2500
## How much of the status wash is left on a body whose art already shows it.
const WASH := 0.35

const ICE := [Color("f4fdff"), Color("bfeaff"), Color("7cc6f5"), Color("3f86d6"), Color("23509c")]
const OOZE := [Color("ecff9a"), Color("a6ef3a"), Color("5fbf22"), Color("2f7a1c")]

var _baked := {}
var _sheets := OutlinedTextures.new()
var _blocks := {}   # a baked block -> its Image, for its glints
var _spent_usec := 0
var _frame := -1


## Redraws queue entry `item` for the statuses on it, or leaves it alone.
func dress(item: Dictionary, effects: Array, stacks: Array, now_ms: int) -> void:
	if effects.is_empty() or item["texture"] == null:
		return
	var look := look_of(effects, stacks, now_ms)
	if look.x == 0:
		return
	var texture: Texture2D = item["texture"]
	var texel: float = item["draw"].y / float(texture.get_height())
	var scale := scale_for(texture.get_height(), texel)
	var dressed := _of_soon(texture, scale, look)
	if dressed == null:
		return
	var margin := texel / scale * MARGIN
	item["texture"] = dressed
	item["draw"] += Vector2.ONE * margin * 2.0
	item["grow"] = float(item.get("grow", 0.0)) + margin * 2.0
	item["margin"] = margin
	item["modulate"] = Color.WHITE.lerp(item["modulate"], WASH)


## How many times to scale art `rows` tall whose texels span `texel` world px.
static func scale_for(rows: int, texel: float) -> int:
	return 1 if rows >= FINE_ART else clampi(roundi(texel / TEXEL), 1, MAX_SCALE)


## (stage, animation frame): 1-4 for Freeze, 11-13 for venom, 0 for neither. Ice covers venom.
static func look_of(effects: Array, stacks: Array, now_ms: int) -> Vector2i:
	var freeze := _stacks(effects, stacks, FREEZE)
	if freeze >= FROZEN_STACKS:
		return Vector2i(4, mini(now_ms / GLINT_MS % (GLINT_FRAMES + GLINT_REST), GLINT_FRAMES))
	if freeze > 0:
		return Vector2i(1 + (freeze - 1) / 3, 0)
	var venom := _stacks(effects, stacks, POISONED)
	for stage in range(VENOM_STACKS.size(), 0, -1):
		if venom >= VENOM_STACKS[stage - 1]:
			return Vector2i(10 + stage, now_ms / DRIP_MS % DRIP_FRAMES)
	return Vector2i.ZERO


static func _stacks(effects: Array, stacks: Array, status: int) -> int:
	for i in effects.size():
		if int(effects[i]) == status:
			return int(stacks[i]) if i < stacks.size() else 1
	return 0


func _of_soon(texture: Texture2D, scale: int, look: Vector2i) -> Texture2D:
	var key := [texture.get_instance_id(), scale, look]
	var hit: Texture2D = _baked.get(key)
	if hit != null:
		return hit
	if _frame != Engine.get_process_frames():
		_frame = Engine.get_process_frames()
		_spent_usec = 0
	if _spent_usec >= FRAME_BUDGET_USEC:
		# An animation holds its first frame rather than blink off.
		return _baked.get([texture.get_instance_id(), scale, Vector2i(look.x, 0)])
	var started := Time.get_ticks_usec()
	if _baked.size() >= MAX_ENTRIES:
		_baked.clear()
		_blocks.clear()
	var image: Image
	if look.x == 4 and look.y < GLINT_FRAMES:
		# A glint is the plain block with a band drawn over it.
		var block := _of_soon(texture, scale, Vector2i(4, GLINT_FRAMES))
		if block == null:
			return null
		image = glint(_blocks[block], look.y)
	else:
		var art := _sheets.image_of(texture)
		if art == null:
			return null
		image = bake(art, scale, look)
	var baked := ImageTexture.create_from_image(image)
	if look.x == 4 and look.y == GLINT_FRAMES:
		_blocks[baked] = image
	_baked[key] = baked
	_spent_usec += Time.get_ticks_usec() - started
	return baked


## `art` scaled up, MARGIN wider on every side, with `look` painted on.
static func bake(art: Image, scale: int, look: Vector2i) -> Image:
	var big: Image = art.duplicate()
	if scale > 1:
		big.resize(art.get_width() * scale, art.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var out := Image.create_empty(big.get_width() + MARGIN * 2, big.get_height() + MARGIN * 2, false, Image.FORMAT_RGBA8)
	out.blit_rect(big, Rect2i(Vector2i.ZERO, big.get_size()), Vector2i(MARGIN, MARGIN))
	var body := out.get_used_rect()
	if body.size == Vector2i.ZERO:
		return out
	if look.x == 4:
		_block(out, body)
	elif look.x < 10:
		_ice(out, body, look.x)
	else:
		_venom(out, body, look.x - 10, look.y)
	return out


static func _solid(image: Image, x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < image.get_width() and y < image.get_height() and image.get_pixel(x, y).a > 0.5


## A repeatable 0..1 roll for a texel.
static func _roll(x: int, y: int) -> float:
	return float(absi(hash(Vector2i(x, y))) % 1000) / 1000.0


## Rime (1), ice climbing the body (2) and crystals standing out from it (3).
static func _ice(out: Image, body: Rect2i, stage: int) -> void:
	var source: Image = out.duplicate()
	var climbed: float = [0.0, 0.3, 0.6, 0.85][stage]
	var chill: float = [0.0, 0.22, 0.38, 0.5][stage]
	var foot := body.end.y
	for y in range(body.position.y, foot):
		var height := float(foot - y) / body.size.y
		for x in range(body.position.x, body.end.x):
			if not _solid(source, x, y):
				continue
			var own := source.get_pixel(x, y)
			var light := own.get_luminance()
			var colour := own.lerp(ICE[2].lerp(ICE[1], light), chill)
			# The ice's top runs in jagged teeth, two texels wide.
			var line := climbed + (_roll(x / 2, 7) - 0.5) * 0.3
			if height <= line:
				colour = own.lerp(ICE[3].lerp(ICE[1], clampf(light * 1.3 + 0.15, 0.0, 1.0)), 0.72)
				if _roll(x, y + 97) < 0.06:
					colour = ICE[1]
				if height > line - 1.6 / body.size.y:
					colour = ICE[0]
			# Rime settles on every edge open to the sky.
			if not _solid(source, x, y - 1) and _roll(x, y) < 0.35 + 0.2 * stage:
				colour = ICE[0]
			colour.a = 1.0
			out.set_pixel(x, y, colour)
	# Crystals grow from the ground against the body, then out of its sides.
	var spikes: int = [0, 2, 4, 7][stage]
	for i in spikes:
		var side := -1 if i % 2 == 0 else 1
		var along := _roll(i, 31)
		var base := Vector2i(roundi(body.get_center().x + side * body.size.x * (0.18 + 0.36 * along)), foot - 1)
		var tall := roundi(body.size.y * (0.14 + 0.07 * stage) * (0.7 + 0.6 * _roll(i, 53)))
		if stage == 3 and i >= 4:
			base.y -= roundi(body.size.y * (0.25 + 0.3 * along))
			base.x = roundi(body.get_center().x + side * body.size.x * 0.42)
			tall = roundi(tall * 0.8)
			# In to the body: nothing hangs in the air.
			while base.x != body.get_center().x and not _solid(source, base.x, base.y):
				base.x -= signi(base.x - body.get_center().x)
		_crystal(out, base, maxi(3, tall), side * (0.25 + 0.3 * _roll(i, 71)))


## One ice crystal standing on `base`, `tall` texels high, leaning `lean` across per up:
## dark on one face, light on the other, white at the tip.
static func _crystal(out: Image, base: Vector2i, tall: int, lean: float) -> void:
	var half := maxf(1.0, tall * 0.2)
	for up in tall:
		var t := float(up) / tall
		var width := half * (1.0 if t < 0.35 else 1.0 - (t - 0.35) / 0.65)
		var middle := base.x + lean * up
		for x in range(floori(middle - width), ceili(middle + width) + 1):
			var off := x - middle
			if absf(off) > width + 0.3:
				continue
			var colour: Color = ICE[1] if off < -0.4 else (ICE[2] if off < 0.6 else ICE[3])
			if up >= tall - 2:
				colour = ICE[0]
			_put(out, x, base.y - up, colour)


## A copy of a baked `block` with a bright band at step `frame` of its sweep across it.
static func glint(block: Image, frame: int) -> Image:
	var out: Image = block.duplicate()
	var area := out.get_used_rect()
	var sweep := -0.1 + 1.6 * float(frame) / GLINT_FRAMES
	for up in area.size.y:
		var middle := (sweep - float(up) / area.size.y * 0.5) * area.size.x
		var half := maxf(1.0, area.size.x * 0.08)
		for left in range(maxi(0, floori(middle - half)), mini(area.size.x, ceili(middle + half) + 1)):
			var at := area.position + Vector2i(left, up)
			var colour := out.get_pixelv(at)
			if colour.a > 0.5:
				out.set_pixelv(at, colour.lerp(Color.WHITE, 0.85 if absf(left - middle) < half * 0.5 else 0.45))
	return out


## The body shut in a block of ice: bevelled, faceted and cracked.
static func _block(out: Image, body: Rect2i) -> void:
	var source: Image = out.duplicate()
	var block := body.grow(MARGIN - 1)
	block.end.y = mini(block.end.y, body.end.y + 2)
	var cut := maxi(2, mini(block.size.x, block.size.y) / 6)
	for y in range(block.position.y, block.end.y):
		for x in range(block.position.x, block.end.x):
			var left := x - block.position.x
			var right := block.end.x - 1 - x
			var up := y - block.position.y
			var down := block.end.y - 1 - y
			# Clipped corners, uneven so the block looks hewn rather than drawn.
			var corner := mini(left + up - cut, mini(right + up - cut - 1, mini(left + down - cut + 2, right + down - cut + 2)))
			if corner < 0:
				continue
			var edge := mini(corner, mini(mini(left, right), mini(up, down)))
			var u := float(left) / block.size.x
			var v := float(up) / block.size.y
			var facet := u * 0.9 + v * 0.55
			var ice: Color = ICE[1] if facet < 0.42 else (ICE[2] if facet < 0.95 else ICE[3])
			var colour := ice
			if _solid(source, x, y):
				colour = source.get_pixel(x, y).lerp(ice, 0.5)
			elif _solid(source, x - 1, y) or _solid(source, x + 1, y) or _solid(source, x, y - 1) or _solid(source, x, y + 1):
				colour = ice.lerp(ICE[4], 0.45)
			if edge == 0:
				colour = ICE[4] if right <= left and up > down or down == 0 else ICE[3]
				if up <= down and left <= right or up == 0:
					colour = ICE[1]
			elif edge == 1 and (up <= down or left < right) and left + up < block.size.x:
				colour = ICE[0]
			colour.a = 1.0
			out.set_pixel(x, y, colour)
	_cracks(out, block)


## Fine white cracks run in from the block's edges: it is ready to break.
static func _cracks(out: Image, block: Rect2i) -> void:
	for i in 3:
		var at: Vector2 = Vector2(block.position) + Vector2(block.size) * [Vector2(0.72, 0.1), Vector2(0.08, 0.62), Vector2(0.9, 0.7)][i]
		var heading: float = [1.9, 0.35, 3.6][i]
		for step in maxi(4, block.size.y / 3):
			var spot := Vector2i(at)
			if _solid(out, spot.x, spot.y):
				out.set_pixelv(spot, ICE[0])
				if _solid(out, spot.x + 1, spot.y) and step % 2 == 0:
					out.set_pixel(spot.x + 1, spot.y, ICE[3])
			at += Vector2.from_angle(heading + (_roll(i, step / 2) - 0.5) * 1.8)


## Ooze over the top edges, running down in drips that swell and fall, and bubbles
## rising through it.
static func _venom(out: Image, body: Rect2i, stage: int, frame: int) -> void:
	var source: Image = out.duplicate()
	var soaked: float = [0.0, 0.1, 0.2, 0.32][stage]
	var span := maxi(2, body.size.x / 9)
	for x in range(body.position.x, body.end.x):
		var top := body.position.y
		while top < body.end.y and not _solid(source, x, top):
			top += 1
		if top >= body.end.y:
			continue
		# A drip is `span` texels wide with a rounded end; each runs on its own beat.
		var drip := (x - body.position.x) / span
		var across := (x - body.position.x) % span
		var beat := _roll(drip, 3) + float(frame) / DRIP_FRAMES
		var fall := beat - floorf(beat)
		var run := body.size.y * soaked * (0.4 + 0.6 * _roll(drip, 5))
		if _roll(drip, 11) < 0.3 + 0.15 * stage:
			run += body.size.y * (0.12 + 0.06 * stage) * (0.6 + 0.8 * fall)
		if span > 2 and (across == 0 or across == span - 1):
			run -= 1.0
		for y in range(top, body.end.y):
			if not _solid(source, x, y):
				continue
			var depth := y - top
			var own := source.get_pixel(x, y)
			var colour := own.lerp(OOZE[2], 0.14 + 0.1 * stage)
			if depth <= run:
				colour = own.lerp(OOZE[1] if across < span - 1 else OOZE[2], 0.9)
				if depth == 0 or across == 0 and depth > run - 2.5:
					colour = OOZE[0]
			elif depth <= run + 1.0:
				colour = own.lerp(OOZE[3], 0.8)
			colour.a = 1.0
			out.set_pixel(x, y, colour)
		# A drop falls clear off the feet.
		if across == 0 and _roll(drip, 19) < 0.1 + 0.12 * stage and _solid(source, x, body.end.y - 1):
			_put(out, x, body.end.y - 1 + int(fall * MARGIN), OOZE[1])
	for i in stage * 2:
		var life := _roll(i, 41) + float(frame) / DRIP_FRAMES
		life -= floorf(life)
		var at := Vector2i(body.position.x + roundi(_roll(i, 43) * (body.size.x - 1)),
			roundi(lerpf(body.end.y - 3, body.position.y - 3, life * 0.6 + _roll(i, 47) * 0.4)))
		_put(out, at.x, at.y, OOZE[0])
		if life > 0.35 and life < 0.85:
			for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				_put(out, at.x + side.x, at.y + side.y, OOZE[1] if side.x + side.y < 0 else OOZE[3])


static func _put(out: Image, x: int, y: int, colour: Color) -> void:
	if x >= 0 and y >= 0 and x < out.get_width() and y < out.get_height():
		out.set_pixel(x, y, colour)
