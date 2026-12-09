shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// The 2.5D view's blended shot copies (afterimages, the shadows under upright shots):
// shot_3d.gdshader's batching, alpha-blended and tinted by the instance colour.
//   INSTANCE_CUSTOM  the sprite's region of the sheet in pixels (x, y, w, h)
//   COLOR            the tint, alpha included

uniform sampler2D sheet : filter_nearest, source_color;

varying vec4 region;

void vertex() {
	region = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 size = vec2(textureSize(sheet, 0));
	vec4 sprite = texture(sheet, (region.xy + UV * region.zw) / size);
	ALBEDO = sprite.rgb * COLOR.rgb;
	ALPHA = sprite.a * COLOR.a;
}
