class_name AuraBoards
extends Node

## The 2.5D view's Auras, standing up: each wearer's Aura, all but what lies on the ground
## (that stays on the floor plane), is drawn as the flat view draws it into a viewport of its
## own and shown on a camera-facing board centred on the body. The board stands clear of the
## floor and skips every pixel a body covers (BodyStencil), so the Aura is always behind the
## bodies, at any pitch or zoom.

const MAX_BOARDS := 6
## World px from the body's centre to the board's edge: the widest standing ring and its width.
const REACH := 96.0
## Viewport px per world px.
const SCALE := 2.0

var _sprite_root: Node3D
var _msaa := Viewport.MSAA_DISABLED
var _viewports: Array[SubViewport] = []
var _canvases: Array[Board] = []
var _boards: Array[MeshInstance3D] = []
## Where the wearers of the boards shown stand.
var _shown := PackedVector2Array()
var drawn := 0


## Draws one wearer's standing Aura round the viewport's middle.
class Board extends Node2D:
	var effects: CosmeticEffects
	var wearer := 0
	var floor_turn := Transform2D.IDENTITY
	var drawn := 0

	func _draw() -> void:
		var centre: Vector2 = effects.players[wearer]["centre"]
		var view := Rect2(centre - Vector2.ONE * AuraBoards.REACH, Vector2.ONE * AuraBoards.REACH * 2.0)
		drawn = effects.draw_standing(self, wearer, view, floor_turn)


func setup(sprite_root: Node3D, msaa: Viewport.MSAA) -> void:
	_sprite_root = sprite_root
	_msaa = msaa


## Stands a board up for each wearer in `order` (nearest first) that `effects` still tracks.
## `stand` takes a board's ground point and world height and returns [centre, scale]: where
## it goes to be seen centred on that point without sinking into the floor, and how much to
## scale it to keep its size on screen. `floor_turn` turns a floor offset into a screen one.
func update(effects: CosmeticEffects, order: Array, stand: Callable, floor_turn: Transform2D) -> void:
	var used := 0
	drawn = 0
	_shown.clear()
	for id in order:
		if used >= MAX_BOARDS:
			break
		if not effects.players.has(id):
			continue
		_place(used, effects, id, stand, floor_turn)
		_shown.append(effects.players[id]["centre"])
		drawn += _canvases[used].drawn
		used += 1
	for i in range(used, _boards.size()):
		if _boards[i].visible:
			_boards[i].visible = false
			_viewports[i].render_target_update_mode = SubViewport.UPDATE_DISABLED


## Whether a body `height` tall standing at `at` can show over a board: on screen, a point on
## the floor is never further from the wearer than it is on the ground.
func covers(at: Vector2, height: float) -> bool:
	for centre in _shown:
		if centre.distance_to(at) < REACH + height:
			return true
	return false


func _place(index: int, effects: CosmeticEffects, id: int, stand: Callable, floor_turn: Transform2D) -> void:
	while _boards.size() <= index:
		_add_board()
	var centre: Vector2 = effects.players[id]["centre"]
	var canvas := _canvases[index]
	canvas.effects = effects
	canvas.wearer = id
	canvas.floor_turn = floor_turn
	canvas.transform = Transform2D(0.0, Vector2(SCALE, SCALE), 0.0, (Vector2(REACH, REACH) - centre) * SCALE)
	canvas.queue_redraw()
	_viewports[index].render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var placed: Array = stand.call(Vector3(centre.x, 0.0, centre.y), REACH * 2.0)
	var board := _boards[index]
	board.position = placed[0]
	board.scale = Vector3.ONE * float(placed[1])
	board.visible = true


func _add_board() -> void:
	var viewport := SubViewport.new()
	viewport.transparent_bg = true
	viewport.msaa_2d = _msaa
	var side := ceili(REACH * 2.0 * SCALE)
	viewport.size = Vector2i(side, side)
	add_child(viewport)
	var canvas := Board.new()
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	viewport.add_child(canvas)
	var material := StandardMaterial3D.new()
	material.albedo_texture = viewport.get_texture()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# A transparent 2D viewport's colours come out premultiplied by their alpha.
	material.blend_mode = BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
	material.stencil_flags = BaseMaterial3D.STENCIL_FLAG_READ
	material.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_NOT_EQUAL
	material.stencil_reference = BodyStencil.REFERENCE
	# After the bodies' stencil overlays, which are transparent passes too.
	material.render_priority = 2
	var quad := QuadMesh.new()
	quad.size = Vector2(REACH, REACH) * 2.0
	var board := MeshInstance3D.new()
	board.mesh = quad
	board.material_override = material
	board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	board.visible = false
	_sprite_root.add_child(board)
	_viewports.append(viewport)
	_canvases.append(canvas)
	_boards.append(board)
