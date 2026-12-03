shader_type canvas_item;
render_mode blend_mul;
// Draws a mask proxy whose object has Flash ERASE: the content (drawn plainly in its viewport), masked by the mask
// viewport, erases what is below it in the group: destination alpha (and premultiplied colour) scaled by
// (1 - srcAlpha), as shape_erase does for an unmasked shape.
uniform sampler2D mask_tex : filter_linear;

varying vec4 modulate;

void vertex() {
	modulate = COLOR;
}

void fragment() {
	float a = texture(TEXTURE, UV).a * texture(mask_tex, UV).a * modulate.a;
	COLOR = vec4(1.0 - a);
}
