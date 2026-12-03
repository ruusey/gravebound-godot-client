class_name ArcShieldBoards
extends Node

## The 2.5D view's arc shields, standing up: each raised shield is a curved
## wall, a cutout of a cylinder round its caster, standing on the arc that
## blocks. Its pane (ArcShield.pane) is drawn into a viewport of its own and
## wrapped round the curve, see-through and double-sided, so from behind the
## caster it bows away from them and which way it faces reads at a glance.
## Fading copies trail where it just was as it swings.

const MAX_BOARDS := 6
## Viewport px per world px.
const SCALE := 4.0
const STEPS := 12

var _sprite_root: Node3D
var _msaa := Viewport.MSAA_DISABLED
var _viewports: Array[SubViewport] = []
var _boards: Array[ArcShieldBoard] = []
var _walls: Array[MeshInstance3D] = []


func setup(sprite_root: Node3D, msaa: Viewport.MSAA) -> void:
	_sprite_root = sprite_root
	_msaa = msaa


## Stands every raised shield in `realm` up; hides the walls left over.
func update(realm: RealmState) -> void:
	var now := realm.abilities.now()
	var used := 0
	for shield: Dictionary in ArcShield.shown(realm):
		if used >= MAX_BOARDS:
			break
		_place(used, shield, now)
		used += 1
	for i in range(used, _walls.size()):
		if _walls[i].visible:
			_walls[i].visible = false
			_viewports[i].render_target_update_mode = SubViewport.UPDATE_DISABLED


func _place(index: int, shield: Dictionary, now: int) -> void:
	while _walls.size() <= index:
		_add_board()
	var shape: Dictionary = shield["shape"]
	var size := Vector2(ArcShield.length(shape), ArcShield.PANE_HEIGHT)
	var px := Vector2i(ceili(size.x * SCALE), ceili(size.y * SCALE))
	var viewport := _viewports[index]
	if viewport.size != px:
		viewport.size = px
	var board := _boards[index]
	board.size = size
	board.now = now
	board.seed = index * 37
	board.queue_redraw()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var caster: Vector2 = shield["caster"]
	var middle: Vector2 = shield["middle"]
	var mesh := _walls[index].mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _walls[index].material_override)
	for ghost in ArcShield.remember(shield["holder"], caster, middle, now):
		var age := 1.0 - float(now - int(ghost[2])) / ArcShield.TRAIL_MS
		if age > 0.0 and (ghost[1] as Vector2).distance_to(middle) >= ArcShield.TRAIL_STEP:
			var fade := 0.35 * age * age
			_wall(mesh, ghost[0], ghost[1], shape, Color(fade, fade, fade, fade))
	_wall(mesh, caster, middle, shape, Color.WHITE)
	mesh.surface_end()
	_walls[index].visible = true


## One curved wall from tip to tip of the arc, floor to PANE_HEIGHT, scaled by
## `tint` (premultiplied, so a fade scales all four channels).
static func _wall(mesh: ImmediateMesh, caster: Vector2, middle: Vector2, shape: Dictionary, tint: Color) -> void:
	var points := ArcShield.along(caster, middle, shape, STEPS)
	for i in STEPS:
		var a: Vector2 = points[i][0]
		var b: Vector2 = points[i + 1][0]
		var ua: float = points[i][1]
		var ub: float = points[i + 1][1]
		for corner in [[a, ua, 1.0], [a, ua, 0.0], [b, ub, 1.0], [a, ua, 0.0], [b, ub, 0.0], [b, ub, 1.0]]:
			var at: Vector2 = corner[0]
			mesh.surface_set_color(tint)
			mesh.surface_set_uv(Vector2(corner[1], corner[2]))
			mesh.surface_add_vertex(Vector3(at.x, ArcShield.PANE_HEIGHT * (1.0 - corner[2]), at.y))


func _add_board() -> void:
	var viewport := SubViewport.new()
	viewport.transparent_bg = true
	viewport.msaa_2d = _msaa
	add_child(viewport)
	var board := ArcShieldBoard.new()
	board.scale = Vector2(SCALE, SCALE)
	viewport.add_child(board)
	var material := StandardMaterial3D.new()
	material.albedo_texture = viewport.get_texture()
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# A transparent 2D viewport's colours come out premultiplied by their alpha;
	# blending them as plain alpha would darken the pane by its alpha twice.
	material.blend_mode = BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	material.render_priority = 1
	var wall := MeshInstance3D.new()
	wall.mesh = ImmediateMesh.new()
	wall.material_override = material
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sprite_root.add_child(wall)
	_viewports.append(viewport)
	_boards.append(board)
	_walls.append(wall)
