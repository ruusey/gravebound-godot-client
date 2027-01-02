class_name ShotBatches3D
extends Node3D

## The 2.5D view's shots as one MultiMesh per sprite sheet: every shot cut from a sheet is
## one draw call and three instance writes, where a Sprite3D per shot rebuilt and uploaded
## its own quad each frame (and was its own draw, in its own shadow pass). Solid shots go
## through shot_3d.gdshader, which also draws SpriteOutline's ring; blended copies
## (afterimages, the shadows under upright shots) through shot_blend_3d.gdshader.
##
## A frame is begin(), then add_solid / add_blended per sprite, then finish().

const SOLID_SHADER := preload("res://scripts/render/shaders/shot_3d.gdshader")
const BLEND_SHADER := preload("res://scripts/render/shaders/shot_blend_3d.gdshader")
const OUTLINED := Color(1.0, 1.0, 1.0, 1.0)
const PLAIN := Color(0.0, 1.0, 1.0, 1.0)
## A shot that passes through the local player.
const GHOST := Color(0.0, 1.0, 1.0, Attunement.GHOST)
## A 3D transform, a colour and custom data, as MultiMesh.buffer lays an instance out.
const FLOATS_PER_INSTANCE := 12 + 4 + 4

## One sheet's sprites of one kind: its MultiMesh, the instance drawing it, and how many
## of its instances this frame has filled.
class Batch:
	var multimesh: MultiMesh
	var instance: MultiMeshInstance3D
	var used := 0

static var _quad: QuadMesh

var _solid := {}    # sheet -> Batch
var _blended := {}  # sheet -> Batch


func begin() -> void:
	for batch: Batch in _solid.values():
		batch.used = 0
	for batch: Batch in _blended.values():
		batch.used = 0


## A shot: the unit quad (x right, y up, facing +z) placed by `transform`, showing
## `region` (pixels, as a Color: x, y, w, h) of `sheet`.
func add_solid(sheet: Texture2D, region: Color, transform: Transform3D, look: Color) -> void:
	var batch := solid_batch(sheet)
	var at := claim(batch)
	batch.multimesh.set_instance_transform(at, transform)
	batch.multimesh.set_instance_color(at, look)
	batch.multimesh.set_instance_custom_data(at, region)


## A blended copy, tinted `colour`, drawn after every solid shot.
func add_blended(sheet: Texture2D, region: Color, transform: Transform3D, colour: Color) -> void:
	var batch := _batch(_blended, sheet, BLEND_SHADER, 1)
	var at := claim(batch)
	batch.multimesh.set_instance_transform(at, transform)
	batch.multimesh.set_instance_color(at, colour)
	batch.multimesh.set_instance_custom_data(at, region)


func finish() -> void:
	for batches: Dictionary in [_solid, _blended]:
		for batch: Batch in batches.values():
			batch.multimesh.visible_instance_count = batch.used
			batch.instance.visible = batch.used > 0


## The batch of `sheet`'s solid shots, for a caller that writes its instances itself
## (claim, then the MultiMesh setters): the per-shot path at bullet-hell counts.
func solid_batch(sheet: Texture2D) -> Batch:
	return _batch(_solid, sheet, SOLID_SHADER, 0)


func _batch(batches: Dictionary, sheet: Texture2D, shader: Shader, priority: int) -> Batch:
	var batch: Batch = batches.get(sheet)
	if batch != null:
		return batch
	batch = Batch.new()
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.use_colors = true
	batch.multimesh.use_custom_data = true
	batch.multimesh.mesh = unit_quad()
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("sheet", sheet)
	material.render_priority = priority
	batch.instance = MultiMeshInstance3D.new()
	batch.instance.multimesh = batch.multimesh
	batch.instance.material_override = material
	batch.instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch.instance)
	batches[sheet] = batch
	return batch


## The next free instance, growing the MultiMesh by doubling: a resize drops every
## instance, so the ones already written this frame are carried over in the buffer.
func claim(batch: Batch) -> int:
	var at := batch.used
	var multimesh := batch.multimesh
	if at >= multimesh.instance_count:
		var kept := multimesh.buffer
		var grown := maxi(64, nearest_po2(at + 1))
		multimesh.instance_count = grown
		if at > 0:
			kept.resize(grown * FLOATS_PER_INSTANCE)
			multimesh.buffer = kept
	batch.used = at + 1
	return at


## A unit quad centred on the origin, facing +z, with UV (0, 0) at its top-left: a
## Sprite3D's quad at one unit square.
static func unit_quad() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	return _quad
