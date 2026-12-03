class_name ArcShieldBoards
extends Node

## The 2.5D view's arc shields, standing up: each raised shield is a curtain
## drawn by ArcShield.raised into a viewport of its own and shown on a sprite
## planted at the arc's middle, facing the camera like the props. Its width is
## the arc as the camera sees it, so a shield seen edge-on is a sliver.

const MAX_BOARDS := 6
## Canvas px per world px.
const SCALE := 2.0
## The curtain's top bows a little above RAISED_HEIGHT; this keeps it in frame.
const HEADROOM := 10.0
## The canvas's floor line sits this far above its bottom edge, as standing effects do.
const SINK := 8.0

var _sprite_root: Node3D
var _msaa := Viewport.MSAA_DISABLED
var _viewports: Array[SubViewport] = []
var _boards: Array[ArcShieldBoard] = []
var _sprites: Array[Sprite3D] = []


func setup(sprite_root: Node3D, msaa: Viewport.MSAA) -> void:
	_sprite_root = sprite_root
	_msaa = msaa


## Stands every raised shield in `realm` up for a camera whose right, on the
## ground, is `camera_right`; hides the boards left over.
func update(realm: RealmState, camera_right: Vector2) -> void:
	var now := realm.abilities.now()
	var used := 0
	for shield: Dictionary in ArcShield.shown(realm):
		if used >= MAX_BOARDS:
			break
		_place(used, shield, camera_right, now)
		used += 1
	for i in range(used, _sprites.size()):
		if _sprites[i].visible:
			_sprites[i].visible = false
			_viewports[i].render_target_update_mode = SubViewport.UPDATE_DISABLED


func _place(index: int, shield: Dictionary, camera_right: Vector2, now: int) -> void:
	while _sprites.size() <= index:
		_add_board()
	var extent := ArcShield.across(shield["caster"], shield["middle"], shield["shape"], camera_right)
	var half_width := maxf(extent.x, extent.y) + 4.0
	var height := ArcShield.RAISED_HEIGHT + HEADROOM
	var px := Vector2i(ceili(half_width * 2.0 * SCALE), ceili((height + SINK) * SCALE))
	var viewport := _viewports[index]
	if viewport.size != px:
		viewport.size = px
	var board := _boards[index]
	board.extent = extent
	board.now = now
	board.transform = Transform2D(0.0, Vector2(SCALE, SCALE), 0.0, Vector2(half_width, height) * SCALE)
	board.queue_redraw()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var sprite := _sprites[index]
	var middle: Vector2 = shield["middle"]
	sprite.pixel_size = 1.0 / SCALE
	sprite.offset = Vector2(0.0, px.y * 0.5 - SINK * SCALE)
	sprite.position = Vector3(middle.x, 0.0, middle.y)
	sprite.visible = true


func _add_board() -> void:
	var viewport := SubViewport.new()
	viewport.transparent_bg = true
	viewport.msaa_2d = _msaa
	add_child(viewport)
	var board := ArcShieldBoard.new()
	viewport.add_child(board)
	var sprite := Sprite3D.new()
	sprite.texture = viewport.get_texture()
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.shaded = false
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.render_priority = 1
	_sprite_root.add_child(sprite)
	_viewports.append(viewport)
	_boards.append(board)
	_sprites.append(sprite)
