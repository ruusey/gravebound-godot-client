class_name AuraPreview
extends Control

## A live look at an Aura (a cosmetic effect; not a status effect): the wearer walks in place
## with the effect drawn round them, under and over the body as in the world, while the ground
## scrolls so trails stream away. Used by the Wardrobe and the Fame Store.

const ZOOM := 2.0
## How fast the ground scrolls past, in world px a second.
const WALK_SCROLL := Vector2(-36.0, 0.0)

var effects := CosmeticEffects.new()
var effect_ids: Array = []
## The body drawn in the middle; null draws the effect alone.
var body: Texture2D
## When set, called with the preview's clock for each frame's body, so the wearer walks.
var body_frames: Callable
## How much bigger than a player in the world the body is drawn; above 1 is a close-up.
var body_scale := 1.0


func setup(content: GameData, ids: Array) -> void:
	effects.content = content
	effect_ids = ids
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	effects.preview(delta, effect_ids, _centre(), GameConstants.PLAYER_SIZE, WALK_SCROLL)
	if body_frames.is_valid():
		body = body_frames.call(effects.time)
	queue_redraw()


func _centre() -> Vector2:
	return size / ZOOM * 0.5


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0a0c10"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(ZOOM, ZOOM))
	var view := Rect2(Vector2.ZERO, size / ZOOM)
	effects.draw(self, true, view)
	if body != null:
		# A wide frame (a side swing) reaches out to the right; the body steps left a sixth of
		# itself so the weapon, about a third of a cell past it, stays in view.
		var side := float(GameConstants.PLAYER_SIZE) * body_scale
		var width := side * float(body.get_width()) / maxf(1.0, float(body.get_height()))
		var corner := _centre() - Vector2(side, side) * 0.5
		if width > side:
			corner.x -= side / 6.0
		draw_texture_rect(body, Rect2(corner, Vector2(width, side)), false)
	effects.draw(self, false, view)
