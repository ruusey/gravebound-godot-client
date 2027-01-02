shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

// The 2.5D view's shots: one MultiMesh instance per sprite, so every shot cut from
// one sheet is a single draw call (bullet.gdshader's 3D twin). Per instance:
//   INSTANCE_CUSTOM  the sprite's region of the sheet in PIXELS (x, y, w, h); the
//                    compatibility renderer packs custom data as half floats, exact
//                    for whole pixels up to 2048 but not for UVs.
//   COLOR.r          1 to outline the sprite, 0 not to
//   COLOR.a          under 1 for a shot that passes through the local player
//                    (Attunement): every other art pixel is left out, since these
//                    draw without blending
//   the transform    maps the unit quad onto the world; an outlined quad is one unit
//                    wider on every side than the sprite, so the silhouette has room
// The silhouette is SpriteOutline's ring, which the 2.5D view used to bake into a copy
// of every texture: a clear pixel within one unit of a solid one, cardinally.

uniform sampler2D sheet : filter_nearest, source_color;

const float ALPHA_SOLID = 0.5;

varying vec4 region;
varying float margin;
varying float solidity;

void vertex() {
	region = INSTANCE_CUSTOM;
	solidity = COLOR.a;
	float unit_axis = length(MODEL_MATRIX[0].xyz);
	margin = COLOR.r > 0.5 && unit_axis > 2.0 ? 1.0 / unit_axis : 0.0;
}

float solid_at(vec4 cut, vec2 local) {
	if (local.x < 0.0 || local.y < 0.0 || local.x >= 1.0 || local.y >= 1.0) {
		return 0.0;
	}
	return step(ALPHA_SOLID, texture(sheet, cut.xy + local * cut.zw).a);
}

void fragment() {
	vec4 cut = region / vec4(vec2(textureSize(sheet, 0)), vec2(textureSize(sheet, 0)));
	float span = 1.0 - 2.0 * margin;
	vec2 local = (UV - vec2(margin)) / span;
	vec4 sprite = vec4(0.0);
	if (local.x >= 0.0 && local.y >= 0.0 && local.x < 1.0 && local.y < 1.0) {
		sprite = texture(sheet, cut.xy + local * cut.zw);
	}
	vec3 colour = sprite.rgb;
	float alpha = sprite.a;
	if (margin > 0.0 && alpha < ALPHA_SOLID) {
		float unit = margin / span;
		float ring = max(max(solid_at(cut, local + vec2(unit, 0.0)), solid_at(cut, local - vec2(unit, 0.0))),
			max(solid_at(cut, local + vec2(0.0, unit)), solid_at(cut, local - vec2(0.0, unit))));
		if (ring > 0.0) {
			colour = vec3(0.0);
			alpha = 1.0;
		}
	}
	if (solidity < 1.0) {
		vec2 art = floor(local * region.zw);
		if (mod(art.x + art.y, 2.0) > 0.5 || sprite.a < ALPHA_SOLID) {
			discard;
		}
		colour *= 0.7;
	}
	ALBEDO = colour;
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = ALPHA_SOLID;
}
