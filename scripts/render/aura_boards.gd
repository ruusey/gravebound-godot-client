class_name AuraBoards
extends Node

## The 2.5D view's Auras, standing up: each wearer's Aura, all but what lies on the ground
## (that stays on the floor plane), is drawn as the flat view draws it into a viewport of its
## own and shown on a camera-facing board centred on the body. The board stands clear of the
## floor and skips every pixel a body covers (BodyStencil), so the Aura is always behind the
## bodies, at any pitch or zoom. The one exception is an orbit: its near half goes on a second
## board in front, which skips nothing, so the planets pass in front of the body.

const MAX_BOARDS := 6
## World px from the body's centre to the board's edge: the widest standing ring and its width.
const REACH := 96.0
## Viewport px per world px.
const SCALE := 2.0

var _sprite_root: Node3D
var _msaa := Viewport.MSAA_DISABLED
## One behind each wearer, and one in front (made when first needed) for an orbit's near half.
var _behind: Array[Slot] = []
var _front: Array[Slot] = []
## Where the wearers of the boards shown stand.
var _shown := PackedVector2Array()
var drawn := 0


## Draws one wearer's Aura round the viewport's middle: the standing rest, or (`front`) the
## near half of their orbits.
class Board extends Node2D:
	var effects: CosmeticEffects
	var wearer := 0
	var front := false
	var floor_turn := Transform2D.IDENTITY
	var drawn := 0

	func _draw() -> void:
		# A front board made ahead of its wearer (update fills every index up to the one
		# it needs) draws once on entering the tree, before anyone wears it.
		if effects == null or not effects.players.has(wearer):
			return
		if front:
			drawn = effects.draw_front(self, wearer)
			return
		var centre: Vector2 = effects.players[wearer]["centre"]
		var view := Rect2(centre - Vector2.ONE * AuraBoards.REACH, Vector2.ONE * AuraBoards.REACH * 2.0)
		drawn = effects.draw_standing(self, wearer, view, floor_turn)


## A board: the viewport its Aura is drawn into, the canvas drawing it, and the quad showing it.
class Slot:
	var viewport: SubViewport
	var canvas: Board
	var mesh: MeshInstance3D

	func hide() -> void:
		if mesh.visible:
			mesh.visible = false
			viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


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
		var centre: Vector2 = effects.players[id]["centre"]
		var placed: Array = stand.call(Vector3(centre.x, 0.0, centre.y), REACH * 2.0)
		while _behind.size() <= used:
			_behind.append(_add_slot(false))
		_place(_behind[used], effects, id, placed, floor_turn)
		drawn += _behind[used].canvas.drawn
		if effects.wears_orbit(id):
			while _front.size() <= used:
				_front.append(_add_slot(true))
			_place(_front[used], effects, id, placed, floor_turn)
			drawn += _front[used].canvas.drawn
		elif used < _front.size():
			_front[used].hide()
		_shown.append(centre)
		used += 1
	for i in range(used, _behind.size()):
		_behind[i].hide()
	for i in range(used, _front.size()):
		_front[i].hide()


## Whether a body `height` tall standing at `at` can show over a board: on screen, a point on
## the floor is never further from the wearer than it is on the ground.
func covers(at: Vector2, height: float) -> bool:
	for centre in _shown:
		if centre.distance_to(at) < REACH + height:
			return true
	return false


func _place(slot: Slot, effects: CosmeticEffects, id: int, placed: Array, floor_turn: Transform2D) -> void:
	var centre: Vector2 = effects.players[id]["centre"]
	slot.canvas.effects = effects
	slot.canvas.wearer = id
	slot.canvas.floor_turn = floor_turn
	slot.canvas.transform = Transform2D(0.0, Vector2(SCALE, SCALE), 0.0, (Vector2(REACH, REACH) - centre) * SCALE)
	slot.canvas.queue_redraw()
	slot.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	slot.mesh.position = placed[0]
	slot.mesh.scale = Vector3.ONE * float(placed[1])
	slot.mesh.visible = true


func _add_slot(front: bool) -> Slot:
	var slot := Slot.new()
	slot.viewport = SubViewport.new()
	slot.viewport.transparent_bg = true
	slot.viewport.msaa_2d = _msaa
	var side := ceili(REACH * 2.0 * SCALE)
	slot.viewport.size = Vector2i(side, side)
	add_child(slot.viewport)
	slot.canvas = Board.new()
	slot.canvas.front = front
	slot.canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	slot.viewport.add_child(slot.canvas)
	var material := StandardMaterial3D.new()
	material.albedo_texture = slot.viewport.get_texture()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# A transparent 2D viewport's colours come out premultiplied by their alpha.
	material.blend_mode = BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	if front:
		# Over the bodies and the board behind.
		material.render_priority = 3
	else:
		material.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
		material.stencil_flags = BaseMaterial3D.STENCIL_FLAG_READ
		material.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_NOT_EQUAL
		material.stencil_reference = BodyStencil.REFERENCE
		# After the bodies' stencil overlays, which are transparent passes too.
		material.render_priority = 2
	var quad := QuadMesh.new()
	quad.size = Vector2(REACH, REACH) * 2.0
	slot.mesh = MeshInstance3D.new()
	slot.mesh.mesh = quad
	slot.mesh.material_override = material
	slot.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	slot.mesh.visible = false
	_sprite_root.add_child(slot.mesh)
	return slot
