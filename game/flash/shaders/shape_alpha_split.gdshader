shader_type canvas_item;
render_mode blend_mul;
#include "shape_common.gdshaderinc"

// Flash ALPHA blend of a mod shape converted with its coverage and its fill's alpha apart (FlashSwfMod
// _alpha_blend_shapes, an entry's "as" flag): the image's alpha is how much of the pixel the shape covers, its red
// the fill's own alpha. Flash fades what lies under the shape by the fill's alpha where the shape covers. With one
// alpha for both (shape_alpha), the antialiased edges faded like a transparent fill: a light line along every edge,
// two of them where two such shapes meet (a bodysuit's waist).
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	vec4 c = flash_color(vec4(1.0, 1.0, 1.0, max(t.r, 0.0002)), flash_modulate);
	COLOR = vec4(mix(1.0, c.a, t.a));
}
