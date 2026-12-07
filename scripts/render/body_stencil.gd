class_name BodyStencil
extends RefCounted

## Marks the pixels a standing body covers in the stencil buffer, as an invisible overlay pass
## of its sprite, so what reads the mark (AuraBoards) is never drawn over a body. The
## overlay cuts the sprite's own texture at the same alpha its DISCARD cut uses.

const REFERENCE := 1
const CODE := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;
stencil_mode write, compare_always, 1;

uniform sampler2D body : filter_nearest;
uniform bool billboard = true;

void vertex() {
	if (billboard) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	if (texture(body, UV).a < 0.5) {
		discard;
	}
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
"""

const META := &"body_stencil"

static var _shader: Shader


## Gives a body sprite an overlay of its own, worn only while `show` asks for it.
static func attach(sprite: Sprite3D) -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	var material := ShaderMaterial.new()
	material.shader = _shader
	sprite.set_meta(META, material)


## Puts the overlay on `sprite` while it is `wanted` (near an Aura board: an extra pass per
## body is wasted elsewhere), pointed at the frame it now shows and turned as it turns. A
## sprite without one (a prop) is left alone.
static func show(sprite: Sprite3D, texture: Texture2D, billboard: bool, wanted: bool) -> void:
	if not sprite.has_meta(META):
		return
	var material: ShaderMaterial = sprite.get_meta(META) if wanted else null
	if sprite.material_overlay != material:
		sprite.material_overlay = material
	if material == null:
		return
	if material.get_shader_parameter("body") != texture:
		material.set_shader_parameter("body", texture)
	if material.get_shader_parameter("billboard") != billboard:
		material.set_shader_parameter("billboard", billboard)
