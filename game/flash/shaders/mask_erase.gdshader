shader_type canvas_item;
render_mode blend_mul;
// Draws a mask proxy whose object has Flash ERASE: the content (drawn plainly in its viewport), masked by the mask
// viewport, erases what is below it in the group: destination alpha (and premultiplied colour) scaled by
// (1 - srcAlpha), as shape_erase does for an unmasked shape.
// A mod's eraser has its coverage spread outward by `spread` target pixels (the most of 16 taps on two rings; the
// mask is not spread; 0 for the game's own art, whose eyes it changed): a mod's eraser often traces the edge of the piece it cuts, and two soft edges on one line leave a thin
// rim of the piece (Flash leaves it too, within ~1 px; the port's edges are softer and the art is often a little off).
uniform sampler2D mask_tex : filter_linear;
uniform vec2 spread = vec2(0.0);   // in target pixels, set by FlashProxy.refresh

varying vec4 modulate;

void vertex() {
	modulate = COLOR;
}

void fragment() {
	vec2 r = TEXTURE_PIXEL_SIZE * spread;
	float e = texture(TEXTURE, UV).a;
	for (int i = 0; i < 8; i++) {
		vec2 d = vec2(cos(float(i) * 0.785398), sin(float(i) * 0.785398)) * r;
		e = max(e, max(texture(TEXTURE, UV + d).a, texture(TEXTURE, UV + d * 0.5).a));
	}
	float a = e * texture(mask_tex, UV).a * modulate.a;
	COLOR = vec4(1.0 - a);
}
