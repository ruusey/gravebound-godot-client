class_name LiftedChips3D
extends MultiMeshInstance3D

## A lifted ParticleField drawn in the 2.5D world: each particle a small square
## facing the camera, standing its `lift` off its ground point. Drawn over the
## bodies and self-bright, as the flat view's chip layers are, so a spray round a
## body reads the same in both views. One draw call for the lot, as
## HitBurstRenderer is in the flat view.

## Off the floor even at rest, so a settled grain does not sink into the ground.
const FLOOR_LIFT := 0.5

var field: ParticleField
## Flat-view ground to 2.5D ground. The field's points sit on the flat view's feet
## line, the bottom of a body's drawn cell; a 2.5D body stands on its hit centre.
var ground_shift := Vector2.ZERO


func _init() -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	multimesh.mesh = quad
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	# The grains carry sprite colours, which are sRGB.
	material.vertex_color_is_srgb = true
	# A standing body sits a little toward the camera from its ground point, so
	# depth would hide the near half of a ring round its feet.
	material.no_depth_test = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Packs every live particle, turned to face `view` (the camera's basis).
func update(view: Basis) -> void:
	var count := 0 if field == null else field.count
	if multimesh.instance_count < count:
		multimesh.instance_count = maxi(count, multimesh.instance_count * 2)
	for i in count:
		var remaining := field.life[i] / field.max_life[i]
		var size := field.size_start[i] + (field.size_end[i] - field.size_start[i]) * (1.0 - remaining)
		var colour: Color = field.tint[i]
		colour.a = minf(1.0, remaining * 2.2)
		var at := Vector3(field.x[i] + ground_shift.x, field.lift[i] + FLOOR_LIFT + size * 0.5,
			field.y[i] + ground_shift.y)
		multimesh.set_instance_transform(i, Transform3D(Basis(view.x * size, view.y * size, view.z), at))
		multimesh.set_instance_color(i, colour)
	multimesh.visible_instance_count = count
