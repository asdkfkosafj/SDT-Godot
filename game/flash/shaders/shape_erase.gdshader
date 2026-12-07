shader_type canvas_item;
render_mode blend_mul;
#include "shape_common.gdshaderinc"

// Flash ERASE: destination alpha (and premultiplied colour) scaled by (1 - srcAlpha). Applying this per shape
// equals erasing with the composited group, since (1-a1)(1-a2) = 1 - (a1 + a2(1-a1)).
// A mod's eraser has its coverage spread outward by `spread` texels (Flash.shape_material: 0.75 stage px; the most
// of 16 taps on two rings; 0 for the game's own art), as in mask_erase: an eraser tracing the edge of what it cuts
// otherwise leaves a thin rim of it.
uniform float spread = 0.0;

void fragment() {
	vec2 r = TEXTURE_PIXEL_SIZE * spread;
	vec4 tex = texture(TEXTURE, UV);
	for (int i = 0; i < 8; i++) {
		vec2 d = vec2(cos(float(i) * 0.785398), sin(float(i) * 0.785398)) * r;
		tex.a = max(tex.a, max(texture(TEXTURE, UV + d).a, texture(TEXTURE, UV + d * 0.5).a));
	}
	vec4 c = flash_color(tex, flash_modulate);
	COLOR = vec4(1.0 - c.a);
}
